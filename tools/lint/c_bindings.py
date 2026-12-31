#!/usr/bin/env python3
"""Checks every C binding ("mac#" / "ext#" / "sta#") of an ATS boundary file
against the real C declaration, as clang sees it.

The boundary files come from tools/lint/ats_purity.toml. A probe translation
unit pulls in the ATS C prelude plus every boundary file's %{# ... %} block (the
same headers the generated C sees); clang's JSON AST gives each function's
parameter and result types. The proofs of an ATS signature
(`pf: !RingHeld(w, r) | w: int w`, `(RingHeld(w, r) | void)`) are erased and have no C counterpart:
only what stands behind the bar is compared. Compared per binding:

  error  : unresolved C symbol, parameter count, class (integer / floating /
           pointer / void) or integer width differs; a binding to a
           function-like macro (C declares no types for it, so nothing can be
           compared) unless it is listed in the [[c_macro_bindings]] table of
           ats_purity.toml (file, name, reason); a listed entry that no longer
           binds a macro is an error too, so the list cannot rot
  note   : same-width integer with different signedness (int vs GLenum)

An ATS type declared `abst@ype T = $extype "c type"` stands for that C type. Passed or returned by
value it must meet exactly that type in C: another type, another sign or a C type this check does
not know is an error, never a note. Two declarations of one name with different C types are an
error too.

A C struct is declared by the fields ATS reads or writes: `typedef T = $extype_struct "struct stat" of
{ st_size = Wide, ... }`. Each field must have the class and the sign C gives it and be no narrower
(a wider one is C's own widening), a field that is a struct itself exactly that struct, and `&T` in a
binding must meet a pointer to that very type (or a void pointer). An error, never a note.

A C enum is 32 bits wide, unsigned unless one of its constants is below 0; one that clang does not define or
whose constants do not fit stays a type this check does not know.

A project macro is turned into a `static inline` function with explicit C
parameter and result types, which makes it checkable; only macros that cannot
be a function (type-generic, lvalue use) belong in the allow-list.

  c_bindings.py --build-dir build [--verbose]

A build for Windows names its own compiler, headers and C library (c_target.txt, cmake/Windows.cmake): then the
files of the Windows backends are checked and those of the other systems, whose headers are not there, are not; in
every other build it is the other way round. One for Android (cmake/Android.cmake) names them too: it has the headers
of its own backends alone.

Exit 1 on any error. Needs clang and PATSHOME (run inside nix-shell / CTest).
"""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import tomllib

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ats_modules as modules  # noqa: E402
import ats_purity as gate  # noqa: E402

ROOT = gate.ROOT
PRELUDE = ["pats_ccomp_config.h", "pats_ccomp_basics.h", "pats_ccomp_typedefs.h",
           "pats_ccomp_instrset.h", "pats_ccomp_memalloc.h", "pats_ccomp_memalloca.h",
           "pats_ccomp_exception.h"]
PRELUDE_CATS = ["basics", "integer", "pointer", "integer_long", "integer_size", "integer_short", "bool",
                "char", "float", "integer_ptr", "integer_fixed", "memory", "string", "strptr", "fprintf",
                "filebas", "list", "option", "array", "arrayptr", "arrayref", "matrix", "matrixptr"]
# Kernel translation units define their root cells; the probe needs the macros.
KERNEL_FLAGS = ["ANTH_KERNEL_POOL_IMPL", "ANTH_KERNEL_ARENA_IMPL"]

# Written by cmake/Windows.cmake, a line each: the compiler, the C of ATS2 it takes, and its flags.
TARGET = "c_target.txt"

INT_WIDTH = {"char": 8, "signed char": 8, "unsigned char": 8, "short": 16, "unsigned short": 16,
             "int": 32, "unsigned int": 32, "long": 64, "unsigned long": 64,
             "long long": 64, "unsigned long long": 64, "_Bool": 8}
ATS_SCALAR = {"int": ("int", 32, True), "bool": ("int", 32, True), "uint": ("int", 32, False),
              "lint": ("int", 64, True), "ulint": ("int", 64, False), "llint": ("int", 64, True),
              "ullint": ("int", 64, False), "size_t": ("int", 64, False), "ssize_t": ("int", 64, True),
              "sint": ("int", 16, True), "usint": ("int", 16, False),
              "char": ("int", 8, True), "uchar": ("int", 8, False), "byte": ("int", 8, False),
              "double": ("float", 64, True), "float": ("float", 32, True), "void": ("void", 0, True)}
NAT_INDEXED = re.compile(r"^(int|natLt|natLte|Ix|intGte|intLt|intBtw|uint)\b")


ALIASES: dict = {}   # `typedef hid = natLt(HEAPS)` style aliases of the scanned sources
EXTYPES: dict = {}   # `abst@ype T = $extype "c type"` of the scanned sources: T -> set of C types
COMMENT = re.compile(r"\(\*.*?\*\)", re.S)     # `(pf: Held | (*none*))`: no dynamic parameter
EXTYPE_DECL = re.compile(r"\babst(?:@ype|0ype|type|flat)\s+([A-Za-z_]\w*)\s*=\s*\$extype\s*\"([^\"]*)\"")


RESOLVED: dict = {}  # `abst@ype T = $extype "pthread_t"`: T -> the type behind that C name (unsigned long)
PROBED_TYPE = "anth_probe_type_"
CLASHES: list = []   # structs declared twice, not alike
ENUMS: dict = {}     # the enums clang defines: name -> the class of the 32 bits it gives them
STRUCTS: dict = {}   # `typedef T = $extype_struct "c type" of { field = type, ... }`: T -> (C type, fields, place)
STRUCT_DECL = re.compile(r"\btypedef\s+([A-Za-z_]\w*)\s*=\s*\$extype_struct\s*\"([^\"]*)\"\s*of\s*\{([^{}]*)\}")
FIELD = "anth_probe_field_"


def unalias(text: str) -> str:
    t = text.strip()
    head = re.match(r"!?\s*([A-Za-z_]\w*)\s*$", t)
    return ALIASES[head.group(1)] if head and head.group(1) in ALIASES else t


def extype_of(text: str) -> str | None:
    """The $extype name an ATS type stands for by value, or None (`&T` is a pointer)."""
    t = re.sub(r">>.*$", "", unalias(text).lstrip("!").strip()).strip()
    return t if t in EXTYPES else None


def c_spelling(qual: str) -> str:
    """A C type without its top-level qualifiers and spare blanks (`const` behind a `*` stays)."""
    t = re.sub(r"\s+", " ", qual).strip()
    return t if "*" in t else re.sub(r"\b(?:const|volatile)\b\s*", "", t).strip()


def compare_extype(name: str, c: str) -> str | None:
    """Why the $extype type `name` is not the C type c, or None when it is."""
    declared = EXTYPES[name]
    if len(declared) != 1:
        return f"'{name}' is declared with different C types: {', '.join(sorted(declared))}"
    (own,) = declared
    if c_class(c)[0] == "unknown":
        return f"'{name}' ($extype \"{own}\") meets the unclassified C type '{c}'"
    if c_spelling(c) not in (c_spelling(own), c_spelling(RESOLVED.get(name, own))):
        return f"'{name}' ($extype \"{own}\") vs C '{c}'"
    return None


def ats_class(text: str) -> tuple:
    t = unalias(text)
    if t.startswith("&"):
        return ("pointer", 64, True)
    t = t.lstrip("!").strip()
    t = re.sub(r"^#?\[[^\]]*\]\s*", "", t)        # existential [n:nat] int(n), #[r:int] int(r)
    t = re.sub(r">>.*$", "", t).strip()
    head = re.match(r"[A-Za-z_][A-Za-z0-9_]*", t)
    if not head:
        return ("pointer", 64, True)
    name = head.group(0)
    if name in ATS_SCALAR:
        return ATS_SCALAR[name]
    if NAT_INDEXED.match(t):
        return ("int", 32, True)
    return ("pointer", 64, True)                  # string, ptr, boxed / linear owners


ENUM_BY_VALUE = re.compile(r"(?:(?:const|volatile)\s+)*enum\s+(\w+)(?:\s+(?:const|volatile))*")


def enum_class(node: dict) -> tuple | None:
    """The class of an EnumDecl of clang's AST, from its constants: unsigned unless one is below 0. None when it is
    not defined there, a constant cannot be read, or they do not all fit into 32 bits."""
    values = []
    for constant in (n for n in node.get("inner", []) if n.get("kind") == "EnumConstantDecl"):
        given = [n for n in constant.get("inner", []) if n.get("kind", "").endswith("Expr")]
        while given and given[0].get("kind") != "ConstantExpr":
            given = given[0].get("inner", [])
        if given and "value" not in given[0] or not given and constant.get("inner"):
            return None
        values.append(int(given[0]["value"]) if given else values[-1] + 1 if values else 0)
    if not values:
        return None
    signed = min(values) < 0
    low, high = (-2**31, 2**31 - 1) if signed else (0, 2**32 - 1)
    return ("int", 32, signed) if low <= min(values) and max(values) <= high else None


def c_class(qual: str) -> tuple:
    enum = ENUM_BY_VALUE.fullmatch(qual.strip())
    if enum:
        return ENUMS.get(enum.group(1), ("unknown", 0, True))
    t = re.sub(r"\b(const|volatile|restrict|struct|enum|union|__restrict)\b", "", qual).strip()
    if "*" in t or "[" in t or "(" in t:
        return ("pointer", 64, True)
    t = re.sub(r"\s+", " ", t)
    if t == "void":
        return ("void", 0, True)
    if t in ("float",):
        return ("float", 32, True)
    if t in ("double", "long double"):
        return ("float", 64, True)
    t = re.sub(r"\bsigned ", "", t).replace(" int", "") if t not in ("unsigned int",) else t
    t = {"unsigned": "unsigned int", "long int": "long", "unsigned long int": "unsigned long"}.get(t, t)
    width = INT_WIDTH.get(t)
    if width is None:
        return ("unknown", 0, True)
    return ("int", width, not t.startswith("unsigned") and t != "_Bool")


def without_proofs(text: str) -> str:
    """The dynamic part of a parameter list or a result: what follows its own `|`, if it has one."""
    t = text.strip()
    inner = t[1:-1] if t.startswith("(") and t.endswith(")") else t
    depth = 0
    for at, ch in enumerate(inner):
        depth += ch in "([{"
        depth -= ch in ")]}"
        if ch == "|" and depth == 0:
            return inner[at + 1:]
    return text


def split_list(text: str) -> list[str]:
    out, depth, cur = [], 0, ""
    for ch in text:
        depth += ch in "([{"
        depth -= ch in ")]}"
        if ch == "," and depth == 0:
            out.append(cur)
            cur = ""
        else:
            cur += ch
    if cur.strip():
        out.append(cur)
    return out


def split_params(text: str) -> list[str]:
    return [p.split(":", 1)[1] if ":" in p else p for p in split_list(text)]


def ats_bindings(files: dict, cfg: gate.Config) -> list[dict]:
    sources = [gate.lex(p, t) for p, t in files.items() if p.endswith(gate.ATS_SUFFIXES)]
    exported = {m.group(1) for s in sources
                for m in re.finditer(r"\bimplement\s+(?:\{[^}]*\}\s*)*(\w+)", s.code)}
    found = []
    for src in sources:
        for m in re.finditer(r"\btypedef\s+(\w+)\s*=\s*([^\n]+)", src.code):
            ALIASES.setdefault(m.group(1), m.group(2).strip())
        for m in EXTYPE_DECL.finditer(src.raw):
            if src.code[m.start()] == "a":          # not inside a comment
                EXTYPES.setdefault(m.group(1), set()).add(m.group(2))
        for m in STRUCT_DECL.finditer(src.raw):
            if src.code[m.start()] == "t":
                fields = [f.split("=", 1) for f in split_list(COMMENT.sub("", m.group(3)))]
                place = f"{src.path}:{src.position(m.start())[0]} {m.group(1)}"
                new = (m.group(2), {n.strip(): t.strip() for n, t in fields}, place)
                old = STRUCTS.setdefault(m.group(1), new)
                if old[:2] != new[:2]:
                    CLASHES.append(f"{place}: declared otherwise in {old[2].split(' ')[0]}")
    for src in sources:
        if not cfg.is_boundary(src.path):
            continue
        for offset, text in src.strings:
            m = gate.BINDING.match(text)
            if not m:
                continue
            head = src.code.rfind("fun ", 0, offset)
            decl = re.match(r"fun\s+([A-Za-z_]\w*)\s*((?:\{[^{}]*\}\s*)*)\((.*)\)\s*:\s*(.*?)\s*=\s*\"$",
                            src.raw[head:offset + 1].replace("\n", " "), re.S)
            if not decl or decl.group(1) in exported:
                continue
            name = decl.group(1)
            found.append({"path": src.path, "line": src.position(offset)[0], "ats": name,
                          "c": m.group(2) or name, "params": split_params(without_proofs(COMMENT.sub("", decl.group(3)))),
                          "bounds": dict(re.findall(r"\b(\w+)\s*<=\s*(\d+)", decl.group(2))),
                          "result": without_proofs(re.sub(r"^<[^>]*>\s*", "", decl.group(4)))})
    return found


# What a file declares in a build for Android, and in every other.
ANDROID_BRANCHES = re.compile(r"^#if defined\(ANTHRACITE_ANDROID\)\n#then\n(.*?)(?:^#else\n(.*?))?^#endif$", re.M | re.S)


def of_target(text: str, android: bool) -> str:
    """The text with the declarations the build does not compile blanked, each line at its place."""
    def kept(m):
        first, second = m.start(1) - m.start(), m.start(2) - m.start() if m.group(2) is not None else None
        whole, blank = m.group(0), lambda part: re.sub(r"[^\n]", "", part)
        if second is None:
            return whole if android else blank(whole)
        return whole[:second] + blank(whole[second:]) if android else blank(whole[:first] + m.group(1)) + whole[first + len(m.group(1)):]
    return ANDROID_BRANCHES.sub(kept, text)


def probe_source(files: dict, cfg: gate.Config) -> str:
    lines = [f'#include "{h}"' for h in PRELUDE]
    lines += [f"#define {flag} 1" for flag in KERNEL_FLAGS]
    lines += [f'#include "prelude/CATS/{name}.cats"' for name in PRELUDE_CATS]
    for path, text in sorted(files.items()):
        if not cfg.is_boundary(path) or not path.endswith(gate.ATS_SUFFIXES):
            continue
        for block in re.findall(r"%\{[#^$]?\n?(.*?)%\}", text, re.S):
            lines.append(f"/* {path} */")
            lines.append(block)
    for name, declared in sorted(EXTYPES.items()):
        if len(declared) == 1:
            lines.append(f"void {PROBED_TYPE}{name}({min(declared)} v);")
    for name, (own, fields, _) in sorted(STRUCTS.items()):
        lines += [f"void {FIELD}{name}__{f}(__typeof__((({own} *)0)->{f}) v);" for f in fields]
    return "\n".join(lines) + "\n"


def clang_view(probe: str, build_dir: pathlib.Path) -> tuple[dict, set]:
    home = os.environ.get("PATSHOME")
    if not home:
        raise SystemExit("c_bindings: PATSHOME is not set (run inside nix-shell)")
    clang, target = "clang", []
    if (build_dir / TARGET).is_file():
        clang, home, *target = (build_dir / TARGET).read_text(encoding="utf-8").splitlines()
    flags = [*target, "-I", home, "-I", f"{home}/ccomp/runtime", "-I", str(ROOT / "src"), "-I", str(ROOT / "tests"), "-I", str(ROOT / "vendor"),
             "-I", str(build_dir), "-D_XOPEN_SOURCE=700", "-DATS_MEMALLOC_LIBC", "-w",
             "-DANTH_CACHE_LINE=64"]      # kernel.cats asks for it; no signature depends on the value
    with tempfile.TemporaryDirectory() as tmp:
        path = pathlib.Path(tmp) / "probe.c"
        path.write_text(probe)
        ast = subprocess.run([clang, "-fsyntax-only", "-Xclang", "-ast-dump=json", *flags, str(path)],
                             capture_output=True, text=True)
        if ast.returncode != 0:
            raise SystemExit("c_bindings: probe does not compile:\n" + ast.stderr[-4000:])
        macros = subprocess.run([clang, "-E", "-dM", *flags, str(path)], capture_output=True, text=True).stdout
    funcs, typedefs = {}, {}
    ENUMS.clear()
    for node in json.loads(ast.stdout).get("inner", []):
        if node.get("kind") == "TypedefDecl":
            typedefs[node["name"]] = node["type"].get("desugaredQualType") or node["type"].get("qualType", "")
        if node.get("kind") == "EnumDecl" and "name" in node and enum_class(node):
            ENUMS[node["name"]] = enum_class(node)
        if node.get("kind") != "FunctionDecl" or "name" not in node:
            continue
        params = [without_function_typedef(p.get("type", {}).get("desugaredQualType") or p.get("type", {}).get("qualType", ""), typedefs)
                  for p in node.get("inner", []) if p.get("kind") == "ParmVarDecl"]
        qual = node["type"].get("qualType", "")
        result = qual.split("(", 1)[0].strip()
        result = typedefs.get(result, result)     # a result keeps its typedef's name, a parameter does not
        funcs.setdefault(node["name"], (params, result, qual.endswith("...)")))
    RESOLVED.clear()
    RESOLVED.update((name, funcs[PROBED_TYPE + name][0][0]) for name in EXTYPES if PROBED_TYPE + name in funcs)
    names = set(re.findall(r"^#define\s+([A-Za-z_]\w*)", macros, re.M))
    return funcs, names


def without_function_typedef(c: str, typedefs: dict) -> str:
    """`fn_t *` for `typedef void fn_t(int)` is `void (*)(int)`: clang keeps the name of a function type."""
    m = re.fullmatch(r"(\w+) \*", c)
    function = re.fullmatch(r"([^()]*?)\s*(\([^()]*\))", typedefs.get(m.group(1), "")) if m else None
    return f"{function.group(1)} (*){function.group(2)}" if function else c


def plain(c: str) -> str:
    """A C type without qualifiers and spare blanks."""
    return re.sub(r"\s+", " ", re.sub(r"\b(?:const|volatile|restrict|__restrict)\b", "", c)).replace(" *", "*").strip()


def compare_struct_reference(ats: str, c: str) -> str | None:
    """Why `&T` of a declared struct does not meet the C pointer c, or None when it does."""
    m = re.match(r"&\s*(\w+)", unalias(ats))
    if not m or m.group(1) not in STRUCTS:
        return None
    own = plain(STRUCTS[m.group(1)][0]) + "*"
    return None if plain(c) in (own, "void*") else f"'&{m.group(1)}' ($extype_struct \"{own[:-1]}\") vs C '{c}'"


def compare_fields(funcs: dict) -> list:
    """The fields of every declared struct against the types C gives them; one name is one struct."""
    errors = list(CLASHES)
    for name, (_, fields, place) in sorted(STRUCTS.items()):
        for field, ats in fields.items():
            ((c,), _, _) = funcs[f"{FIELD}{name}__{field}"]
            if ats in STRUCTS:
                fits = plain(c) == plain(STRUCTS[ats][0])
            elif extype_of(ats) is not None:
                fits = compare_extype(extype_of(ats), c) is None
            else:
                a, k = ats_class(ats), c_class(c)
                fits = a[0] == k[0] and (a[0] == "pointer" or (a[2] == k[2] and a[1] >= k[1]))
            if not fits:
                errors.append(f"{place}: field {field} ATS '{ats}' vs C '{c}'")
    return errors


def fits_by_bound(ats: str, a: tuple, k: tuple, bounds: dict) -> bool:
    """An unsigned `ulint(n)` that goes to a narrower C type which holds every n up to the bound its function sets."""
    m = re.fullmatch(r"\w+\((\w+)\)", ats.strip())
    return bool(m) and m.group(1) in bounds and a[0] == k[0] == "int" and not a[2] and a[1] > k[1] \
        and int(bounds[m.group(1)]) < 2 ** (k[1] - k[2])


def compare(b: dict, funcs: dict, macros: set) -> tuple[list, list]:
    errors, notes = [], []
    where = f"{b['path']}:{b['line']} {b['ats']} -> {b['c']}"
    if b["c"] not in funcs:
        if b["c"] in macros:
            notes.append(f"{where}: macro binding (types not declared in C)")
        else:
            errors.append(f"{where}: no C declaration or macro")
        return errors, notes
    cparams, cresult, variadic = funcs[b["c"]]
    aparams = [p for p in b["params"] if p.strip()]
    if not variadic and len(aparams) != len(cparams):
        errors.append(f"{where}: {len(aparams)} ATS parameters, {len(cparams)} in C")
        return errors, notes
    pairs = list(zip(aparams, cparams)) + [(b["result"], cresult)]
    for index, (ats, c) in enumerate(pairs):
        role = "result" if index == len(pairs) - 1 else f"parameter {index + 1}"
        reference = compare_struct_reference(ats, c)
        if reference:
            errors.append(f"{where}: {role} ATS {reference}")
            continue
        ext = extype_of(ats)
        if ext is not None:
            reason = compare_extype(ext, c)
            if reason:
                errors.append(f"{where}: {role} ATS {reason}")
            continue
        a, k = ats_class(ats), c_class(c)
        if k[0] == "unknown":
            notes.append(f"{where}: {role} C type '{c}' not classified")
        elif fits_by_bound(ats, a, k, b.get("bounds", {})):
            continue
        elif a[0] != k[0] or (a[0] in ("int", "float") and a[1] != k[1]):
            errors.append(f"{where}: {role} ATS '{ats.strip()}' vs C '{c}'")
        elif a[0] == "int" and a[2] != k[2]:
            notes.append(f"{where}: {role} signedness ATS '{ats.strip()}' vs C '{c}'")
    return errors, notes


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--build-dir", default=str(ROOT / "build"))
    ap.add_argument("--verbose", action="store_true", help="print notes too")
    args = ap.parse_args(argv)
    cfg = gate.Config.load(gate.CONFIG)
    built = modules.built_backends(args.build_dir)
    other_target = (pathlib.Path(args.build_dir) / TARGET).is_file()
    android = other_target and "android" in (pathlib.Path(args.build_dir) / TARGET).read_text(encoding="utf-8")
    files = {p: of_target(t, android) for p, t in gate.read_tree(False).items()
             if modules.has_headers(p, built, other_target)}
    if "src/os_win" in (built or ()):
        INT_WIDTH.update({"long": 32, "unsigned long": 32})
        ATS_SCALAR.update(lint=("int", 32, True), ulint=("int", 32, False))
    bindings = ats_bindings(files, cfg)
    funcs, macros = clang_view(probe_source(files, cfg), pathlib.Path(args.build_dir))
    allowed = {(e["file"], e["name"]): e["reason"] for e in
               tomllib.loads(gate.CONFIG.read_text()).get("c_macro_bindings", [])}
    errors, notes, used = compare_fields(funcs), [], set()
    for b in bindings:
        e, n = compare(b, funcs, macros)
        if any("macro binding" in line for line in n):
            key = (b["path"], b["c"])
            if key in allowed:
                used.add(key)
            else:
                e.append(f"{b['path']}:{b['line']} {b['ats']} -> {b['c']}: macro binding, C declares no types for it; "
                         f"make it a typed static inline function or add it to [[c_macro_bindings]]")
        errors += e
        notes += n
    for file, name in sorted(set(allowed) - used):
        errors.append(f"{file}: [[c_macro_bindings]] entry '{name}' binds no macro any more; remove it")
    for line in errors:
        print("error:", line)
    if args.verbose:
        for line in notes:
            print("note:", line)
    macro_count = sum(1 for n in notes if "macro binding" in n)
    print(f"event=c_bindings status={'failed' if errors else 'ok'} bindings={len(bindings)} structs={len(STRUCTS)} "
          f"errors={len(errors)} macro_bindings={macro_count} allow_listed={len(used)} "
          f"notes={len(notes) - macro_count}", file=sys.stderr)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
