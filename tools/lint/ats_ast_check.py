#!/usr/bin/env python3
"""Second opinion for the purity gate, taken from the ATS2 compiler itself.

ats_purity.py reads source text (lexer + regexes). This check asks patsopt: it
runs `patsopt --jsonize-2` (the level-2 AST, i.e. after #include, #define and
name resolution) on every .dats/.sats of src/ and tests/ and collects the
constructs the gate forbids, with the file:line patsopt reports (an #include-d
.hats keeps its own file name).

What the JSON exposes (kind -> gate rule):
  D2Cstaload of unsafe.sats, `$UN`/alias uses ......... ATS001
  D2Cdcstdecs castfn / praxi, prfun without primplement ATS002
  D2Cignored `assume X` (checked against [assume]) ..... ATS003
  D2Esym g1ofg0 / g0ofg1 outside [airlock] ............. ATS004
  case- / val- (CK_case_neg, VK_val_neg) ............... ATS005
  D2Cextcode (inline C) outside [boundary] ............. ATS007
  C binding (mac#/ext#/sta#) outside [boundary] ........ ATS008
  extern val, $extval/$extfcall/$extmcall, $effmask*, $vcopyenv*, $tempenver,
  $raise, try, exception, while, for, ptr0_get/set ..... ATS009
and the files patsopt really read: one that the gate never scanned (an
#include of a non-ATS suffix, a file outside the tree) is an error because the
regex gate cannot have seen its contents.

What it cannot see: patsopt jsonizes macro uses (D2Emac) without their
expansion and drops static-only declarations ($extype, sortdef, stadef), the
exhaustiveness of plain `case`, termination metrics, recursion shape (ATS006,
ATS010..ATS016) and C sources. Those stay with the regex gate and the compiler.

Results
  error : a forbidden construct that the policy of ats_purity.toml does not
          allow; tagged gate=flagged (both agree) or gate=MISSED (only patsopt
          sees it), or a file patsopt reads that the gate never scanned, or a
          file patsopt cannot process
  note  : something the regex gate flags that patsopt does not see, a gate
          scanned .hats no translation unit reads, ignored (opaque) nodes

  ats_ast_check.py [--build-dir build] [--jobs N] [--verbose] [--no-cache]
Prints `event=ats_ast_check status=ok|failed files=N errors=E notes=K`; exit 1
on errors. Needs patsopt (PATH or PATSHOME), run inside nix-shell / CTest.
"""

from __future__ import annotations

import argparse
import collections
import concurrent.futures
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ats_purity as gate  # noqa: E402

ROOT = gate.ROOT
UNIT_DIRS = ("src", "tests", "tools/script")
INCLUDE_DIRS = ("src", "tests", "tools/script", "build")
CACHE_VERSION = "1"
# The names the build defines (cmake/Backend.cmake) when a backend is chosen, by the word its
# directories carry (src/gfx_cpu, src/surf_cpu_wl, tests/win_wl): a unit of such a directory is read as
# that build compiles it, every other one as OpenGL in an X11 window.
BACKEND_NAMES = {"cpu": ("ANTHRACITE_GFX_CPU",), "wl": ("ANTHRACITE_WIN_WL",), "dx": ("ANTHRACITE_GFX_DX",),
                 "win32": ("ANTHRACITE_WIN_WIN32", "ANTHRACITE_OS_WIN"),
                 "android": ("ANTHRACITE_WIN_ANDROID", "ANTHRACITE_ANDROID")}
# src/os_win, tests/os_win: "win" alone is also the window system's shared face.
WINDOWS_UNIT = re.compile(r"(?:src|tests)/os_win/")

LOC = re.compile(r"^(?P<path>.*): (?P<b>\d+)\(line=(?P<l>\d+), offs=(?P<c>\d+)\) -- (?P<e>\d+)\(line=(?P<el>\d+), offs=(?P<ec>\d+)\)$")
WARN = re.compile(r"ignored: (\w+)\((.*)\)\s*$")
CST_NAME = re.compile(r"D2Ecst\((\w+)\)")

# Ignored (opaque in the JSON) expression kinds that the gate forbids.
IGNORED_KINDS = {
    "D2Ewhile": ("ATS009", "loop", "while loop"),
    "D2Efor": ("ATS009", "loop", "for loop"),
    "D2Eraise": ("ATS009", "raise", "$raise"),
    "D2Etrywith": ("ATS009", "try", "try ... with"),
    "D2Eeffmask": ("ATS009", "effmask", "$effmask"),
    "D2Evcopyenv": ("ATS009", "effmask", "$vcopyenv"),
    "D2Etempenver": ("ATS009", "effmask", "$tempenver"),
    "D2Eextfcall": ("ATS009", "extfcall", "$extfcall"),
    "D2Eextmcall": ("ATS009", "extfcall", "$extmcall"),
}
# Text that must open the node when the warning claims the kind (guards the
# in-order pairing of warnings and nodes; text wins when they disagree).
TEXT_KINDS = [
    (re.compile(r"while\*?\b"), "D2Ewhile"), (re.compile(r"for\*?\b"), "D2Efor"),
    (re.compile(r"\$raise\b"), "D2Eraise"), (re.compile(r"try\b"), "D2Etrywith"),
    (re.compile(r"\$effmask\w*"), "D2Eeffmask"), (re.compile(r"\$vcopyenv\w*"), "D2Evcopyenv"),
    (re.compile(r"\$tempenver\b"), "D2Etempenver"), (re.compile(r"\$extfcall\b"), "D2Eextfcall"),
    (re.compile(r"\$extmcall\b"), "D2Eextmcall"),
]
RAW_PTR = {"ptr0_get", "ptr0_set", "ptr_get0", "ptr_set0"}
LIFTS = {"g1ofg0", "g0ofg1"}


def parse_loc(text: str):
    m = LOC.match(text or "")
    if not m:
        return None
    return m["path"], int(m["l"]), int(m["c"]), int(m["el"]), int(m["ec"])


class Extractor:
    """Turns one patsopt --jsonize-2 document (+ stderr warnings) into facts."""

    def __init__(self, data: dict, warnings: list, read_lines, patshome: str, root=ROOT):
        self.data, self.warnings, self.read_lines = data, warnings, read_lines
        self.patshome = patshome
        self.root = str(root)
        self.facts: list = []
        self.reached: set = set()
        self.macros: collections.Counter = collections.Counter()
        self.csts = {c["d2cst_stamp"]: c for c in data.get("d2cstmap", [])}
        self.unsafe_aliases: set = set()
        self.ignored_locs: list = []
        self.dcst_kinds: dict = {}

    def rel(self, path: str):
        """Repo-relative name, or None for files outside the tree."""
        p = os.path.normpath(path if os.path.isabs(path) else os.path.join(self.root, path))
        if p == self.root or p.startswith(self.root + os.sep):
            return os.path.relpath(p, self.root)
        return None

    def trusted_external(self, path: str) -> bool:
        return bool(self.patshome) and os.path.normpath(path).startswith(os.path.normpath(self.patshome) + os.sep)

    def add(self, kind: str, loc: tuple, detail: str = "") -> None:
        rel = self.rel(loc[0])
        if rel is None:
            return
        self.facts.append({"k": kind, "f": rel, "l": loc[1], "c": loc[2], "d": detail})

    def text_at(self, loc: tuple, width: int = 160) -> str:
        lines = self.read_lines(loc[0])
        if not lines or not 1 <= loc[1] <= len(lines):
            return ""
        return lines[loc[1] - 1][loc[2] - 1:loc[2] - 1 + width]

    def note_reach(self, path: str) -> None:
        rel = self.rel(path)
        if rel is not None:
            self.reached.add(rel)
        elif not self.trusted_external(path):
            self.reached.add(os.path.normpath(path))

    # -- declarations -----------------------------------------------------

    def run(self) -> "Extractor":
        self.pending = list(self.warnings)
        self.walk(self.data.get("d2eclist", []))
        return self

    def walk(self, x) -> None:
        if isinstance(x, list):
            for v in x:
                self.walk(v)
            return
        if not isinstance(x, dict):
            return
        if "d2ecl_node" in x:
            self.decl(x)
        elif "d2exp_node" in x:
            self.expr(x)
        for k, v in x.items():
            if k in ("d2ecl_node", "d2exp_node") and not isinstance(v, dict):
                continue
            if k == "d2ecl_loc" or k == "d2exp_loc":
                continue
            self.walk(v)

    def decl(self, x: dict) -> None:
        node = x["d2ecl_node"]
        kind = next(iter(node))
        arg = node[kind]
        loc = parse_loc(x.get("d2ecl_loc"))
        if loc:
            self.note_reach(loc[0])
        if kind == "D2Cstaload":
            aliases, target = arg[0], arg[1]
            self.note_reach(target)
            if target.endswith("unsafe.sats"):
                self.unsafe_aliases.update(a for a in aliases if a and a != "$_")
                if loc:
                    self.add("unsafe", loc, "staload unsafe.sats")
        elif kind == "D2Cdcstdecs" and loc:
            dck = arg[1]
            for ref in arg[2]:
                # d2cstmap lacks constants declared inside an #include-d file;
                # then the declaration text stands in for the missing entry.
                cst = self.csts.get(ref["d2cst_stamp"]) or self.cst_from_text(loc)
                name, ext = cst["d2cst_sym"], cst["d2cst_extdef"]
                if dck == "DCKcastfn":
                    self.add("castfn", loc, name)
                elif dck == "DCKpraxi":
                    self.add("praxi", loc, name)
                elif dck in ("DCKprfun", "DCKprval"):
                    self.add("prfun_decl", loc, name)
                if dck == "DCKval":
                    self.add("extval_decl", loc, name)
                for tag in ("some_mac", "some_ext", "some_sta"):
                    if "DCSTEXTDEF" + tag in ext:
                        self.add("cbind", loc, f"{name}|{tag[5:]}|{ext['DCSTEXTDEF' + tag][0]}")
        elif kind == "D2Cimpdec":
            cst = self.csts.get((arg[1].get("i2mpdec_cst") or {}).get("d2cst_stamp"))
            if cst is None and loc:
                lid = parse_loc(arg[1].get("i2mpdec_locid"))
                m = re.match(r"\w+", self.text_at(lid, 80)) if lid else None
                cst = {"d2cst_sym": m.group(0) if m else "?"}
            if cst is not None and loc:
                self.add("impl", loc, cst["d2cst_sym"])
        elif kind == "D2Cexndecs" and loc:
            self.add("exception", loc)
        elif kind == "D2Cextcode" and loc:
            self.add("extcode", loc)
        elif kind == "D2Cvaldecs" and loc and arg[0] == "VK_val_neg":
            self.add("val_neg", loc)
        elif kind == "D2Cignored" and loc:
            m = re.match(r"assume\s+(\w+)", self.text_at(loc))
            if m:
                self.add("assume", loc, m.group(1))
            else:
                self.add("ignored_decl", loc, self.text_at(loc, 40).strip())

    def cst_from_text(self, loc: tuple) -> dict:
        lines = self.read_lines(loc[0]) or []
        text = " ".join(lines[loc[1] - 1:loc[3]])[loc[2] - 1:]
        name = re.search(r"(?:\b(?:fun|fn|val|prfun|prfn|prval|praxi|castfn|castfn0)\b\s*(?:\{[^}]*\}\s*)*)(\w+)", text)
        bind = re.search(r'=\s*"(mac|ext|sta)#([^"]*)"', text)
        ext = {"DCSTEXTDEFsome_" + bind.group(1): [bind.group(2)]} if bind else {"DCSTEXTDEFnone": [1]}
        return {"d2cst_sym": name.group(1) if name else "?", "d2cst_extdef": ext}

    # -- expressions ------------------------------------------------------

    def expr(self, x: dict) -> None:
        node = x["d2exp_node"]
        kind = next(iter(node))
        loc = parse_loc(x.get("d2exp_loc"))
        if loc:
            self.note_reach(loc[0])
        if kind == "D2Ecasehead":
            if loc and node[kind][0] == "CK_case_neg":
                self.add("case_neg", loc)
        elif kind in ("D2Eextfcall", "D2Eextmcall") and loc:
            self.add("extfcall", loc, kind)
        elif kind == "D2Eextval" and loc:
            self.add("extval", loc)
        elif kind == "D2Ecst" and loc:
            cst = self.csts.get(node[kind][0].get("d2cst_stamp"))
            self.name_use(loc, cst["d2cst_sym"] if cst else "")
        elif kind == "D2Esym" and loc:
            self.name_use(loc, node[kind][0].get("d2sym_sym", ""))
        elif kind == "D2Eignored":
            self.ignored(loc)

    def name_use(self, loc: tuple, name: str) -> None:
        if name in LIFTS:
            self.add("lift", loc, name)
        if name in RAW_PTR:
            self.add("raw_ptr", loc, name)
        self.unsafe_text(loc)

    def unsafe_text(self, loc: tuple) -> None:
        text = self.text_at(loc, 40)
        if text.startswith("$UN"):
            self.add("unsafe", loc, text.split("(")[0].split("{")[0].strip())
        elif self.unsafe_aliases:
            m = re.match(r"(\$?\w+)\.", text)
            if m and m.group(1) in self.unsafe_aliases:
                self.add("unsafe", loc, m.group(0))

    def ignored(self, loc) -> None:
        warn = self.pending.pop(0) if self.pending else None
        wkind, wbody = (warn.group(1), warn.group(2)) if warn else ("", "")
        if loc is None:
            return
        text = self.text_at(loc, 60)
        kind = wkind
        for pattern, k in TEXT_KINDS:
            if pattern.match(text):
                kind = k
                break
        if kind == "D2Emac":
            self.macros[(self.rel(loc[0]) or loc[0], wbody.split(";")[0].strip())] += 1
            self.unsafe_text(loc)
        elif kind == "D2Etmpid":
            m = CST_NAME.search(wbody)
            if m:
                self.name_use(loc, m.group(1))
        elif kind in IGNORED_KINDS:
            _, label, _ = IGNORED_KINDS[kind]
            self.add(label, loc, kind)
        else:
            self.unsafe_text(loc)


# --------------------------------------------------------------------------
# Policy
# --------------------------------------------------------------------------

BIND_RULES = {"unsafe": "ATS001", "castfn": "ATS002", "praxi": "ATS002", "prfun_decl": "ATS002",
              "assume": "ATS003", "lift": "ATS004", "case_neg": "ATS005", "val_neg": "ATS005",
              "extcode": "ATS007", "cbind": "ATS008", "extval_decl": "ATS009", "extval": "ATS009",
              "extfcall": "ATS009", "effmask": "ATS009", "raise": "ATS009", "try": "ATS009",
              "exception": "ATS009", "loop": "ATS009", "raw_ptr": "ATS009"}
LABELS = {"unsafe": "unsafe/$UN use", "castfn": "castfn", "praxi": "praxi", "case_neg": "case-",
          "val_neg": "val-", "extcode": "inline C block", "extval_decl": "extern val",
          "extval": "$extval", "extfcall": "$extfcall/$extmcall", "effmask": "$effmask/$vcopyenv",
          "raise": "$raise", "try": "try", "exception": "exception", "loop": "while/for loop",
          "raw_ptr": "raw ptr0 access", "lift": "g0/g1 lift"}


class Issue(collections.namedtuple("Issue", "level rule path line text")):
    def render(self) -> str:
        return f"{self.path}:{self.line}: {self.level} {self.rule} {self.text}"


def evaluate(facts: list, reached: set, cfg, gate_hits: set, scanned: set, tracked_units: set,
             macros=None, failures=None) -> list:
    """Compare compiler facts against the toml policy. gate_hits: {(path, rule)}
    the regex gate reports; scanned: files the gate lexed."""
    issues: list = []
    impls = {f["d"] for f in facts if f["k"] == "impl"}
    seen_assume: dict = {}
    visible: set = set()

    def err(rule, f, text):
        tag = "gate=flagged" if (f["f"], rule) in gate_hits else "gate=MISSED"
        issues.append(Issue("error", rule, f["f"], f["l"], f"{text} [{tag}]"))

    for f in sorted(facts, key=lambda f: (f["f"], f["l"], f["c"], f["k"], f["d"])):
        kind, path = f["k"], f["f"]
        rule = BIND_RULES.get(kind)
        if rule:
            visible.add((path, rule))
        if kind in ("unsafe", "castfn", "praxi", "case_neg", "val_neg", "extfcall", "effmask", "raise",
                    "try", "exception", "loop", "raw_ptr"):
            err(rule, f, f"{LABELS[kind]} {f['d']}".rstrip())
        elif kind == "prfun_decl":
            if f["d"] not in impls:
                err(rule, f, f"proof function {f['d']} has no primplement")
        elif kind == "assume":
            seen_assume.setdefault(f["d"], []).append(f)
            if cfg.assume.get(f["d"]) != path:
                err(rule, f, f"assume {f['d']} outside its approved owner file")
        elif kind == "lift":
            if not cfg.is_airlock(path):
                err(rule, f, f"{f['d']} outside the airlock")
        elif kind in ("extcode", "extval", "extval_decl"):
            if not cfg.is_boundary(path):
                err(rule, f, f"{LABELS[kind]} outside a boundary file")
        elif kind == "cbind":
            name, mode, cname = f["d"].split("|")
            if cname.startswith("anth_die"):
                if path != cfg.die_owner:
                    err(rule, f, f"{cname}: termination primitives are declared only in {cfg.die_owner}")
            elif not cfg.is_boundary(path) and name not in impls:
                err(rule, f, f"{mode}# C import {name} outside a boundary file")
    for name, places in seen_assume.items():
        for extra in places[1:]:
            err("ATS003", extra, f"assume {name} appears {len(places)} times")
    for name, path in cfg.assume.items():
        if name not in seen_assume and path in tracked_units:
            issues.append(Issue("error", "ATS003", path, 1,
                                f"approved owner {name}: patsopt sees no assume [gate=n/a]"))
    for path in sorted(reached):
        if path not in scanned:
            issues.append(Issue("error", "COVER", path, 1,
                                "read by patsopt but never scanned by the regex gate "
                                "(not a tracked ATS/C file of the gate)"))
    for path, text in sorted((failures or {}).items()):
        issues.append(Issue("error", "PATSOPT", path, 1, f"patsopt cannot process the file: {text}"))
    # Notes: gate hits the AST cannot corroborate.
    visible_rules = {"ATS001", "ATS002", "ATS004", "ATS005", "ATS007", "ATS008"} | {"ATS009"}
    for path, rule in sorted(gate_hits):
        if rule in visible_rules and (path, rule) not in visible and path in tracked_units | reached:
            issues.append(Issue("note", rule, path, 1, "regex gate flags this, patsopt's AST has no such node"))
    for path in sorted(scanned):
        if path.endswith(".hats") and path not in reached:
            issues.append(Issue("note", "COVER", path, 1, "scanned by the gate, but no translation unit reads it"))
    return issues


# --------------------------------------------------------------------------
# Driver
# --------------------------------------------------------------------------

def find_patsopt() -> str:
    home = os.environ.get("PATSHOME", "")
    for cand in (shutil.which("patsopt"), os.path.join(home, "bin", "patsopt") if home else None):
        if cand and os.path.exists(cand):
            return cand
    raise SystemExit("ats_ast_check: patsopt not found (run inside nix-shell, or set PATSHOME)")


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def tracked_files() -> list:
    out = subprocess.run(["git", "ls-files", "-z"], cwd=ROOT, check=True, capture_output=True).stdout
    return sorted(p for p in out.decode().split("\0") if p)


class LineCache:
    def __init__(self, root=ROOT):
        self.files: dict = {}
        self.root = pathlib.Path(root)

    def __call__(self, path: str):
        if path not in self.files:
            try:
                self.files[path] = pathlib.Path(path if os.path.isabs(path) else self.root / path).read_text(
                    errors="replace").split("\n")
            except OSError:
                self.files[path] = None
        return self.files[path]


def unit_names(rel: str) -> list:
    """The names defined for a unit, from the directory it lies in."""
    words = rel.split("/")[1].split("_") if rel.count("/") >= 2 else []
    names = [name for word, given in BACKEND_NAMES.items() if word in words for name in given]
    return names + (["ANTHRACITE_WIN_WIN32", "ANTHRACITE_OS_WIN"] if WINDOWS_UNIT.match(rel) else [])


def analyse_unit(args: tuple) -> dict:
    patsopt, patshome, rel, cache_dir = args
    file_hash = sha((ROOT / rel).read_bytes())
    cache_file = None
    if cache_dir:
        cache_file = pathlib.Path(cache_dir) / (sha(rel.encode())[:24] + ".json")
        try:
            entry = json.loads(cache_file.read_text())
            if (entry["v"] == CACHE_VERSION and entry["bin"] == patsopt and entry["self"] == file_hash
                    and all(file_digest(ROOT / p) == h for p, h in entry["deps"].items())):
                return entry["result"]
        except (OSError, ValueError, KeyError):
            pass
    flag = "-s" if rel.endswith(".sats") else "-d"
    cmd = [patsopt]
    for name in unit_names(rel):
        cmd += ["-DATS", name]
    cmd += ["--jsonize-2"]
    for d in INCLUDE_DIRS:
        cmd += ["-IATS", d]
    cmd += [flag, rel]
    env = dict(os.environ, PATSHOME=patshome)
    proc = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, env=env)
    if proc.returncode != 0 or not proc.stdout.strip():
        first = next((ln for ln in proc.stderr.splitlines() if "error" in ln), proc.stderr.strip()[:200])
        return {"rel": rel, "error": first[-300:], "facts": [], "reached": [], "macros": []}
    result = result_from(proc.stdout, proc.stderr, rel, patshome)
    if cache_file:
        deps = {p: file_digest(ROOT / p) for p in result["reached"] if (ROOT / p).is_file()}
        deps.pop(rel, None)
        try:
            cache_file.parent.mkdir(parents=True, exist_ok=True)
            cache_file.write_text(json.dumps({"v": CACHE_VERSION, "bin": patsopt, "self": file_hash,
                                              "deps": deps, "result": result}))
        except OSError:
            pass
    return result


def file_digest(path: pathlib.Path) -> str:
    try:
        return sha(path.read_bytes())
    except OSError:
        return ""


def result_from(stdout: str, stderr: str, rel: str, patshome: str, root=ROOT) -> dict:
    data = json.loads(stdout)
    warnings = [m for m in (WARN.search(ln) for ln in stderr.splitlines() if "[jsonize_d2exp]" in ln) if m]
    ex = Extractor(data, warnings, LineCache(root), patshome, root).run()
    reached = sorted(ex.reached | {rel})
    macros = sorted([f, n, c] for (f, n), c in ex.macros.items())
    return {"rel": rel, "error": "", "facts": ex.facts, "reached": reached, "macros": macros}


def main(argv: list) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--build-dir", default=str(ROOT / "build"))
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    ap.add_argument("--verbose", action="store_true", help="also print macro use counts")
    ap.add_argument("--no-cache", action="store_true")
    ap.add_argument("--files", nargs="*", help="only these units (default: all of src/ tests/)")
    args = ap.parse_args(argv)
    patsopt = find_patsopt()
    patshome = os.environ.get("PATSHOME") or str(pathlib.Path(patsopt).resolve().parents[1] / "lib"
                                                  / "ats2-postiats-0.4.2")
    cfg = gate.Config.load(gate.CONFIG)
    tracked = tracked_files()
    units = args.files or [p for p in tracked if p.endswith((".dats", ".sats"))
                           and p.startswith(tuple(d + "/" for d in UNIT_DIRS))]
    cache_dir = None if args.no_cache else str(pathlib.Path(args.build_dir) / "ats_ast_cache")
    jobs = [(patsopt, patshome, u, cache_dir) for u in units]
    with concurrent.futures.ProcessPoolExecutor(max_workers=max(1, args.jobs)) as pool:
        results = list(pool.map(analyse_unit, jobs, chunksize=8))
    facts_set, reached, macros, failures = {}, set(), collections.Counter(), {}
    for r in results:
        for f in r["facts"]:
            facts_set[(f["k"], f["f"], f["l"], f["c"], f["d"])] = f
        reached.update(r["reached"])
        for f, n, c in r["macros"]:
            macros[(f, n)] += c
        if r["error"]:
            failures[r["rel"]] = r["error"]
    tree = gate.read_tree(False)
    files = dict(tree)  # ATS and C files: the gate lexes or counts both
    gate_hits = {(v.path, v.rule) for v in gate.check(tree, cfg, set(gate.RULES))}
    issues = evaluate(list(facts_set.values()), reached, cfg, gate_hits, set(files), set(units),
                      macros, failures)
    errors = [i for i in issues if i.level == "error"]
    notes = [i for i in issues if i.level == "note"]
    for i in errors + notes:
        print(i.render())
    if args.verbose:
        kinds = collections.Counter(f["k"] for f in facts_set.values())
        print("facts: " + " ".join(f"{k}={n}" for k, n in sorted(kinds.items())))
        for (f, n), c in sorted(macros.items()):
            print(f"{f}: macro {n} used {c}x (opaque to the JSON)")
    print(f"event=ats_ast_check status={'failed' if errors else 'ok'} files={len(units)} "
          f"errors={len(errors)} notes={len(notes)}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
