#!/usr/bin/env python3
"""ATS2 purity gate: rejects every construct that escapes the type/proof system.

The rules mirror docs/skill.md and .agents/skills/ats2-rigorous-formal-architect.
Exceptions live only in tools/lint/ats_purity.toml, each with a reason.

  ats_purity.py --all          check the working tree (every tracked file)
  ats_purity.py --staged       check the index snapshot (pre-commit hook); also ATS035:
                               the exception/ratchet tables may not grow against HEAD
  ats_purity.py --rule ATS006  run a single rule
  ats_purity.py --list-rules   print the rule table
  ats_purity.py --list-narrowing  report every conversion into int (size_t, uint, long, double, C casts)

Output: path:line:col RULE message.  Exit code 1 when anything is reported.
"""

from __future__ import annotations

import argparse
import dataclasses
import fnmatch
import pathlib
import re
import subprocess
import sys
import tomllib

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ats_modules as modules  # noqa: E402  (module_of, the shell / effect region)
import os_calls  # noqa: E402  (the table of what the program asks of the system)

ROOT = pathlib.Path(__file__).resolve().parents[2]
CONFIG = ROOT / "tools" / "lint" / "ats_purity.toml"
ATS_SUFFIXES = (".dats", ".sats", ".hats", ".dats.in")
C_SUFFIXES = (".cats", ".h", ".c")

RULES = {
    "ATS001": "$UNSAFE / $UN / unsafe.sats: type system bypass",
    "ATS002": "castfn / praxi / unimplemented prfun: unproven axiom",
    "ATS003": "assume outside the approved opaque owners ([assume] in ats_purity.toml)",
    "ATS004": "g1ofg0 / g0ofg1 outside the airlock",
    "ATS005": "non-exhaustive match (case, case-, val-, refutable val)",
    "ATS006": "wildcard or catch-all arm over a datatype",
    "ATS007": "inline C block outside a boundary file",
    "ATS008": "C binding (mac#/ext#/sta#) outside a boundary file",
    "ATS009": "escape construct (extern val, $extfcall, $effmask, exceptions, loops, raw ptr0)",
    "ATS010": "recursion without a termination metric",
    "ATS011": "C source outside the boundary/legacy lists or growing legacy loops",
    "ATS012": "nonlinear datatype with payload constructors (boxes leak without GC)",
    "ATS013": "raw C memory accessor outside the owner modules",
    "ATS014": "non-tail recursion outside the [[bounded_recursion]] list (stack grows)",
    "ATS015": "dynamic Buf offset access above the frozen per-file count (use BufN)",
    "ATS016": "run-time index check above the frozen per-file count (prove the index instead)",
    "ATS017": "silent clamp airlock_nat(imax(0, ...)) above the frozen per-file count (prove or reject visibly)",
    "ATS018": "airlock_nat (abort on a negative) above the frozen per-file count (carry the index or parse with nat_ix)",
    "ATS019": "seen_* without a justification comment above the frozen per-file count (handle the result)",
    "ATS020": "public .sats function documented with a ~1 sentinel but typed as plain int above the frozen count",
    "ATS021": "imax(0, ...) clamp without a (* clamp: why *) justification above the frozen per-file count (prove, reject or justify)",
    "ATS022": "public .sats function returning bare int above the frozen per-file count (range type, int(n), or a named kind from foundation/int_kinds.sats)",
    "ATS023": "ingress_open (the Ingress capability) opened anywhere but once in src/program.dats; ingress_worker_open anywhere but once in the worker thread entry",
    "ATS024": "effect call in the pure core (println!/print!/prerr/fprint, log_*, performance_*, gl*, ingress_reject*) above the frozen per-module count (a measurement inside #ifdef ANTHRACITE_PHASE_PROBE is not counted)",
    "ATS025": "airlock_int / airlock_int0 / airlock_pos / airlock_i32 (a type forgotten and taken back at run time) above the frozen per-module count",
    "ATS026": "checked_nat/upto/between/flag/or_neg1 or nat_ix (run-time narrowing) above the frozen per-module count",
    "ATS027": "~1 sentinel from a function typed plain int, or in a plain int var, above the frozen per-module count",
    "ATS028": "found/ok bool record beside an unindexed value (and the @{found=false} / @(false, 0) value of such an untyped record) above the frozen per-module count",
    "ATS029": "bool flag parameter that selects behaviour (if flag / case+ flag of) above the frozen per-module count",
    "ATS030": "fuel parameter or fuel metric instead of a real measure above the frozen per-module count",
    "ATS031": "run-time capacity branch (bufn_capacity/buf_cap in an if) or buf_set_len_checked above the frozen per-module count",
    "ATS032": "iadd/isub/imul/idiv/imod (index-dropping plain arithmetic) above the frozen per-module count",
    "ATS033": "use of a plain-int kind name of foundation/int_kinds.sats above the frozen per-module count",
    "ATS034": "buf_append_at/buf_copy_range/buf_move_within/buf_copy_to_ptr (range checked in C) above the frozen per-module count",
    "ATS036": "unjustified val _ = discard, run-time abort/narrowing call or error constructor mapped to a constant above the frozen per-module count",
    "ATS038": "fun/fn declaration in the pure core without an effect annotation (:<> when pure, else its effects named, :<!wrt> ...) above the frozen per-module count",
    "ATS039": "plain int (or I32) in a declared type (parameter, result, record field, constructor argument) above the frozen per-module count: index it, range it or give it a datatype",
    "ATS037": "prelude arrayptr_* storage call (make/free/encode/copy...) outside src/mem_array.hats and the Buf owner src/mem.dats (typed arrays go through mem_array_*)",
    "ATS035": "exception/ratchet table grew against HEAD (--staged only; a new table comes only with its rule code, frozen at the real count; an existing ratchet table re-freezes upward only in a commit that changes the rule code and no ATS source; a file of the C boundary that moves takes its row along when the boundary does not grow; a backend directory without one gets its first, declarations alone)",
}


@dataclasses.dataclass(frozen=True)
class Violation:
    path: str
    line: int
    col: int
    rule: str
    message: str

    def render(self) -> str:
        return f"{self.path}:{self.line}:{self.col} {self.rule} {self.message}"


# --------------------------------------------------------------------------
# Lexing: blank comments, strings, chars and inline C while keeping offsets.
# --------------------------------------------------------------------------

@dataclasses.dataclass
class Source:
    path: str
    raw: str
    code: str            # comments/strings/chars/inline-C blanked
    strings: list        # (offset, text) of string literal contents
    c_blocks: list       # (start, end) offsets of %{ ... %} blocks
    _lines: list = dataclasses.field(default_factory=list)

    def position(self, offset: int) -> tuple[int, int]:
        if not self._lines:
            starts = [0]
            for m in re.finditer("\n", self.raw):
                starts.append(m.end())
            self._lines = starts
        lo, hi = 0, len(self._lines) - 1
        while lo < hi:
            mid = (lo + hi + 1) // 2
            if self._lines[mid] <= offset:
                lo = mid
            else:
                hi = mid - 1
        return lo + 1, offset - self._lines[lo] + 1


def _blank(text: str) -> str:
    return "".join("\n" if ch == "\n" else " " for ch in text)


CHAR_LITERAL = re.compile(r"'(?:\\(?:x[0-9a-fA-F]+|[0-7]{1,3}|.)|[^\\'\n])'")


def lex(path: str, raw: str) -> Source:
    out: list[str] = []
    strings: list = []
    c_blocks: list = []
    i, n = 0, len(raw)
    while i < n:
        if raw.startswith("%{", i):
            j = raw.find("%}", i + 2)
            j = n if j < 0 else j + 2
            c_blocks.append((i, j))
            out.append(_blank(raw[i:j]))
            i = j
            continue
        if raw.startswith("(*", i):
            depth, j = 1, i + 2
            while j < n and depth:
                if raw.startswith("(*", j):
                    depth, j = depth + 1, j + 2
                elif raw.startswith("*)", j):
                    depth, j = depth - 1, j + 2
                else:
                    j += 1
            out.append(_blank(raw[i:j]))
            i = j
            continue
        if raw.startswith("////", i):
            out.append(_blank(raw[i:]))
            break
        if raw.startswith("//", i):
            j = raw.find("\n", i)
            j = n if j < 0 else j
            out.append(_blank(raw[i:j]))
            i = j
            continue
        if raw.startswith("/*", i):
            j = raw.find("*/", i + 2)
            j = n if j < 0 else j + 2
            out.append(_blank(raw[i:j]))
            i = j
            continue
        ch = raw[i]
        if ch == '"':
            j = i + 1
            while j < n and raw[j] != '"':
                j += 2 if raw[j] == "\\" else 1
            strings.append((i, raw[i + 1:j]))
            out.append('"' + _blank(raw[i + 1:j]) + '"')
            i = j + 1
            continue
        if ch == "'":
            prev = raw[i - 1] if i else " "
            m = CHAR_LITERAL.match(raw, i)
            if m and not (prev.isalnum() or prev == "_"):
                out.append("'" + _blank(raw[i + 1:m.end() - 1]) + "'")
                i = m.end()
                continue
        out.append(ch)
        i += 1
    return Source(path, raw, "".join(out), strings, c_blocks)


# --------------------------------------------------------------------------
# Configuration
# --------------------------------------------------------------------------

@dataclasses.dataclass
class Config:
    assume: dict
    airlock_files: list
    boundary_files: list
    die_owner: str
    c_files: list
    legacy_c_loops: dict
    c_loop_free: list
    root_inline_c: list
    nonterminating: list
    payload_datatypes: dict
    raw_memory_files: list
    bounded_recursion: list
    dynamic_offsets: dict
    runtime_checks: dict
    ratchets: dict
    dir_ratchets: dict = dataclasses.field(default_factory=dict)

    @staticmethod
    def load(path: pathlib.Path) -> "Config":
        return Config.loads(path.read_text())

    @staticmethod
    def loads(text: str) -> "Config":
        data = tomllib.loads(text)
        return Config(
            assume=data["assume"],
            airlock_files=data["airlock"]["files"],
            boundary_files=data["boundary"]["files"],
            die_owner=data["boundary"]["die_owner"],
            c_files=data["c_sources"]["files"],
            legacy_c_loops=data["legacy_c_loops"],
            c_loop_free=data["c_sources"]["loop_free"],
            root_inline_c=data["boundary"]["root_inline_c"],
            nonterminating=data.get("nonterminating", []),
            payload_datatypes=data.get("payload_datatypes", {}),
            raw_memory_files=data.get("raw_memory", {}).get("files", []),
            bounded_recursion=data.get("bounded_recursion", []),
            dynamic_offsets=data.get("dynamic_buf_offsets", {}),
            runtime_checks=data.get("runtime_index_checks", {}),
            ratchets={key: data.get(table, {}) for key, (table, _) in RATCHETS.items()},
            dir_ratchets={r.table: data.get(r.table, {}) for r in DIR_RATCHETS},
        )

    def matches(self, path: str, patterns: list) -> bool:
        return any(fnmatch.fnmatchcase(path, p) for p in patterns)

    def is_boundary(self, path: str) -> bool:
        return self.matches(path, self.boundary_files)

    def is_airlock(self, path: str) -> bool:
        return self.matches(path, self.airlock_files)


# --------------------------------------------------------------------------
# Rule helpers
# --------------------------------------------------------------------------

class Report:
    def __init__(self, enabled: set):
        self.enabled = enabled
        self.items: list[Violation] = []

    def add(self, src: Source, offset: int, rule: str, message: str) -> None:
        if rule not in self.enabled:
            return
        line, col = src.position(offset)
        self.items.append(Violation(src.path, line, col, rule, message))

    def add_at(self, path: str, line: int, rule: str, message: str) -> None:
        if rule in self.enabled:
            self.items.append(Violation(path, line, 1, rule, message))


def scan(src: Source, report: Report, rule: str, pattern: str, message: str) -> None:
    for m in re.finditer(pattern, src.code):
        report.add(src, m.start(), rule, message.format(m=m.group(0).strip()))


# ATS001 -------------------------------------------------------------------

def rule_unsafe(src: Source, cfg: Config, report: Report) -> None:
    scan(src, report, "ATS001", r"\$UNSAFE\b|\$UN\b", "{m}: unsafe module access")
    for offset, text in src.strings:
        if re.search(r"unsafe\.(sats|dats)$", text):
            report.add(src, offset, "ATS001", f"staload of {text}")


# ATS002 -------------------------------------------------------------------

def rule_axioms(src: Source, cfg: Config, report: Report, proof_impls: set) -> None:
    scan(src, report, "ATS002", r"\b(castfn|praxi|castvwtp\w*|\$solver_assert)\b",
         "{m}: unchecked cast or axiom")
    for m in re.finditer(r"\b(?:extern\s+)?(prfun|prfn)\s+([A-Za-z_]\w*)", src.code):
        name = m.group(2)
        header_end = src.code.find("\n", m.end())
        line = src.code[m.end():header_end if header_end >= 0 else len(src.code)]
        has_body = re.search(r"(?<![<>=!:])=(?![<>=])", line) is not None
        if not has_body and name not in proof_impls:
            report.add(src, m.start(), "ATS002", f"{m.group(1)} {name} has no proof (axiom)")


# ATS003 -------------------------------------------------------------------

def rule_assume(src: Source, cfg: Config, report: Report, seen: dict) -> None:
    for m in re.finditer(r"\bassume\s+([A-Za-z_]\w*)", src.code):
        name = m.group(1)
        expected = cfg.assume.get(name)
        if expected is None:
            report.add(src, m.start(), "ATS003", f"assume {name}: not one of the approved owners")
        elif expected != src.path:
            report.add(src, m.start(), "ATS003", f"assume {name} belongs in {expected}")
        seen.setdefault(name, []).append((src.path, m.start()))


# ATS004 -------------------------------------------------------------------

def rule_static_lift(src: Source, cfg: Config, report: Report) -> None:
    if cfg.is_airlock(src.path):
        return
    scan(src, report, "ATS004", r"\b(g1ofg0|g0ofg1)\w*\b",
         "{m}: index conversion outside airlock (use airlock_int / airlock_int0)")


# ATS005 -------------------------------------------------------------------

def rule_exhaustive(src: Source, cfg: Config, report: Report) -> None:
    scan(src, report, "ATS005", r"\bcase-|\bcase\b(?![+\-])", "{m}: use exhaustive case+")
    scan(src, report, "ATS005", r"\bval-", "val-: refutable binding, use val+")
    scan(src, report, "ATS005", r"\bval\s+~?(?=[A-Z][A-Za-z0-9_]*\s*\()",
         "refutable constructor binding, use val+")
    scan(src, report, "ATS005", r"\$showtype\b", "$showtype left in source")


# ATS006 -------------------------------------------------------------------

OPENERS = {"(", "[", "{", "let", "begin", "where", "local"}
CLOSERS = {")", "]", "}", "end"}
TOKEN = re.compile(r"[()\[\]{}]|\b(?:let|begin|where|local|end|case[+\-]?|of)\b|\|")
LITERAL_ARM = re.compile(r"~?\s*(?:-?\d+[uUlL]*|0[xX][0-9a-fA-F]+[uUlL]*|'.*'|~\d+)")
CATCH_ALL_ARM = re.compile(r"_|~?\s*(?!(?:true|false)\b)[a-z_][A-Za-z0-9_']*")


def _case_start(code: str, offset: int) -> int | None:
    """Offset of the `case` keyword owning the arm at offset (same nesting)."""
    depth = 0
    tokens = list(TOKEN.finditer(code, 0, offset))
    for m in reversed(tokens):
        tok = m.group(0)
        if tok in CLOSERS:
            depth += 1
        elif tok in OPENERS:
            if depth == 0:
                return None
            depth -= 1
        elif depth == 0 and tok.startswith("case"):
            return m.start()
    return None


def _arms(src: Source, case_at: int, upto: int) -> list[str]:
    """Raw pattern text of every depth-0 arm between `of` and upto."""
    of = re.compile(r"\bof\b").search(src.code, case_at)
    if not of:
        return []
    arms, depth, i = [], 0, of.end()
    for m in TOKEN.finditer(src.code, of.end(), upto):
        tok = m.group(0)
        if tok in OPENERS:
            depth += 1
        elif tok in CLOSERS:
            depth -= 1
        elif tok.startswith("case") and depth == 0:
            break
        elif tok == "|" and depth == 0:
            arrow = src.code.find("=>", m.end())
            if 0 <= arrow < upto + 2:
                arms.append(src.raw[m.end():arrow].strip())
    del i
    return arms


TUPLE_CATCH_ALL = re.compile(r"@?\(\s*(?:_|[a-z][A-Za-z0-9_']*)(?:\s*,\s*(?:_|[a-z][A-Za-z0-9_']*))*\s*\)")


def rule_wildcards(src: Source, cfg: Config, report: Report) -> None:
    for m in re.finditer(r"\|\s*(~?\s*[a-z_][A-Za-z0-9_']*|@?\([^()|]*\))\s*=>", src.code):
        pattern = m.group(1).replace(" ", "")
        if TUPLE_CATCH_ALL.fullmatch(pattern):
            case_at = _case_start(src.code, m.start())
            if case_at is not None and _arms(src, case_at, m.start()):
                report.add(src, m.start(), "ATS006", f"catch-all tuple arm '{pattern}': list every combination")
            continue
        if not CATCH_ALL_ARM.fullmatch(pattern):
            continue
        case_at = _case_start(src.code, m.start())
        if case_at is None:
            report.add(src, m.start(), "ATS006", f"catch-all arm '{pattern}' with no owning case")
            continue
        others = [a for a in _arms(src, case_at, m.start()) if a]
        if others and all(LITERAL_ARM.fullmatch(a) for a in others):
            continue
        report.add(src, m.start(), "ATS006",
                   f"catch-all arm '{pattern}' over a datatype: list every constructor")


# ATS007 / ATS008 / ATS009 ----------------------------------------------------

ROOT_LINE = re.compile(r'\s*(?:%\{[#^$]?|%\}|#include\s+"[\w/.]+"|#define\s+\w+\s+1|ANTH_[A-Z0-9_]+\(\))?\s*')


def rule_inline_c(src: Source, cfg: Config, report: Report) -> None:
    if cfg.matches(src.path, cfg.root_inline_c):
        for start, end in src.c_blocks:
            for k, line in enumerate(src.raw[start:end].split("\n")):
                if not ROOT_LINE.fullmatch(line):
                    line_no, _ = src.position(start)
                    report.add_at(src.path, line_no + k, "ATS007",
                                  "root-cell block may only #include, #define X 1 or call ANTH_*()")
        return
    if cfg.is_boundary(src.path):
        return
    for start, _ in src.c_blocks:
        report.add(src, start, "ATS007", "inline C block outside a boundary file")


BINDING = re.compile(r'^(mac|ext|sta)#(\w*)$')


def _bound_name(src: Source, offset: int) -> str | None:
    head = src.code[max(0, offset - 4000):offset]
    decls = list(re.finditer(r"\bfun\s+(?:\{[^}]*\}\s*)*([A-Za-z_]\w*)", head))
    return decls[-1].group(1) if decls else None


def rule_bindings(src: Source, cfg: Config, report: Report, ats_impls: set) -> None:
    boundary = cfg.is_boundary(src.path)
    for offset, text in src.strings:
        m = BINDING.match(text)
        if not m:
            continue
        if m.group(2).startswith("anth_die"):
            if src.path != cfg.die_owner:
                report.add(src, offset, "ATS008",
                           f"{text}: termination primitives are declared only in {cfg.die_owner}")
            continue
        if boundary:
            continue
        name = _bound_name(src, offset)
        if name and name in ats_impls:
            continue  # ATS-implemented function exported under a C name
        report.add(src, offset, "ATS008", f"{text}: C import outside a boundary file")


def rule_escapes(src: Source, cfg: Config, report: Report) -> None:
    scan(src, report, "ATS009",
         r"\$extfcall\b|\$extmcall\b|\$effmask\w*|\$vcopyenv\w*|\$tempenver\b"
         r"|\$raise\b|\btry\b|\bexception\b|\bwhile\*?\b|\bfor\*?\b"
         r"|\bptr0_(?:get|set)\b|\bptr_(?:get|set)0\b",
         "{m}: escape from typed control/memory")
    if not cfg.is_boundary(src.path):
        scan(src, report, "ATS009", r"\$ext(?:val|ype|ype_struct|kind)\b|\bextern\s+(?:val|var)\b",
             "{m}: C value import outside a boundary file")


# ATS010 -------------------------------------------------------------------

DECL_HEAD = re.compile(
    r"(?m)^[ \t]*(fun|fnx|and|implement|implmnt)\b\s*"
    r"(?:\{[^{}]*\}\s*)*([A-Za-z_][A-Za-z0-9_']*)")
TOP_BOUNDARY = re.compile(
    r"(?m)^(?:val|var|typedef|vtypedef|viewtypedef|datatype|datavtype|dataviewtype|"
    r"dataprop|dataview|extern|staload|dynload|macdef|local|in|end|absvtype|abstype|"
    r"absviewtype|assume|stadef|sortdef|#include|#define)\b")
# ATS010 / ATS014 read a recursive body to its end. A column-0 `in` / `end` closes the `let`
# of a top-level body, not the declaration, so recursion past it counts; `fn` / `prfn` /
# `prfun` and the other column-0 declarations start a declaration of their own (a
# non-recursive `fn` after a `fun` is its caller, not part of the recursion).
RECURSION_BOUNDARY = re.compile(
    TOP_BOUNDARY.pattern.replace("|in|end|", "|").replace(
        "#define)", "#define|fn|prfn|prfun|praxi|castfn|primplement|primplmnt|overload|symintr)"))
assert "|in|" not in RECURSION_BOUNDARY.pattern and "|fn|" in RECURSION_BOUNDARY.pattern
PARAMS = re.compile(r"\s*(?:<[^<>]*>\s*)?(?:\{[^{}]*\}\s*|\.<[^>]*>\.\s*)*\(")


def _header_end(code: str, start: int, stop: int) -> int:
    depth = 0
    for i in range(start, stop):
        ch = code[i]
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        elif ch == "=" and depth == 0:
            before, after = code[i - 1] if i else " ", code[i + 1] if i + 1 < stop else " "
            if before not in "<>=!:-" and after not in "<>=":
                return i
    return -1


def collect_metrics(sources: list[Source]) -> set:
    """Names whose declaration (fun/extern fun) carries a .< >. metric."""
    names = set()
    for src in sources:
        for m in re.finditer(r"\bfun\s+(?:\{[^{}]*\}\s*)*([A-Za-z_]\w*)", src.code):
            end = _header_end(src.code, m.end(), min(len(src.code), m.end() + 2000))
            stop = end if end >= 0 else src.code.find("\n", m.end())
            if ".<" in src.code[m.end():stop]:
                names.add(m.group(1))
    return names


def rule_metrics(src: Source, cfg: Config, report: Report, metric_names: set) -> None:
    _metrics(src, cfg, report, metric_names)


COUNTS: dict = {}


LOCAL_END = re.compile(r"[ \t]*(?:val|var|prval|fun|fn|fnx|implement)\b")


def _body_bound(code: str, head: re.Match, bounds: list) -> int:
    """End of a declaration's body. A local (indented) fun ends at the first later
    line indented no deeper that starts a sibling declaration: `val () = f(...)`
    after `fun f ...` in the same let is the caller, not a recursive call."""
    nxt = next(b for b in bounds if b > head.start())
    indent = len(head.group(0)) - len(head.group(0).lstrip(" \t"))
    if indent == 0:
        return nxt
    pos = code.find("\n", head.start())
    while 0 <= pos < nxt:
        line = pos + 1
        width = len(code[line:nxt]) - len(code[line:nxt].lstrip(" \t"))
        if width <= indent and LOCAL_END.match(code, line):
            return line
        pos = code.find("\n", line)
    return nxt


def _recursion_end(code: str, head: re.Match, top: list) -> int:
    """End of a declaration's body for ATS010 / ATS014. A column-0 declaration ends at the
    next column-0 declaration (`top`): its nested funs, `in` and `end` belong to it. A local
    (indented) fun ends at the first later line indented less (the enclosing `in` / `end`),
    or indented no deeper that starts a sibling declaration (`val () = f(...)` after
    `fun f ...` in the same let is the caller, not a recursive call)."""
    indent = len(head.group(0)) - len(head.group(0).lstrip(" \t"))
    if indent == 0:
        return next(b for b in top if b > head.start())
    pos = code.find("\n", head.start())
    while pos >= 0:
        line = pos + 1
        eol = code.find("\n", line)
        text = code[line:eol if eol >= 0 else len(code)]
        width = len(text) - len(text.lstrip(" \t"))
        if text.strip() and (width < indent or (width == indent and RECURSION_SIBLING.match(code, line))):
            return line
        pos = eol
    return len(code)


RECURSION_SIBLING = re.compile(r"[ \t]*(?:val|var|prval|fun|fn|fnx|and|implement|implmnt|prfn|prfun)\b")


def _metrics(src: Source, cfg: Config, report: Report, metric_names: set) -> None:
    exempt = {(e["file"], e["name"]) for e in cfg.nonterminating}
    bounded = {(e["file"], n) for e in cfg.bounded_recursion for n in e["names"]}
    code = src.code
    heads = [m for m in DECL_HEAD.finditer(code) if PARAMS.match(code, m.end())]
    bounds = sorted({m.start() for m in heads if code[m.start()] not in " \t"}
                    | {m.start() for m in RECURSION_BOUNDARY.finditer(code)} | {len(code)})
    groups: list[list] = []
    for m in heads:
        if m.group(1) == "and" and groups:
            groups[-1].append(m)
        else:
            groups.append([m])
    for group in groups:
        names = {m.group(2) for m in group}
        calls = re.compile(r"(?<![.\w'])(" + "|".join(map(re.escape, names)) + r")\s*[({<]")
        members = []
        for m in group:
            nxt = _recursion_end(code, m, bounds)
            end = _header_end(code, m.end(), nxt)
            if end < 0:
                continue
            callees = {c.group(1) for c in calls.finditer(code, end + 1, nxt)}
            members.append((m, end, callees))
        edges = {m.group(2): callees for m, _, callees in members}
        for m, end, _ in members:
            name = m.group(2)
            if not _on_cycle(name, edges):
                continue
            nxt = _recursion_end(code, m, bounds)
            grows = non_tail_calls(code, end + 1, nxt, calls)
            if grows:
                COUNTS.setdefault("non_tail", []).append((src.path, name, grows))
                if (src.path, name) not in bounded:
                    report.add(src, m.start(), "ATS014",
                               f"{name}: {grows} non-tail recursive call(s): use an accumulator, an in-place walk "
                               f"or a fixed arena (or list a statically bounded depth in [[bounded_recursion]])")
            header = code[m.start():end]
            if ".<" in header or (m.group(1) in ("implement", "implmnt") and name in metric_names):
                continue
            if (src.path, name) in exempt:
                continue
            report.add(src, m.start(), "ATS010", f"{name}: recursive without termination metric .<...>.")


# `a andalso f(x)` / `a orelse f(x)` are if-expressions: the call is in tail position.
TAIL_BEFORE = re.compile(r"(?:\bthen|\belse|\bin|\bandalso|\borelse|=>|\(|;|^)\s*$")
TAIL_AFTER = re.compile(r"^\s*(?:\bend\b|\)|\||\belse\b|$)")


def _call_end(code: str, open_at: int, stop: int) -> int:
    depth = 0
    for i in range(open_at, stop):
        if code[i] in "([{":
            depth += 1
        elif code[i] in ")]}":
            depth -= 1
            if depth == 0:
                return i + 1
    return stop


# Proof steps erased before code generation: ATS2 still emits a tail jump
# (ATSINSmove_tlcal) for `val r = f(xs) prval () = fold@(l) in r end`.
ERASED = r"(?:\s*prval\s*\(\)\s*=\s*fold@\([^()]*\))*"


def _bound_tail(before: str, after: str) -> bool:
    bound = re.search(r"\bval\s+(\w+|\(\))\s*=\s*$", before)
    if not bound:
        return False
    name = re.escape(bound.group(1))
    result = r"(?:\(\)|fold@\([^()]*\))" if bound.group(1) == "()" else name
    return re.match(ERASED + r"\s*in\s+" + result + r"\s+end\b", after) is not None


def non_tail_calls(code: str, body_start: int, body_end: int, calls: re.Pattern) -> int:
    count = 0
    for c in calls.finditer(code, body_start, body_end):
        before = code[max(body_start, c.start() - 40):c.start()]
        paren = code.find("(", c.start(1), body_end)
        after = code[_call_end(code, paren, body_end):body_end]
        if re.search(r"\bval\s+[^=]*=\s*$", before):
            count += 0 if _bound_tail(before, after) else 1
        elif not TAIL_BEFORE.search(before):
            count += 1
        elif not (TAIL_AFTER.match(after) or re.match(r"\s*;\s*fold@\([^()]*\)\s*\)", after)):
            count += 1
    return count


def _on_cycle(start: str, edges: dict) -> bool:
    seen, stack = set(), list(edges.get(start, ()))
    while stack:
        cur = stack.pop()
        if cur == start:
            return True
        if cur in seen:
            continue
        seen.add(cur)
        stack.extend(edges.get(cur, ()))
    return False


# ATS012 / ATS013 ------------------------------------------------------------

def rule_payload_datatypes(src: Source, cfg: Config, report: Report) -> None:
    heads = list(re.finditer(r"(?m)^[ \t]*datatype\s+([A-Za-z_]\w*)", src.code))
    for k, m in enumerate(heads):
        stop = re.compile(r"(?m)^[ \t]*(?:datatype|datavtype|dataviewtype|fun|fn|fnx|typedef|vtypedef|implement|"
                          r"staload|macdef|extern|abstype|absvtype|absviewtype|#)").search(src.code, m.end())
        body = src.code[m.end():stop.start() if stop else len(src.code)]
        payload = re.search(r"\bof\s+(?!\(\s*\))", body)   # `of ()` is nullary: no box
        if payload and cfg.payload_datatypes.get(m.group(1)) != src.path:
            report.add(src, m.start(), "ATS012",
                       f"datatype {m.group(1)} has payload constructors: use datavtype (consumed with ~) or a flat record")


RAW_MEMORY = re.compile(r"\b(mem_byte|mem_set_byte|mem_i32|mem_set_f32|mem_ptr_at|ptr_string)\b")


def rule_raw_memory(src: Source, cfg: Config, report: Report) -> None:
    if cfg.is_boundary(src.path) or cfg.matches(src.path, cfg.raw_memory_files):
        return
    scan(src, report, "ATS013", RAW_MEMORY.pattern, "{m}: unchecked C memory access (use Buf accessors)")


# ATS037 -------------------------------------------------------------------
# A typed array is made and freed through mem_array_* (src/mem_array.hats), which counts it in
# mem_live. Element reads and writes on an array already made (arrayptr_get_at / set_at /
# exch_at) are typed accesses, not storage, and stay free. src/mem.dats owns the Buf bytes and
# builds them with the prelude itself.
PRELUDE_ARRAY = re.compile(r"(?<!fun )(?<!fn )(?<!implement )\barrayptr_(?!(?:get|set|exch)_at(?:_gint|_guint)?\b)\w+\s*[<({]")
ARRAY_OWNERS = ("src/mem_array.hats", "src/mem.dats")


def rule_prelude_arrays(src: Source, cfg: Config, report: Report) -> None:
    if src.path in ARRAY_OWNERS or not src.path.startswith(("src/", "tests/")):
        return
    scan(src, report, "ATS037", PRELUDE_ARRAY.pattern,
         "{m}: prelude array storage outside src/mem_array.hats (use mem_array_*)")


# ATS015 -------------------------------------------------------------------

# Renamed per-access wrappers (bv_get, field_set32, ...) are the same dynamic
# access and count too; their own definitions (`fun bv_get(`) do not.
DYNAMIC_OFFSET = re.compile(r"(?<!fun )\b(?:buf_(?:get|set|get32|set32|get_or_zero|set_f32)"
                            r"|bv_(?:get|set|get32|set32)|field_(?:get|set|get32|set32))\s*\(")
# Run-time index checks: each one is an index the type checker did not prove.
RUNTIME_CHECK = re.compile(r"(?<!fun )\b(?:airlock_below|airlock_word|airlock_span|bufn_index|slot_check)\s*[({]")


def rule_dynamic_offsets(src: Source, cfg: Config, report: Report) -> None:
    if src.path in ("src/mem.sats", "src/mem.dats"):
        return
    count = len(DYNAMIC_OFFSET.findall(src.code))
    COUNTS.setdefault("dynamic_offsets", {})[src.path] = count
    frozen = cfg.dynamic_offsets.get(src.path, 0)
    if count > frozen:
        report.add_at(src.path, 1, "ATS015",
                      f"{count} dynamic Buf offset accesses > frozen {frozen}: use BufN and bufn_* with proven indices")


def rule_runtime_checks(src: Source, cfg: Config, report: Report) -> None:
    if src.path.startswith("src/airlock.") or src.path in ("src/mem.sats", "src/mem.dats"):
        return
    count = len(RUNTIME_CHECK.findall(src.code))
    COUNTS.setdefault("runtime_checks", {})[src.path] = count
    frozen = cfg.runtime_checks.get(src.path, 0)
    if count > frozen:
        report.add_at(src.path, 1, "ATS016",
                      f"{count} run-time index checks > frozen {frozen}: prove the index (static bounds, one span/record check)")


# ATS017-ATS022 --------------------------------------------------------------
# Per-file ratchets: the count may only go down; a module scan lowers its files.

SILENT_CLAMP = re.compile(r"(?<!fun )\bairlock_nat\s*\(\s*imax\s*\(\s*0\s*,")
AIRLOCK_NAT = re.compile(r"(?<!fun )\bairlock_nat\s*\(")
SEEN_CALL = re.compile(r"(?<!fun )\bseen_(?:int|uint|buf)\s*\(")
SATS_FUN = re.compile(r"^[ \t]*fun\b[^\n]*?\)\s*:\s*(?:<[^<>]*>\s*)?int\s*(?:=\s*\"[^\"]*\")?\s*$", re.M)
SENTINEL_DOC = re.compile(r"~1|-1\b")
PLAIN_CLAMP = re.compile(r"(?<!fun )\bimax\s*\(\s*0\s*,")
# A public declaration ending in ": int", possibly spread over several lines; C-bound
# declarations (= "mac#..."/"ext#...") are the frozen C boundary and are not counted.
BARE_INT_FUN = re.compile(r"^[ \t]*fun\b[^=;]*?\)\s*:\s*(?:<[^<>]*>\s*)?int\s*$", re.M)

# key -> (toml table, rule)
RATCHETS = {
    "silent_clamps": ("silent_clamps", "ATS017"),
    "airlock_nats": ("airlock_nats", "ATS018"),
    "unjustified_seen": ("unjustified_seen", "ATS019"),
    "untyped_sentinels": ("untyped_sentinels", "ATS020"),
    "unjustified_clamps": ("unjustified_clamps", "ATS021"),
    "bare_int_returns": ("bare_int_returns", "ATS022"),
}


def _seen_unjustified(src: Source) -> int:
    lines = src.raw.split("\n")
    count = 0
    for m in SEEN_CALL.finditer(src.code):
        line, _ = src.position(m.start())
        here = lines[line - 1]
        above = lines[line - 2] if line >= 2 else ""
        if "(*" not in here and "(*" not in above:
            count += 1
    return count


def _justified(src: Source, pattern: "re.Pattern", marker: str) -> int:
    hits = list(pattern.finditer(src.code))
    if not hits:
        return 0
    lines = src.raw.split("\n")
    count = 0
    for m in hits:
        line, _ = src.position(m.start())
        here = lines[line - 1]
        above = lines[line - 2] if line >= 2 else ""
        if marker not in here and marker not in above:
            count += 1
    return count


def _public_sats(src: Source) -> bool:
    return src.path.endswith(".sats") and "/private/" not in src.path and "_internal." not in src.path


def _bare_int_returns(src: Source) -> int:
    return len(BARE_INT_FUN.findall(src.code)) if _public_sats(src) else 0


def _untyped_sentinels(src: Source) -> int:
    if not src.path.endswith(".sats") or "/private/" in src.path or "_internal." in src.path:
        return 0
    count = 0
    lines = src.raw.split("\n")
    for m in SATS_FUN.finditer(src.code):
        line, _ = src.position(m.start())
        # The comment block directly above this declaration (contiguous lines up to
        # the previous declaration or a blank line), plus the declaration itself.
        k = line - 2
        doc = [lines[line - 1]]
        while k >= 0 and lines[k].strip() and not re.match(r"\s*(fun|fn|typedef|datatype|stadef|staload)\b", lines[k]):
            doc.append(lines[k])
            k -= 1
        if SENTINEL_DOC.search("\n".join(doc)):
            count += 1
    return count


def rule_ratchets(src: Source, cfg: Config, report: Report) -> None:
    if src.path.startswith("src/airlock.") or not src.path.endswith(ATS_SUFFIXES):
        return
    counts = {
        "silent_clamps": len(SILENT_CLAMP.findall(src.code)),
        "airlock_nats": len(AIRLOCK_NAT.findall(src.code)),
        "unjustified_seen": _seen_unjustified(src),
        "untyped_sentinels": _untyped_sentinels(src),
        "unjustified_clamps": _justified(src, PLAIN_CLAMP, "(* clamp:"),
        "bare_int_returns": _bare_int_returns(src),
    }
    for key, count in counts.items():
        COUNTS.setdefault(key, {})[src.path] = count
        frozen = cfg.ratchets[key].get(src.path, 0)
        if count > frozen:
            table, rule = RATCHETS[key]
            report.add_at(src.path, 1, rule, f"{count} > frozen {frozen} ({RULES[rule]})")


# Per-module ratchets (ATS024-ATS034, ATS036, ATS038, ATS039) ---------------------------
# Counted over src/ only, comments and strings blanked, summed per module (ats_modules.module_of:
# the directory, cut at private/). The table holds today's count of each module; a count above
# it fails, and a count below it fails too until the row is lowered, so every table equals the
# tree and only falls. A module that reaches 0 leaves the table and from then on stops any
# commit that brings the pattern back. Print a table: ats_purity.py --freeze TABLE.

# ATS036: the signal of ats_paranoid PX13 / PX17 / PX18 that carries no tag there.
# A result thrown away with `val _ =` (no reason comment on the line or the one above).
DISCARD = re.compile(r"\bval\s+_\s*[=:]|\bignoret\b")
# A run-time abort or narrowing in place of a proof (PX13; also used by ats_paranoid). A `*_failed` name is not an
# abort: in this code base it names a function that reports or builds a failure result and returns.
ABORT_CALL = re.compile(r"\b(?<!fun )(?<!fn )(?:airlock_nat|nat_ix|assertloc|assert_errmsg\w*|assert\w*|abort|exit|"
                        r"exit_errmsg\w*|\w+_die|anth_die\w*|\w+_(?:abort|panic|fatal|crash|unreachable))\s*\(")
# The narrow part of PX18: an error-named constructor answered with a constant.
CONSTANT_ARM = re.compile(r"\b([A-Z]\w*)\s*(?:\([^()]*\))?\s*=>\s*(?:~?\d+[uUlL]*|true|false|\(\)|~1)\s*"
                          r"(?=$|\||\n|end\b|\))")
ERROR_NAME = re.compile(r"Rejected|Overflow|Error|Failed|Invalid|Exhausted")


# A release function (its name ends in _free: text_file_free, file_read_free ...) consumes a value and
# gives its memory back; an error constructor it meets has nothing to release, so its arm answers ().
# That arm drops no signal: the destructor does not handle the error, the place that produced the
# error did. Only that arm is exempt: an error arm of a release function that answers a value (false,
# 0, ~1) still counts. The body is the text from the `implement` / `fun` / `fn` of the name to the next
# declaration at column 0 (user decision 2026-12-20).
RELEASE_HEAD = re.compile(r"(?m)^(?:implement|fun|fn|fnx)\s+(?:\{[^{}]*\}\s*)*[A-Za-z_]\w*_free\b")
DECLARATION_START = re.compile(r"(?m)^(?:implement|primplement|fun|fn|fnx|prfun|prfn|and|val|var|extern|typedef|"
                               r"vtypedef|datatype|datavtype|dataprop|dataview|staload|macdef|local|absvtype|"
                               r"abstype|stadef|overload|#)\b")


# A question whose answer is its argument's own index (`implement ready{b}(status): bool(b) =`, int(c) alike). The type
# checker accepts an arm there only when the constructor carries that index, so the answer false still says
# "refused" to every caller and no signal is lost. Only an arm of a constructor without a payload is exempt:
# one that drops a payload (`EffectFailed(_) => false`) loses the reason and still counts.
INDEX_ANSWER_HEAD = re.compile(r"(?m)^(?:implement|fun|fn)\s+[A-Za-z_]\w*\s*\{\s*([a-z]\w*)\s*(?::\s*(?:bool|int)\s*)?\}\s*"
                               r"\((?:[^()]|\([^()]*\))*\)\s*:(?:<[^<>]*>)?\s*(?:bool|int)\(\1\)\s*=")
EMPTY_ARM = re.compile(r"\w+\s*(?:\(\s*\))?\s*=>\s*(?:true|false|\d+)\s*\Z")


def _bodies(head: re.Pattern, code: str) -> list:
    spans = []
    for m in head.finditer(code):
        nxt = DECLARATION_START.search(code, m.end())
        spans.append((m.start(), nxt.start() if nxt else len(code)))
    return spans


def error_to_constant(src: Source) -> list:
    arms = [m for m in CONSTANT_ARM.finditer(src.code) if ERROR_NAME.search(m.group(1))]
    released, answered = _bodies(RELEASE_HEAD, src.code), _bodies(INDEX_ANSWER_HEAD, src.code)

    def inside(m, spans) -> bool:
        return any(start <= m.start() < end for start, end in spans)

    return [m for m in arms
            if not (m.group(0).split("=>", 1)[1].strip() == "()" and inside(m, released))
            and not (EMPTY_ARM.match(m.group(0)) and inside(m, answered))]


@dataclasses.dataclass(frozen=True)
class DirRatchet:
    rule: str
    table: str
    count: object                      # (Source, context) -> int
    applies: object = None             # path -> bool (None: every src/ file)


def _calls(rule: str):
    return lambda src, ctx: call_counts(src).get(rule, 0)


def _not_airlock(path: str) -> bool:
    return not path.startswith("src/airlock.")


def _pure(path: str) -> bool:
    """The pure core: outside the shell and the capability owners (ats_modules)."""
    return not modules.in_effect_region(modules.module_of(path))


# Counted calls, one scan per file: a call of one of the names, not its own declaration or
# implementation. rule -> names (alternation).
CALL_NAMES = {
    # ATS024: effects in the pure core (a log line, a counter, a GL call, an ingress rejection).
    "ATS024": r"println!|print!|prerr\w*!?|fprint\w*!?|log_(?:error|warn|info|debug)(?:_at)?|diag_\w+"
              r"|report_failure(?:_at)?|performance_\w+|gl[A-Z]\w*|ingress_reject\w*",
    # ATS025: forgetting a type and taking it back at run time.
    "ATS025": r"airlock_int|airlock_int0|airlock_pos|airlock_i32",
    # ATS026: checked narrowing (abort or clamp) and the boxing nat_ix parser.
    "ATS026": r"checked_nat|checked_upto|checked_between|checked_flag|checked_or_neg1|nat_ix",
    # ATS031 (part): the checked length setter.
    "ATS031": r"buf_set_len_checked",
    # ATS032: index-dropping plain arithmetic of common.hats.
    "ATS032": r"iadd|isub|imul|idiv|imod",
    # ATS034: copies whose range is checked (or not) at run time inside C.
    "ATS034": r"buf_append_at|buf_copy_range|buf_move_within|buf_copy_to_ptr",
}
COUNTED_CALL = re.compile(r"\b(?<!fun )(?<!fn )(?<!implement )(?<!macdef )(?:"
                          + "|".join(f"(?P<{r}>{n})" for r, n in CALL_NAMES.items()) + r")\s*\(")


# The one ATS024 exception: a measurement of the debug probe (user decision 2026-12-21, docs/saf_cekirdek.md
# §9). The pure core's phase times are taken by the shell; a build configured with
# -DANTHRACITE_PHASE_PROBE=ON (patsopt -DATS ANTHRACITE_PHASE_PROBE, off by default and never in Release,
# check-perf or verify.sh) also times the old sub-intervals inside the core and reads the heap
# allocations of a shaping call (user decision 2026-12-24). patsopt drops such a block
# before type checking when the flag is off, so the release program holds no trace of it. Exempt are
# only performance_mark / performance_mark_end and the reading performance_here, and only inside a block of exactly this flag with no
# #else / #elif / nested condition (whose other branch would be compiled in the release program).
PROBE_BLOCK = re.compile(r"(?ms)^[ \t]*#ifdef[ \t]+ANTHRACITE_PHASE_PROBE[ \t]*$(.*?)^[ \t]*#endif\b")
PROBE_INNER_CONDITION = re.compile(r"(?m)^[ \t]*#(?:else|elif|if|ifdef|ifndef)\b")
PROBE_MEASURE = re.compile(r"performance_(?:mark(?:_end)?|here)\s*\(")


def probe_spans(code: str) -> list:
    """(start, end) of each debug-probe block that may hold exempt measurements."""
    return [m.span(1) for m in PROBE_BLOCK.finditer(code) if not PROBE_INNER_CONDITION.search(m.group(1))]


def call_counts(src: Source) -> dict:
    cached = getattr(src, "_calls", None)
    if cached is None:
        cached = {}
        spans = probe_spans(src.code)
        for m in COUNTED_CALL.finditer(src.code):
            if (m.lastgroup == "ATS024" and PROBE_MEASURE.match(src.code, m.start())
                    and any(start <= m.start() < end for start, end in spans)):
                continue
            cached[m.lastgroup] = cached.get(m.lastgroup, 0) + 1
        src._calls = cached
    return cached


# Declarations with a parameter list (fun / fn / fnx / and / implement), their header and body.
DECL = re.compile(r"(?m)^[ \t]*(fun|fn|fnx|and|implement|implmnt|prfun|prfn)\b\s*"
                  r"(?:\{[^{}]*\}\s*)*([A-Za-z_][A-Za-z0-9_']*)")


def declarations(src: Source) -> list:
    """(kind, name, header after the name, body) of every declaration with a body, cached.
    A column-0 `in` / `end` ends the body (ATS030 counts with this cut)."""
    return _declarations(src, "_decls", TOP_BOUNDARY)


# A column-0 `in` / `end` closes a `local` block, but it is also the `in` / `end` of a top-level
# `let` (`implement f(x) = let ... in if x then ... end`): ATS029 reads the body past it.
BODY_BOUNDARY = re.compile(TOP_BOUNDARY.pattern.replace("|in|end|", "|"))
assert BODY_BOUNDARY.pattern != TOP_BOUNDARY.pattern


def whole_declarations(src: Source) -> list:
    """declarations(src) whose bodies run on over a column-0 `in` / `end` (ATS027, ATS029)."""
    return _declarations(src, "_whole_decls", BODY_BOUNDARY)


def _declarations(src: Source, attr: str, boundary: re.Pattern) -> list:
    cached = getattr(src, attr, None)
    if cached is not None:
        return cached
    code = src.code
    heads = [m for m in DECL.finditer(code) if PARAMS.match(code, m.end())]
    bounds = sorted({m.start() for m in heads} | {m.start() for m in boundary.finditer(code)} | {len(code)})
    out = []
    for m in heads:
        nxt = _body_bound(code, m, bounds)
        end = _header_end(code, m.end(), nxt)
        if end < 0:
            out.append((m.group(1), m.group(2), code[m.end():nxt], ""))
        else:
            out.append((m.group(1), m.group(2), code[m.end():end], code[end + 1:nxt]))
    object.__setattr__(src, attr, out)
    return out


# ATS027: a ~1 sentinel produced by a function typed plain int, or held in a plain int var.
RETURNS_INT = re.compile(r"\)\s*:\s*(?:<[^<>]*>\s*)?int\s*$")
PRODUCES_SENTINEL = re.compile(r"(?:^|\bthen|\belse|=>|\bin)\s*~1\b(?!\s*[-+*/<>=])")
SENTINEL_VAR = re.compile(r"\bvar\s+\w+\s*:\s*int\s*=\s*~1\b")
# ATS028: a found/ok flag beside an unindexed value, and its "not found" value.
RECORD_TYPEDEF = re.compile(r"\b(?:typedef|vtypedef|viewtypedef)\s+\w+[^=\n]*=\s*@\{[^{}]*\}")
FLAG_FIELD = re.compile(r"\b(?:found|ok)\s*=\s*bool\b(?!\s*\()")
# The "not found" value is counted where it is produced; a `case` arm that matches it (`@{found = false, ...} =>`)
# is a consumer, whose record type is already counted by FLAG_FIELD when its flag is not indexed.
NOT_FOUND_VALUE = re.compile(r"@\{[^{}]*?\b(?:found|ok)\s*=\s*false\b[^{}]*\}(?!\s*=>)|@\(\s*false\s*,\s*(?:0|~1)\s*\)(?!\s*=>)")
# ATS029: a bool parameter that selects behaviour.
BOOL_PARAM = re.compile(r"\b([a-z_]\w*)\s*:\s*bool\b(?!\s*\()")
# ATS030: fuel instead of a real measure.
FUEL = re.compile(r"\b\w*fuel\w*\s*:|\.<[^>]*\bfuel\w*")
# ATS031: run-time capacity branches and the checked length setter.
CAPACITY = re.compile(r"\b(?:bufn_capacity|buf_cap)\s*\(")
IF_CONDITION = re.compile(r"\bif\b((?:(?!\bthen\b)[^;])*?)\bthen\b", re.S)
INT_KINDS = "src/foundation/int_kinds.sats"
INT_KIND = re.compile(r"(?m)^[ \t]*typedef\s+(\w+)\s*=\s*int\s*$")


def _untyped_local_sentinels(src: Source, ctx: dict) -> int:
    n = len(SENTINEL_VAR.findall(src.code))
    if "~1" not in src.code:
        return n
    for kind, _, header, body in whole_declarations(src):
        if kind not in ("prfun", "prfn") and body and RETURNS_INT.search(header) \
                and PRODUCES_SENTINEL.search(body):
            n += 1
    return n


RECORD_TYPE = re.compile(r"@\{[^{}]*\}")
RECORD_FIELD = re.compile(r"(?:^|[{,])\s*([a-z_]\w*)\s*=")
FOUND_TYPEDEF = re.compile(r"\b(?:typedef|vtypedef|viewtypedef)\s+(\w+)[^=\n]*=\s*(?:\[[^\]]*\]\s*)*(@\{[^{}]*\})")
FLAG_ANY = re.compile(r"\b(?:found|ok)\s*=\s*bool\b")
VALUE_OWNER = re.compile(r"(?m)^[ \t]*(?:(fun|fn|fnx|and|implement|implmnt)\b\s*(?:\{[^{}]*\}\s*)*"
                         r"([A-Za-z_][A-Za-z0-9_']*)|macdef\b)")


def _record_shape(record: str) -> frozenset:
    """The field names of a record type or value `@{a = ..., b = ...}`."""
    return frozenset(RECORD_FIELD.findall(record[record.index("{") + 1:record.rindex("}")]))


def _return_type(header: str) -> str | None:
    """The annotated result type of a declaration header: what follows the `:` after its
    parameter list (`(...): T`, `(...):<> T`)."""
    depth = 0
    for k, ch in enumerate(header):
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        elif ch == ":" and depth == 0 and header[:k].rstrip().endswith(")"):
            m = re.match(r":(?:<[^>]*>)?\s*(\S.*)$", header[k:], re.S)
            return m.group(1).strip() if m else None
    return None


def found_record_types(sources: list) -> dict:
    """What the counter knows of found/ok records in src/: `named` maps a record typedef to True
    when its flag is a plain bool (untyped) and False when the flag is indexed (`bool(b)`);
    `shapes` / `indexed_shapes` hold the field-name sets of the plain-bool / indexed record
    types, named or written in place; `results` maps a declared function to its annotated
    result type (for `implement`)."""
    named, shapes, indexed_shapes, results = {}, set(), set(), {}
    for src in sources:
        if not src.path.startswith("src/"):
            continue
        for m in FOUND_TYPEDEF.finditer(src.code):
            if FLAG_ANY.search(m.group(2)):
                named[m.group(1)] = FLAG_FIELD.search(m.group(2)) is not None
        for m in RECORD_TYPE.finditer(src.code):
            if FLAG_FIELD.search(m.group(0)):
                shapes.add(_record_shape(m.group(0)))
            elif FLAG_ANY.search(m.group(0)):
                indexed_shapes.add(_record_shape(m.group(0)))
        for m in DECL.finditer(src.code):
            if m.group(1) in ("fun", "fn", "fnx", "and"):
                end = _header_end(src.code, m.end(), min(len(src.code), m.end() + 2000))
                stop = end if end >= 0 else src.code.find("\n", m.end())
                result = _return_type(src.code[m.end():stop])
                if result:
                    results.setdefault(m.group(2), result)
    return {"named": named, "shapes": shapes, "indexed_shapes": indexed_shapes, "results": results}


def _plain_type(result: str, known: dict) -> bool | None:
    """True: an untyped found/ok record; False: indexed or no found record; None: unknown."""
    if "@{" in result:
        record = RECORD_TYPE.search(result)
        return record is not None and FLAG_FIELD.search(record.group(0)) is not None
    name = re.match(r"[A-Za-z_]\w*", result)
    if name and name.group(0) in known["named"]:
        return known["named"][name.group(0)]
    return None


def _untyped_value(src: Source, at: int, value: str, known: dict) -> bool:
    """A "not found" record value belongs to an untyped record: decided by the result type of
    the declaration that produces it (its own header, or the declared face of an `implement`);
    where that says nothing (a macdef, an unannotated local), by its fields: counted unless
    only an indexed record type has them."""
    owner = None
    for m in VALUE_OWNER.finditer(src.code, 0, at):
        owner = m
    if owner is not None and owner.group(1):
        end = _header_end(src.code, owner.end(), at)
        if end >= 0:
            result = _return_type(src.code[owner.end():end])
            if result is None and owner.group(1) in ("implement", "implmnt"):
                result = known["results"].get(owner.group(2))
            plain = _plain_type(result, known) if result else None
            if plain is not None:
                return plain
    shape = _record_shape(value)
    return shape in known["shapes"] or shape not in known["indexed_shapes"]


def _found_records(src: Source, ctx: dict) -> int:
    """Untyped found/ok record typedefs, and the "not found" values of untyped records: a tuple
    `@(false, 0)`, or a record value whose type has a plain-bool flag. A "not found" record of
    an indexed type (GlyphNodeRef, OtIndexOf, NodeIxRead) is the typed pattern: not counted."""
    fields = sum(len(FLAG_FIELD.findall(m.group(0))) for m in RECORD_TYPEDEF.finditer(src.code))
    known = ctx.get("found_record_types") or found_record_types([src])
    values = sum(1 for m in NOT_FOUND_VALUE.finditer(src.code)
                 if m.group(0).startswith("@(") or _untyped_value(src, m.start(), m.group(0), known))
    return fields + values


# A conversion selects no behaviour: the whole body turns the truth value into one of two empty
# constructors (`if b then On else Off`), and the caller's case+ over that data does the selecting.
CONVERSION_BODY = r"\s*=?\s*if\s+%s\s+then\s+[A-Z]\w*(?:\s*\(\s*\))?\s+else\s+[A-Z]\w*(?:\s*\(\s*\))?\s*\Z"


def _branches_on(name: str, body: str) -> bool:
    q = re.escape(name)
    if re.match(CONVERSION_BODY % q, body):
        return False
    return re.search(r"\bif\s+\(?\s*(?:~\s*|not\s*\(\s*)?" + q + r"\b\s*\)?\s*\)?\s*then\b"
                     r"|\bcase[+-]?\s+" + q + r"\s+of\b", body) is not None


def _flag_params(src: Source, ctx: dict) -> int:
    """Typed in the definition's own header (fun/fn with a body), or typed in a bodiless
    declaration (.sats face, extern fun) whose implement names the parameter untyped."""
    n = 0
    if BOOL_PARAM.search(src.code):
        for _, _, header, body in whole_declarations(src):
            if not body or "bool" not in header:
                continue
            n += sum(1 for p in set(BOOL_PARAM.findall(header)) if _branches_on(p, body))
    return n + _declared_flag_params(src, ctx)


# ATS029, declared half: the .sats face (or an extern fun) carries the parameter types and the
# implement only names the parameters, so the bool positions come from the declaration and the
# branch from the implement's body. Each declared parameter counts once, in the declaring module,
# however many implements branch on it; an implement that types the parameter itself (`ci: bool`)
# is counted by its own header above and not here.
EXTERN_FUN = re.compile(r"(?m)^[ \t]*extern\s+(?:fun|fn|fnx)\b\s*(?:\{[^{}]*\}\s*)*([A-Za-z_][A-Za-z0-9_']*)")
BOOL_ARG = re.compile(r"([a-z_]\w*)\s*:\s*bool\s*$")
ARG_NAME = re.compile(r"([A-Za-z_]\w*)\s*(?::(.*))?$", re.S)


def _split_top(text: str, sep: str) -> list:
    parts, depth, last = [], 0, 0
    for i, ch in enumerate(text):
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        elif ch == sep and depth == 0:
            parts.append(text[last:i])
            last = i + 1
    return parts + [text[last:]]


def _dynamic_args(header: str) -> list | None:
    """The dynamic arguments (after the proofs' `|`) of a header's first parameter group."""
    m = PARAMS.match(header)
    if not m:
        return None
    depth = 1
    for i in range(m.end(), len(header)):
        if header[i] in "([{":
            depth += 1
        elif header[i] in ")]}":
            depth -= 1
            if depth == 0:
                dyn = _split_top(header[m.end():i], "|")[-1]
                return [a.strip() for a in _split_top(dyn, ",")] if dyn.strip() else []
    return None


def _bodiless_declarations(src: Source) -> list:
    """(name, header) of the declarations whose body lives in an implement: every fun of a
    .sats face, and extern fun elsewhere."""
    if src.path.endswith(".sats"):
        return [(name, header) for kind, name, header, _ in declarations(src) if kind in ("fun", "fn", "fnx")]
    code = src.code
    return [(m.group(1), code[m.end():m.end() + 2000]) for m in EXTERN_FUN.finditer(code)]


def implement_branches(sources: list) -> dict:
    """name -> [(path, argument count, positions branched on and not typed bool in the header)]."""
    out: dict = {}
    for src in sources:
        if not src.path.startswith("src/") or src.path.endswith(".sats") or "implement" not in src.code:
            continue
        for kind, name, header, body in whole_declarations(src):
            if kind not in ("implement", "implmnt") or not body:
                continue
            args = _dynamic_args(header)
            if not args:
                continue
            hits = set()
            for i, arg in enumerate(args):
                m = ARG_NAME.match(arg)
                if m and not (m.group(2) is not None and BOOL_ARG.match(arg)) and _branches_on(m.group(1), body):
                    hits.add(i)
            if hits:
                out.setdefault(name, []).append((src.path, len(args), hits))
    return out


def _declared_flag_params(src: Source, ctx: dict) -> int:
    impls = ctx.get("implement_branches") or {}
    if not impls or "bool" not in src.code:
        return 0
    home = src.path.rsplit("/", 1)[0] + "/"
    n = 0
    for name, header in _bodiless_declarations(src):
        if name not in impls or "bool" not in header:
            continue
        args = _dynamic_args(header)
        flags = {i for i, a in enumerate(args or []) if BOOL_ARG.match(a)}
        # The implement lives in the declaring module (M002: the face's own directory or below).
        hit = set()
        for path, arity, positions in impls[name]:
            if path.startswith(home) and arity == len(args or []):
                hit |= positions & flags
        n += len(hit)
    return n


def _fuel_functions(src: Source, ctx: dict) -> int:
    if "fuel" not in src.code:
        return 0
    return sum(1 for kind, _, header, _ in declarations(src)
               if kind not in ("prfun", "prfn") and FUEL.search(header))


def _capacity_branches(src: Source, ctx: dict) -> int:
    n = call_counts(src).get("ATS031", 0)
    if CAPACITY.search(src.code):
        n += sum(len(CAPACITY.findall(m.group(1))) for m in IF_CONDITION.finditer(src.code))
    return n


def _int_kind_uses(src: Source, ctx: dict) -> int:
    pattern = ctx.get("int_kinds")
    if pattern is None or src.path == INT_KINDS:
        return 0
    return len(pattern.findall(src.code))


def _ignored_signals(src: Source, ctx: dict) -> int:
    return _justified(src, DISCARD, "(*") + len(ABORT_CALL.findall(src.code)) + len(error_to_constant(src))


# ATS038: a function declared without an effect annotation. ATS2 checks every declared effect
# set (a :<> body that logs, allocates or calls an unannotated function is a type error), so the
# annotation is a proof of purity; a declaration without one has every effect. Counted: fun / fn /
# fnx / and declarations with a parameter list (column 0 or local, extern fun included, .sats
# faces and C bindings too) whose result annotation `(...):` is not followed by `<` (or that has
# no result annotation). Not counted: implement (it takes the effects of its declaration), proof
# functions (prfun / prfn are total and pure by kind), lambdas.
EFFECT_DECL = re.compile(r"(?m)^[ \t]*(?:extern[ \t]+)?(?:fun|fn|fnx|and)\b\s*(?:\{[^{}]*\}\s*)*"
                         r"[A-Za-z_][A-Za-z0-9_']*")
EFFECT_STOP = re.compile(r"(?m)^[ \t]*(?:extern[ \t]+)?(?:fun|fn|fnx|and|implement|implmnt|prfun|prfn|val|var"
                         r"|typedef|vtypedef|datatype|datavtype|dataprop|dataview|staload|#include|#define"
                         r"|macdef|local|in|end|absvtype|abstype|stadef|overload|symintr)\b")


def effect_annotated(code: str, start: int) -> bool:
    """The header from start (just after a declaration's name) carries `:<...>` after its last
    parameter list: the first depth-0 `:` that follows a `)`, before the body's `=` or the next
    declaration."""
    eol = code.find("\n", start)
    stop = EFFECT_STOP.search(code, eol + 1) if eol >= 0 else None
    end = stop.start() if stop else len(code)
    depth = 0
    for k in range(start, end):
        ch = code[k]
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        elif depth == 0 and ch == "=" and code[k - 1] not in "<>=!:-" and code[k + 1:k + 2] not in ("<", ">", "="):
            return False
        elif depth == 0 and ch == ":" and code[start:k].rstrip().endswith(")"):
            return code[k + 1:].lstrip(" \t").startswith("<")
    return False


def _unannotated_effects(src: Source, ctx: dict) -> int:
    code = src.code
    return sum(1 for m in EFFECT_DECL.finditer(code)
               if PARAMS.match(code, m.end()) and not effect_annotated(code, m.end()))


# ATS039: an int whose value no type states. Counted in declared types only: the header of a fun /
# fn / fnx / and declaration (parameters and result, extern fun and .sats faces included) and the
# body of a typedef / vtypedef / datatype / datavtype (fields, constructor arguments, type
# arguments such as arrayptr(int, n)). Plain `int` and `I32` count alike: I32 states only what
# every int is, so renaming one to the other proves nothing. Not counted: an indexed int
# (int(n), int n), a range type ([v:int | ...] int(v)), static quantifiers and index sorts,
# proof declarations, implement headers (their declaration is counted), local annotations, and C
# bindings (= "mac#..."): what C hands over is an int, and the ATS function over it parses it. Nor a
# declaration whose own quantifier no value satisfies ({z:int | z < 0; z > 0}): no call of it type-checks, it
# is there to refuse the plain int (foundation/arith.sats, arith_unproven_*).
UNCALLABLE = re.compile(r"\{\s*(\w+)\s*:\s*int\s*\|\s*\1\s*<\s*0\s*;\s*\1\s*>\s*0\s*\}")
PLAIN_INT = re.compile(r"\b(?:int\b(?![ \t]*\(|[ \t]+[a-z])|I32\b)")
INT_DECL = re.compile(r"(?m)^[ \t]*(?:extern[ \t]+)?(?:(fun|fn|fnx|and)\b\s*(?:<[^<>]*>|\{[^{}]*\}|\s)*[A-Za-z_][A-Za-z0-9_']*"
                      r"|(typedef|vtypedef|viewtypedef|datatype|datavtype|dataviewtype)\b\s*[A-Za-z_][A-Za-z0-9_']*)")
INDEX_SORTS = re.compile(r"\s*\([^()]*\)")
STATIC_GROUP = re.compile(r"\{\s*[A-Za-z_][\w']*\s*(?:,\s*[A-Za-z_][\w']*\s*)*:(?!=)[^{}]*\}"
                          r"|\[\s*[A-Za-z_][\w']*\s*(?:,\s*[A-Za-z_][\w']*\s*)*:[^\[\]]*\]")


def plain_int_sites(src: Source) -> list:
    """Offsets of the plain ints of every declared type of src."""
    code = src.code
    out = []
    for m in INT_DECL.finditer(code):
        start = m.end()
        stop = EFFECT_STOP.search(code, code.find("\n", start) if "\n" in code[start:] else len(code))
        end = stop.start() if stop else len(code)
        if m.group(1):
            head = PARAMS.match(code, start)
            if not head or UNCALLABLE.search(code, m.start(), head.end()):
                continue
            close = _header_end(code, start, end)
            if close >= 0:
                if code[close + 1:].lstrip().startswith('"'):
                    continue
                end = close
        else:
            sorts = INDEX_SORTS.match(code, start)
            start = sorts.end() if sorts else start
        text = STATIC_GROUP.sub(lambda g: _blank(g.group()), code[start:end])
        out += [start + k.start() for k in PLAIN_INT.finditer(text)]
    return sorted(set(out))


def _plain_int_decls(src: Source, ctx: dict) -> int:
    return len(plain_int_sites(src))


def dir_context(files: dict, sources: list) -> dict:
    """Per-check facts the counters share: the plain-int kind names of int_kinds.sats and the
    implements' branches on their parameters (ATS029, declared half)."""
    names = INT_KIND.findall(lex(INT_KINDS, files[INT_KINDS]).code) if INT_KINDS in files else []
    return {"int_kinds": re.compile(r"\b(?:" + "|".join(map(re.escape, names)) + r")\b") if names else None,
            "implement_branches": implement_branches(sources),
            "found_record_types": found_record_types(sources)}


DIR_RATCHETS = [
    DirRatchet("ATS024", "pure_effect_calls", _calls("ATS024"), _pure),
    DirRatchet("ATS025", "airlock_int_calls", _calls("ATS025"), _not_airlock),
    DirRatchet("ATS026", "checked_narrowing", _calls("ATS026"), _not_airlock),
    DirRatchet("ATS027", "untyped_local_sentinels", _untyped_local_sentinels),
    DirRatchet("ATS028", "found_records", _found_records),
    DirRatchet("ATS029", "flag_params", _flag_params),
    DirRatchet("ATS030", "fuel_functions", _fuel_functions),
    DirRatchet("ATS031", "capacity_branches", _capacity_branches),
    DirRatchet("ATS032", "plain_arith_calls", _calls("ATS032")),
    DirRatchet("ATS033", "int_kind_uses", _int_kind_uses),
    DirRatchet("ATS034", "range_copies", _calls("ATS034")),
    DirRatchet("ATS036", "ignored_signals", _ignored_signals, _not_airlock),
    DirRatchet("ATS038", "unannotated_effects", _unannotated_effects, _pure),
    DirRatchet("ATS039", "plain_int_decls", _plain_int_decls, _not_airlock),
]


# Stop at 0: a row that reached 0 leaves its table, and from then on the module (file) may not
# bring the pattern back: a count above the missing row fails, and ATS035 refuses a row that HEAD
# does not hold (even when the rule's code changes, see refreeze_refusal). A row kept at 0 would
# be a row a re-freeze could raise again, so it is refused here: delete it.
def zero_rows(cfg: Config) -> list:
    """(table, rule, key) of every ratchet row of ats_purity.toml that holds 0."""
    tables = [(t, rule, cfg.ratchets[key]) for key, (t, rule) in RATCHETS.items()]
    tables += [("dynamic_buf_offsets", "ATS015", cfg.dynamic_offsets),
               ("runtime_index_checks", "ATS016", cfg.runtime_checks)]
    tables += [(r.table, r.rule, cfg.dir_ratchets.get(r.table, {})) for r in DIR_RATCHETS]
    return [(t, rule, key) for t, rule, rows in tables for key, n in sorted(rows.items()) if n == 0]


def rule_zero_rows(cfg: Config, report: Report) -> None:
    for table, rule, key in zero_rows(cfg):
        report.add_at(str(CONFIG.relative_to(ROOT)), 1, rule,
                      f"[{table}] \"{key}\" = 0: a row that reached 0 is deleted (stop at 0: the pattern may "
                      f"not come back there)")


def rule_dir_ratchets(sources: list, cfg: Config, report: Report, files: dict) -> None:
    full_tree = "src/main.dats" in files
    ctx = dir_context(files, sources)
    for r in DIR_RATCHETS:
        counts: dict = {}
        seen = set()
        for src in sources:
            if not src.path.startswith("src/") or (r.applies and not r.applies(src.path)):
                continue
            mod = modules.module_of(src.path)
            seen.add(mod)
            n = r.count(src, ctx)
            if n:
                counts[mod] = counts.get(mod, 0) + n
        COUNTS[r.table] = counts
        frozen = cfg.dir_ratchets.get(r.table, {})
        for mod in sorted(set(counts) | set(frozen)):
            n, limit = counts.get(mod, 0), frozen.get(mod, 0)
            if n > limit:
                report.add_at(mod, 1, r.rule, f"{n} > frozen {limit} in module {mod} ({RULES[r.rule]})")
            elif n < limit and (mod in seen or full_tree):
                report.add_at(mod, 1, r.rule, f"{n} < frozen {limit} in module {mod}: {'delete' if n == 0 else 'lower'} "
                                              f"[{r.table}] \"{mod}\" in tools/lint/ats_purity.toml")


# ATS023 -------------------------------------------------------------------
# The Ingress capability (src/ingress/ingress.sats) is the only door to outside input;
# the process opens it exactly once, where the program starts. Tests are harnesses and may open their own.

INGRESS_OPEN = re.compile(r"(?<!fun )(?<!implement )\bingress_open\s*\(")
# A worker thread opens its own capability once, at its entry (the worker context).
INGRESS_WORKER_OPEN = re.compile(r"(?<!fun )(?<!implement )\bingress_worker_open\s*\(")
WORKER_ENTRY = "src/ui_workspace/workers/worker_context.dats"


def rule_ingress_open(sources: list, report: Report) -> None:
    sites = [(src, m.start()) for src in sources if src.path.startswith("src/")
             for m in INGRESS_OPEN.finditer(src.code)]
    for src, offset in sites:
        if src.path != "src/program.dats":
            report.add(src, offset, "ATS023", "ingress_open outside src/program.dats: receive the capability from the shell")
    in_main = [x for x in sites if x[0].path == "src/program.dats"]
    if len(in_main) > 1:
        for src, offset in in_main[1:]:
            report.add(src, offset, "ATS023", "ingress_open more than once in src/program.dats")
    if not in_main and any(s.path == "src/program.dats" for s in sources):
        report.add_at("src/program.dats", 1, "ATS023", "src/program.dats never opens the Ingress capability")
    workers = [(src, m.start()) for src in sources if src.path.startswith("src/")
               for m in INGRESS_WORKER_OPEN.finditer(src.code)]
    for src, offset in workers:
        if src.path != WORKER_ENTRY:
            report.add(src, offset, "ATS023", f"ingress_worker_open outside {WORKER_ENTRY}: a worker job answers under its thread's capability")
    in_entry = [x for x in workers if x[0].path == WORKER_ENTRY]
    for src, offset in in_entry[1:]:
        report.add(src, offset, "ATS023", "ingress_worker_open more than once in the worker thread entry")


# ATS011 -------------------------------------------------------------------

C_LOOP = re.compile(r"\b(for|while|goto|do)\b")


def strip_c(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", lambda m: _blank(m.group(0)), text, flags=re.S)
    text = re.sub(r"//[^\n]*", "", text)
    return re.sub(r'"(?:\\.|[^"\\\n])*"', '""', text)


def rule_c_sources(files: dict, cfg: Config, report: Report) -> None:
    for path, text in files.items():
        if not path.endswith(C_SUFFIXES) or path.startswith("vendor/"):
            continue
        if not cfg.matches(path, cfg.c_files):
            report.add_at(path, 1, "ATS011", "C source not in the boundary/legacy list")
            continue
        loops = len(C_LOOP.findall(strip_c(text)))
        budget = cfg.legacy_c_loops.get(path)
        if cfg.matches(path, cfg.c_loop_free) and loops:
            report.add_at(path, 1, "ATS011", f"{loops} loop keyword(s) in a loop-free boundary file")
        elif budget is not None and loops > budget:
            report.add_at(path, 1, "ATS011", f"legacy C grew: {loops} loops > frozen {budget}")
        elif budget is None and loops and not cfg.matches(path, cfg.c_loop_free):
            report.add_at(path, 1, "ATS011", f"{loops} loop keyword(s): C must stay loop-free")


# ATS035 -------------------------------------------------------------------
# The exception lists and frozen counts only shrink. In --staged mode the index copy of
# every gate table is compared with HEAD: a new entry, a new list element, a larger number or
# a changed value is growth. Free-text fields (reason, bound) may be reworded.
#
# Bootstrap: a ratchet table that HEAD does not know yet is growth too, except when all of
# these hold, which is exactly "a new rule arrives with its first freeze":
#   1. the table name is registered by a rule of the gate (new_table_counts below knows it),
#   2. neither HEAD's toml nor HEAD's copy of the rule's tool mentions the name (the rule
#      code arrives in this very commit) while the staged tool does,
#   3. the table equals the real count of the staged tree, entry by entry (zero rows left
#      out): a larger number, an extra row or a missing row is refused.
# So a table can be born only at the real count and from then on only shrinks.
#
# Move: the lists of C files and bindings follow a file that is split or renamed (move_refusal).
# Backend: a backend directory that has no C boundary yet gets one (backend_refusal).

# c_arith.toml is C-ARITH's table (tools/lint/c_arith.py counts generated C, so its real
# count needs a build; it was born with its rule and from then on only shrinks here).
GATE_TABLES = ("tools/lint/ats_purity.toml", "tools/lint/ingress.toml", "tools/lint/c_arith.toml")
# The honest boundary (tools/lint/tcb.toml): every assumption the proofs rest on, by name. Frozen
# at the close of the pure-core plan (A9): an assumption may leave the list or be reworded (its
# what / where / checked_by), but no new name enters it; a renamed entry is a new name.
TCB = "tools/lint/tcb.toml"
FREE_TEXT = {"reason", "bound"}


def table_growth(head, new, where: str) -> list:
    """Every place where new is wider than head (empty: new only shrinks or rewords)."""
    if isinstance(head, dict) and isinstance(new, dict):
        out = []
        for k, v in new.items():
            if k in FREE_TEXT:
                continue
            if k not in head:
                out.append(f"{where}{k}: new entry")
            else:
                out += table_growth(head[k], v, f"{where}{k}.")
        return out
    if isinstance(head, list) and isinstance(new, list):
        if any(isinstance(x, dict) for x in new):
            olds = [h for h in head if isinstance(h, dict)]
            return [f"{where.rstrip('.')}[{i}]: new entry "
                    f"{ {k: v for k, v in e.items() if k not in FREE_TEXT} if isinstance(e, dict) else e}"
                    for i, e in enumerate(new)
                    if not any(not table_growth(h, e, "") for h in olds)]
        return [f"{where.rstrip('.')}: new element {x!r}" for x in new if x not in head]
    if (isinstance(head, int) and isinstance(new, int)
            and not isinstance(head, bool) and not isinstance(new, bool)):
        return [f"{where.rstrip('.')}: {head} -> {new}"] if new > head else []
    return [] if head == new else [f"{where.rstrip('.')}: {head!r} -> {new!r}"]


def git_show(spec: str) -> str | None:
    proc = subprocess.run(["git", "show", spec], cwd=ROOT, capture_output=True)
    return proc.stdout.decode(errors="replace") if proc.returncode == 0 else None


def new_table_counts(table: str) -> tuple | None:
    """(owning tool, {key: real count} of the staged tree) for a registered ratchet table."""
    for key, (name, _) in RATCHETS.items():
        if name == table:
            return "tools/lint/ats_purity.py", {p: n for p, n in COUNTS.get(key, {}).items() if n}
    for r in DIR_RATCHETS:
        if r.table == table:
            return "tools/lint/ats_purity.py", {m: n for m, n in COUNTS.get(r.table, {}).items() if n}
    if table == "effect_face_importers":   # M007 of ats_modules, in tools/lint/ingress.toml
        counts = modules.effect_face_counts(modules.index_tree(str(ROOT)))
        return "tools/lint/ats_modules.py", {m: n for m, n in counts.items() if n}
    if table == "shell_face_importers":    # M008 of ats_modules, in tools/lint/ingress.toml
        return "tools/lint/ats_modules.py", modules.shell_face_importers(modules.index_tree(str(ROOT)))
    return None


def tcb_names(text: str) -> list:
    return [e.get("name") for e in tomllib.loads(text).get("assumption", [])]


def rule_tcb_frozen(report: Report) -> None:
    head_text, new_text = git_show(f"HEAD:{TCB}"), git_show(f":{TCB}")
    if head_text is None or new_text is None:
        return
    try:
        head, new = tcb_names(head_text), tcb_names(new_text)
    except tomllib.TOMLDecodeError as e:
        report.add_at(TCB, 1, "ATS035", f"staged list does not parse: {e}")
        return
    for name in new:
        if name not in head:
            report.add_at(TCB, 1, "ATS035", f"new assumption {name!r}: the trusted base is frozen (only removals "
                                            f"and rewording)")
    for name in sorted({n for n in new if new.count(n) > 1}):
        report.add_at(TCB, 1, "ATS035", f"assumption {name!r} listed twice")


def rule_table_growth(report: Report) -> None:
    rule_tcb_frozen(report)
    for path in GATE_TABLES:
        head_text, new_text = git_show(f"HEAD:{path}"), git_show(f":{path}")
        if head_text is None or new_text is None:
            continue
        try:
            head, new = tomllib.loads(head_text), tomllib.loads(new_text)
        except tomllib.TOMLDecodeError as e:
            report.add_at(path, 1, "ATS035", f"staged table does not parse: {e}")
            continue
        for table, value in new.items():
            if table in head:
                grown = table_growth(head[table], value, f"[{table}] ")
                refusal = refreeze_refusal(path, table, value, head[table]) if grown else None
                if refusal and path == str(CONFIG.relative_to(ROOT)) and table in MOVE_TABLES:
                    refusal = move_refusal(table, head, new)
                    if refusal and table == "boundary":
                        refusal = backend_refusal(head[table], value, refusal)
                if grown and refusal is None:
                    continue
                for g in grown:
                    report.add_at(path, 1, "ATS035", f"{g}: exception/ratchet tables only shrink")
                if refusal:
                    report.add_at(path, 1, "ATS035", f"[{table}] refused: {refusal}")
                continue
            reason = bootstrap_refusal(path, table, value, head_text)
            if reason:
                report.add_at(path, 1, "ATS035", f"[{table}] new table: {reason}")


# Re-freeze: when the counting code of a rule changes, its existing table may move to the new
# real count, upward too. Accepted only when all of these hold, which is exactly "the rule now
# counts what it already should have, over the very tree HEAD froze":
#   1. the table is a ratchet table of this tool (ATS017-ATS022, ATS024-ATS036; never an
#      exception list, never ingress.toml or c_arith.toml),
#   2. the staged tools/lint/ats_purity.py differs from HEAD's (the rule code changes here),
#   3. no staged ATS source differs from HEAD (.sats/.dats/.hats), so no new code can ride
#      in on the higher number: every extra count is an old site the new rule now sees,
#   4. the staged table equals the real count of the staged tree, row for row.
# With 3 and 4 a table whose counter did not change cannot move (its real count is HEAD's
# table), so the door opens only for the table the changed rule owns, and only to its count.
#   5. every row it raises is a row HEAD holds above 0 (stop at 0: a module that left the table
#      never comes back, not even with a rule change).
def refreeze_refusal(path: str, table: str, value, head_value=None) -> str | None:
    if path != str(CONFIG.relative_to(ROOT)):
        return "only the ratchet tables of tools/lint/ats_purity.toml are re-frozen with their rule"
    known = new_table_counts(table)
    if known is None or known[0] != "tools/lint/ats_purity.py":
        return "not a ratchet table of tools/lint/ats_purity.py (exception lists do not grow)"
    locked = sorted(k for k, n in value.items() if n and not (head_value or {}).get(k)) \
        if isinstance(value, dict) else []
    if locked:
        return (f"{', '.join(locked[:3])}{' ...' if len(locked) > 3 else ''} at 0 in HEAD: a row that reached 0 "
                f"is locked (stop at 0)")
    tool, real = known
    if git_show(f"HEAD:{tool}") == git_show(f":{tool}"):
        return f"{tool} is unchanged: a table grows only in the commit that changes its rule"
    changed = staged_ats_changes()
    if changed:
        return (f"the commit also changes ATS source ({', '.join(changed[:3])}"
                f"{' ...' if len(changed) > 3 else ''}): re-freeze in a commit of its own")
    if value != real:
        return f"must equal the real staged count; print it with --freeze {table}"
    return None


# A moved C boundary: a file of these lists that is split or renamed takes its row along. The new
# names are accepted when the only growth is names, a listed file left the tree in this commit, every
# new name is a file HEAD does not have, and the boundary as a whole did not grow: neither its lines
# of C, nor its loops, nor the names bound to C.
MOVE_TABLES = ("boundary", "c_sources", "legacy_c_loops")
C_COMMENT = re.compile(r"/\*.*?\*/", re.S)
# Lines that only hold a C file together: includes, conditions and an include guard's empty define.
C_FRAME = re.compile(r"\s*#\s*(?:include|if|ifdef|ifndef|else|elif|endif|undef|error|define\s+\w+\s*$)")
C_BINDING = re.compile(r'"(?:mac|ext)#|\$extval\s*\(')


def c_boundary_size(toml: dict, show) -> dict:
    """What the listed files hold (show: path -> text)."""
    def texts(table):
        return [show(f) or "" for f in toml[table]["files"] if "*" not in f]
    lines = [line for text in texts("c_sources") for line in C_COMMENT.sub(" ", text).split("\n")]
    return {"lines of C": sum(1 for line in lines if line.split("//")[0].strip() and not C_FRAME.match(line)),
            "C loops": sum(toml["legacy_c_loops"].values()),
            "names bound to C": sum(len(C_BINDING.findall(text)) for text in texts("boundary"))}


def move_refusal(table: str, head: dict, new: dict) -> str | None:
    """Why the growth of a table is not a move of listed files (None: it is one)."""
    old, now = ({"files": t[table]} if table == "legacy_c_loops" else t[table] for t in (head, new))
    names, gone = [], []
    for key, rows in now.items():
        before = old.get(key)
        if before is None:
            return f"{key} is a new list: a move only renames rows"
        if isinstance(rows, dict) and table_growth(before, {f: n for f, n in rows.items() if f in before}, ""):
            return "a frozen row grows: a move only renames rows"
        names += [f for f in rows if f not in before]
        gone += [f for f in before if f not in rows]
    if not any(git_show(f":{f}") is None for f in gone):
        return "no listed file left the tree in this commit, so nothing moved (exception lists do not grow)"
    for name in names:
        if git_show(f"HEAD:{name}") is not None or git_show(f":{name}") is None:
            return f"{name} is not a new file of this commit"
    sizes = [c_boundary_size(toml, lambda f, tree=tree: git_show(f"{tree}:{f}")) for toml, tree in ((head, "HEAD"), (new, ""))]
    grown = [f"{what} {n} -> {sizes[1][what]}" for what, n in sizes[0].items() if sizes[1][what] > n]
    return f"the C boundary grew ({', '.join(grown)}): a move takes nothing new along" if grown else None


# A new backend (the user's approval of 2026-12-24): the directory of one speaks to a library or a system
# nothing spoke to before, so its first files of the C boundary are new rows. They are accepted, all in one
# commit, when each
#   1. is a new .sats in a backend directory (ats_modules.BACKENDS) no listed file of HEAD lies in,
#   2. holds no C: its C blocks only include headers, and what it takes from C are functions, the values of
#      single names and types,
#   3. binds only functions tools/lint/os_calls.toml has a row for that this directory may use.
# One thing goes the other way (the user's approval of 2026-12-31): Java finds a function of a library by its name, so
# the window of Android names those it has for Java, which are written in ATS.
JAVA_HOME = "src/win_android/"
JAVA_ENTRY = re.compile(r"ext#Java_org_anthracite_Native_[a-z]+")
C_INCLUDE = re.compile(r'\s*(?:#\s*include\s+(?:<[^<>"]+>|"[^<>"]+")\s*)?')
C_VALUE = re.compile(r"\$ext(val|ype|ype_struct|kind)\b")


def backend_refusal(head: dict, new: dict, not_moved: str) -> str | None:
    """Why the new rows of [boundary] are not the first ones of a backend (None: they are)."""
    if table_growth({k: v for k, v in head.items() if k != "files"}, {k: v for k, v in new.items() if k != "files"}, ""):
        return "only the list of files takes the rows of a new backend"
    names = [f for f in new["files"] if f not in head["files"]]
    homes = {name: modules.backend_of(name) for name in names}
    if not any(homes.values()):
        return not_moved
    calls = tomllib.loads(git_show(":tools/lint/os_calls.toml") or "")
    for name in names:
        home, text = homes[name], git_show(f":{name}")
        if home is None or not name.endswith(".sats"):
            return f"{name} is no .sats of a backend directory (tools/lint/ats_modules.py BACKENDS)"
        if text is None or git_show(f"HEAD:{name}") is not None:
            return f"{name} is not a new file of this commit"
        old = next((f for f in head["files"] if f.startswith(home + "/")), None)
        if old:
            return f"{home} has its C boundary already ({old}): what it binds more goes there"
        fault = declarations_fault(lex(name, text), calls)
        if fault:
            return f"{name}: {fault}"
    return None


def declarations_fault(src: Source, calls: dict) -> str | None:
    """What in the file is more than declarations of functions the table knows."""
    for start, end in src.c_blocks:
        body = re.sub(r"^%\{[#^$]?|%\}$", "", src.raw[start:end])
        for line in C_COMMENT.sub(" ", body).split("\n"):
            if not C_INCLUDE.fullmatch(line):
                return f"C in a file of declarations: {line.strip()[:60]}"
    for m in C_VALUE.finditer(src.code):
        text = next((t for offset, t in src.strings if offset > m.start()), "")
        if m.group(1) == "val" and not re.fullmatch(r"\w+", text):
            return f"$extval of an expression: {text[:60]}"
        if m.group(1) != "val" and re.search(r"[()]", text):
            return f"$ext{m.group(1)} of more than a type: {text[:60]}"
    for offset, text in src.strings:
        if not re.match(r"(?:mac|ext|sta)#", text):
            continue
        if src.path.startswith(JAVA_HOME) and JAVA_ENTRY.fullmatch(text):
            continue
        bound = BINDING.match(text)
        if not bound or bound.group(1) != "mac":
            return f"{text}: only a function of C is bound here (mac#name)"
        called = bound.group(2) or _bound_name(src, offset)
        kind, row = os_calls.row_of(called, calls)
        if kind in (None, "toolchain"):
            return f"{called} has no row in tools/lint/os_calls.toml"
        if kind in ("system", "library") and not os_calls.allowed(src.path, row["where"]):
            return f"{called} belongs to {', '.join(row['where'])} (tools/lint/os_calls.toml)"
    return None


def staged_ats_changes() -> list:
    proc = subprocess.run(["git", "diff", "--cached", "--name-only", "HEAD", "--"]
                          + [f"*{s}" for s in ATS_SUFFIXES], cwd=ROOT, capture_output=True, text=True)
    if proc.returncode != 0:
        return ["(git diff failed)"]
    return proc.stdout.split()


def bootstrap_refusal(path: str, table: str, value, head_toml: str) -> str | None:
    known = new_table_counts(table)
    if known is None:
        return "not a ratchet table of any gate rule (exception lists do not grow)"
    tool, real = known
    pattern = re.compile(r"\b" + re.escape(table) + r"\b")
    if pattern.search(head_toml) or pattern.search(git_show(f"HEAD:{tool}") or ""):
        return f"HEAD already knows {table}: only a rule arriving in this commit may freeze a new table"
    if not pattern.search(git_show(f":{tool}") or ""):
        return f"the staged {tool} does not define {table}: the rule code must come in the same commit"
    if value != real:
        extra = {k: v for k, v in value.items() if real.get(k) != v} if isinstance(value, dict) else value
        missing = {k: v for k, v in real.items() if k not in value} if isinstance(value, dict) else {}
        return (f"must equal the real staged count (differs at {extra or ''}"
                f"{' missing ' + str(missing) if missing else ''}); print it with --freeze {table}")
    return None


# --list-narrowing ---------------------------------------------------------
# The implicit invariant of proven arithmetic: every dynamic int value lies in I32_MIN..I32_MAX
# (tools/lint/tcb.toml, c_int_is_32_bits; the sign cases of ADD_FITS / SUB_FITS and the range of
# llint_of_any_int rest on it). A C int cannot hold anything else, but a value converted into an
# int from a wider or unsigned type (size_t, uint, long, long long, double, a C expression) is cut
# to 32 bits by that conversion, silently: each such place is where the value must already be
# known to fit. Listed, not counted: ATS conversion calls in src/, and C casts to int in the C
# sources of src/ (int_of_llint is the proven narrowing and is listed apart).
NARROWING_ATS = {
    "size_t->int": r"g[01]uint2int_size_int|sz2i|size2int",
    "uint->int": r"g[01]uint2int_uint_int|u2i",
    "lint/llint->int": r"g[01]int2int_(?:lint|llint|ssize|intptr)_int|airlock_i32",
    "double->int": r"g[01]float2int_\w+|n_d2i",
    "llint->int (proven)": r"int_of_llint",
}
NARROWING_CALL = re.compile(r"\b(?<!fun )(?<!fn )(?<!implement )(?<!macdef )(?:"
                            + "|".join(f"(?P<k{i}>{n})" for i, n in enumerate(NARROWING_ATS.values()))
                            + r")\s*\(")
NARROWING_C = re.compile(r"\(\s*(?:int|atstype_int|int32_t|atstype_int32)\s*\)\s*[\w(]")


def narrowing_sites(files: dict) -> list:
    """(path, line, kind, line text) of every conversion into int in src/."""
    kinds = list(NARROWING_ATS)
    out = []
    for path, text in sorted(files.items()):
        if not path.startswith("src/"):
            continue
        if path.endswith(ATS_SUFFIXES):
            src = lex(path, text)
            for m in NARROWING_CALL.finditer(src.code):
                line, _ = src.position(m.start())
                kind = kinds[int(m.lastgroup[1:])]
                out.append((path, line, kind, text.split("\n")[line - 1].strip()))
        elif path.endswith(C_SUFFIXES):
            code = strip_c(text)
            for m in NARROWING_C.finditer(code):
                line = code.count("\n", 0, m.start()) + 1
                here = text.split("\n")[line - 1].strip()
                if "_Static_assert" not in here:
                    out.append((path, line, "C cast to int", here))
    return out


def print_narrowing(files: dict) -> int:
    sites = narrowing_sites(files)
    for path, line, kind, text in sites:
        print(f"{path}:{line} [{kind}] {text}")
    counts: dict = {}
    for _, _, kind, _ in sites:
        counts[kind] = counts.get(kind, 0) + 1
    detail = " ".join(f"{k.replace(' ', '_')}={n}" for k, n in sorted(counts.items()))
    print(f"event=int_narrowing sites={len(sites)} {detail}", file=sys.stderr)
    return 0


# --------------------------------------------------------------------------
# Driver
# --------------------------------------------------------------------------

def git(*args: str) -> bytes:
    return subprocess.check_output(["git", *args], cwd=ROOT)


def read_tree(staged: bool) -> dict:
    paths = [p for p in git("ls-files", "-z").decode().split("\0")
             if p.endswith(ATS_SUFFIXES + C_SUFFIXES)]
    files = {}
    if not staged:
        for p in paths:
            f = ROOT / p
            if f.exists():
                files[p] = f.read_text(errors="replace")
        return files
    entries = git("ls-files", "-s", "-z").decode().split("\0")
    blobs = {}
    for e in entries:
        if not e:
            continue
        meta, path = e.split("\t", 1)
        if path.endswith(ATS_SUFFIXES + C_SUFFIXES):
            blobs[path] = meta.split()[1]
    proc = subprocess.run(["git", "cat-file", "--batch"], cwd=ROOT, check=True,
                          input="".join(f"{s}\n" for s in blobs.values()).encode(),
                          capture_output=True)
    data, pos = proc.stdout, 0
    for path, sha in blobs.items():
        nl = data.index(b"\n", pos)
        size = int(data[pos:nl].split()[2])
        files[path] = data[nl + 1:nl + 1 + size].decode(errors="replace")
        pos = nl + 1 + size + 1
    return files


def check(files: dict, cfg: Config, enabled: set) -> list[Violation]:
    report = Report(enabled)
    sources = [lex(p, t) for p, t in sorted(files.items()) if p.endswith(ATS_SUFFIXES)]
    proof_impls = {m.group(1) for s in sources
                   for m in re.finditer(r"\bprimplm?n?t?(?:ement)?\s+(?:\{[^}]*\}\s*)*(\w+)", s.code)}
    ats_impls = {m.group(1) for s in sources
                 for m in re.finditer(r"\bimplement\s+(?:\{[^}]*\}\s*)*(\w+)", s.code)}
    metric_names = collect_metrics(sources)
    assumes: dict = {}
    for src in sources:
        rule_unsafe(src, cfg, report)
        rule_axioms(src, cfg, report, proof_impls)
        rule_assume(src, cfg, report, assumes)
        rule_static_lift(src, cfg, report)
        rule_exhaustive(src, cfg, report)
        rule_wildcards(src, cfg, report)
        rule_inline_c(src, cfg, report)
        rule_bindings(src, cfg, report, ats_impls)
        rule_escapes(src, cfg, report)
        rule_metrics(src, cfg, report, metric_names)
        rule_payload_datatypes(src, cfg, report)
        rule_raw_memory(src, cfg, report)
        rule_prelude_arrays(src, cfg, report)
        rule_dynamic_offsets(src, cfg, report)
        rule_runtime_checks(src, cfg, report)
        rule_ratchets(src, cfg, report)
    for name, places in assumes.items():
        for path, _ in places[1:]:
            report.add_at(path, 1, "ATS003", f"assume {name} appears {len(places)} times")
    for name in cfg.assume:
        if name not in assumes:
            report.add_at(cfg.assume[name], 1, "ATS003", f"approved owner {name} has no assume")
    rule_ingress_open(sources, report)
    rule_dir_ratchets(sources, cfg, report, files)
    rule_zero_rows(cfg, report)
    rule_c_sources(files, cfg, report)
    return sorted(set(report.items), key=lambda v: (v.path, v.line, v.col, v.rule))


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--all", action="store_true", help="check the working tree (default)")
    mode.add_argument("--staged", action="store_true", help="check the index snapshot")
    ap.add_argument("--rule", action="append", choices=sorted(RULES), help="only these rules")
    ap.add_argument("--list-rules", action="store_true")
    ap.add_argument("--summary", action="store_true", help="print counts per rule")
    ap.add_argument("--list-non-tail", action="store_true",
                    help="print every non-tail recursive function (path, name, calls)")
    ap.add_argument("--list-narrowing", action="store_true",
                    help="print every conversion into int in src/ (the int32 range invariant; a report)")
    ap.add_argument("--list-plain-int", metavar="PATH",
                    help="print every plain int of the declared types under PATH (path:line, ATS039; a report)")
    ap.add_argument("--freeze-offsets", action="store_true",
                    help="print the [dynamic_buf_offsets] table for the current tree")
    ap.add_argument("--freeze-checks", action="store_true",
                    help="print the [runtime_index_checks] table for the current tree")
    ap.add_argument("--freeze", choices=sorted(RATCHETS) + sorted(r.table for r in DIR_RATCHETS),
                    help="print the toml table of one per-file (ATS017-ATS022) or per-module ratchet")
    args = ap.parse_args(argv)
    if args.list_rules:
        for rule, text in RULES.items():
            print(f"{rule}  {text}")
        return 0
    if args.list_narrowing:
        return print_narrowing(read_tree(False))
    if args.list_plain_int is not None:
        for path, raw in sorted(read_tree(False).items()):
            if path.startswith(args.list_plain_int) and path.endswith(ATS_SUFFIXES):
                src = lex(path, raw)
                for at in plain_int_sites(src):
                    line, _ = src.position(at)
                    print(f"{path}:{line}: {raw.splitlines()[line - 1].strip()}")
        return 0
    # --staged judges the index with the index copy of the tables (an unstaged edit of the
    # toml must not loosen the commit it is not part of).
    staged_cfg = git_show(f":{CONFIG.relative_to(ROOT)}") if args.staged else None
    cfg = Config.loads(staged_cfg) if staged_cfg is not None else Config.load(CONFIG)
    enabled = set(args.rule or RULES)
    found = check(read_tree(args.staged), cfg, enabled)
    if args.staged and "ATS035" in enabled:
        report = Report({"ATS035"})
        rule_table_growth(report)
        found += report.items
    if args.freeze_offsets:
        for path, n in sorted(COUNTS.get("dynamic_offsets", {}).items()):
            if n:
                print(f'"{path}" = {n}')
        return 0
    if args.freeze_checks:
        for path, n in sorted(COUNTS.get("runtime_checks", {}).items()):
            if n:
                print(f'"{path}" = {n}')
        return 0
    if args.freeze:
        print(f"[{RATCHETS[args.freeze][0] if args.freeze in RATCHETS else args.freeze}]")
        for path, n in sorted(COUNTS.get(args.freeze, {}).items()):
            if n:
                print(f'"{path}" = {n}')
        return 0
    if args.list_non_tail:
        for path, name, n in sorted(COUNTS.get("non_tail", [])):
            print(f"{path} {name} {n}")
        return 0
    for v in found:
        print(v.render())
    if args.summary or found:
        counts: dict = {}
        for v in found:
            counts[v.rule] = counts.get(v.rule, 0) + 1
        detail = " ".join(f"{r}={c}" for r, c in sorted(counts.items()))
        print(f"event=ats_purity status={'failed' if found else 'ok'} violations={len(found)} {detail}".rstrip(),
              file=sys.stderr)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
