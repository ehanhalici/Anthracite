#!/usr/bin/env python3
"""OS-CALLS: what the program asks of the system, name by name, against tools/lint/os_calls.toml.

Every external function or object the compiled src/ units need is a row of the table, which says
which standard has it and, for what only one system has, which directory may use it. A program for Windows
is asked in its own build: its calls are the rows of [win32], with the library that has them. The names are
read from the object files, so a call made through a macro, an inline C function or a binding is
seen alike and one nobody makes is not counted; what the compiler adds is read from the program.

  S001  a name without a row: neither ISO C, POSIX.1-2008, a listed system call nor a library of
        the chosen backends
  S002  a row nobody uses any more (a table that says more than the program does); a name that only
        another build uses carries that in its row (`only`: why, or the backend directories it is for),
        and a row of a backend this build does not have (`where`) is that backend's build's to judge;
        one static file (cmake/Musl.cmake) does not say what the compiler added, so it judges no row
  S003  a name ISO C does not have, used outside the directories that speak to the system
        (SYSTEM_DIRS): shared code compiles on every system
  S004  a name of one system or of one library, used outside the directories its row names
  S006  a call of POSIX in a program for Windows, whose C library has some of the names and other meanings
  S005  a feature macro that opens more of the C headers than the table's [features] list

  os_calls.py --build-dir build    check (run after check-build)
"""

from __future__ import annotations

import argparse
import concurrent.futures
import pathlib
import re
import subprocess
import sys
import tomllib

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ats_modules as modules  # noqa: E402  (module_of, within)

ROOT = pathlib.Path(__file__).resolve().parents[2]
TABLE = "tools/lint/os_calls.toml"
# The directories that speak to the system: the backends, and the runtime kernel, whose locks and
# threads are the system's.
SYSTEM_DIRS = re.compile(r"^src/(?:(?:os|win|surf)_\w+|core_runtime/kernel)(?:/|$)")
FEATURE = re.compile(r"(?:\b|-D)(_(?:GNU|DEFAULT|BSD|SVID|ALL|XOPEN|POSIX_C|POSIX)_SOURCE)\b")
PROGRAM = "anthracite"
KINDS = ("iso_c", "posix", "system", "win32", "toolchain")
WINDOWS = "src/os_win"
# The C library's own names for the scanf family of one edition of ISO C.
EDITION = re.compile(r"^__isoc(?:99|23)_")


def elf_symbols(path):
    """(needed, defined) global names of an ELF object or program."""
    out = subprocess.run(["nm", "-g", str(path)], capture_output=True, text=True, check=True).stdout
    rows = [line.split() for line in out.splitlines() if line.strip()]
    return ({EDITION.sub("", r[-1].split("@")[0]) for r in rows if len(r) == 2}, {r[-1] for r in rows if len(r) == 3})


IR_NEEDED = re.compile(r'^(?:declare\b[^@\n]*|)@"?([\w.$]+)"?(?:\(| = external\b)', re.M)
# Global definitions: a private or internal name is its unit's own.
IR_LOCAL = r"(?:private|internal|available_externally)\b"
IR_DEFINED = re.compile(rf'^(?:define\b(?! {IR_LOCAL})[^@\n]*@"?([\w.$]+)"?\(|@"?([\w.$]+)"? = (?!external\b|{IR_LOCAL}))', re.M)
IR_ASSEMBLED = re.compile(r'^module asm "\.globl ([\w.$]+)"', re.M)


def symbols(path):
    """(needed, defined) global names of an object file: ELF, or the LLVM bitcode a -flto build writes."""
    with open(path, "rb") as f:
        bitcode = f.read(4) == b"BC\xc0\xde"
    if not bitcode:
        return elf_symbols(path)
    text = subprocess.run(["clang", "-x", "ir", str(path), "-S", "-emit-llvm", "-Xclang", "-disable-llvm-passes",
                           "-Wno-everything", "-o", "-"], capture_output=True, text=True, check=True).stdout
    needed = {EDITION.sub("", n) for n in IR_NEEDED.findall(text) if not n.startswith("llvm.")}
    return needed, {a or b for a, b in IR_DEFINED.findall(text)} | set(IR_ASSEMBLED.findall(text))


def undefined_and_defined(objects):
    """(object -> the names it needs, every name the objects define)."""
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        found = list(pool.map(symbols, objects))
    defined = set().union(*(d for _, d in found))
    return {str(o): n for o, (n, _) in zip(objects, found)}, defined


def sources(root):
    """Generated file stem -> source file of every src/ unit."""
    stems = {}
    for path in (root / "src").rglob("*.dats"):
        stems.setdefault(path.stem, []).append(path.relative_to(root).as_posix())
    return stems


def source_of(obj, stems):
    """The src/ file an object was compiled from, or None for a file outside src/."""
    stem = pathlib.Path(obj).name.removesuffix(".o").removesuffix(".c").removesuffix("_dats")
    kernel = stem.startswith("kernel_")
    found = stems.get(stem.removeprefix("kernel_") if kernel else stem, [])
    inside = [f for f in found if kernel == bool(re.search(r"/(?:kernel|base)/", f))]
    return (inside or found or [None])[0]


def linked_objects(build):
    """The object files of the program's link line: what an earlier build left behind is not among them."""
    line = build / "CMakeFiles" / f"{PROGRAM}.dir" / "link.txt"
    if not line.is_file():
        return []
    words = line.read_text(encoding="utf-8").split()
    for word in [w for w in words if w.startswith("@")]:
        words += (build / word[1:]).read_text(encoding="utf-8").split()
    # an absolute one is the C library's own start, not of the build
    return sorted({build / name for w in words if (name := w.strip('"')).endswith(".o") and not name.startswith("/")})


def program_of(build):
    """The program itself: one for another processor stands beside the script that starts it (cmake/Check.cmake)."""
    other = build / f"{PROGRAM}.elf"
    return other if other.is_file() else build / PROGRAM


def needed_by(program):
    """The names a program asks of the libraries it is loaded with; None for one static file, which asks nobody."""
    out = subprocess.run(["nm", "-D", "--undefined-only", str(program)], capture_output=True, text=True, check=True).stdout
    names = {EDITION.sub("", line.split()[-1].split("@")[0]) for line in out.splitlines() if line.strip()}
    return names or None


def calls(build, root, built=None):
    """(name -> the source files that need it, whether what the compiler adds is told too)."""
    objects = linked_objects(build)
    if not objects:
        sys.exit(f"os_calls: no object files under {build}: build first")
    needs, defined = undefined_and_defined(objects)
    stems, used = sources(root), {}
    for obj, names in needs.items():
        src = source_of(obj, stems)
        for name in names - defined:
            used.setdefault(name, set()).add(src or pathlib.Path(obj).name)
    needed = None if WINDOWS in (built or ()) else needed_by(program_of(build))
    for name in (needed or set()) - set(used):
        used[name] = {PROGRAM}
    return used, needed is not None


def row_of(name, table):
    """(kind, row) of a name: its own row, or the library whose pattern it matches."""
    for kind in KINDS:
        if name in table.get(kind, {}):
            return kind, table[kind][name]
    for library, row in table.get("library", {}).items():
        if re.fullmatch(row["names"], name):
            return "library", {**row, "library": library}
    return None, None


def allowed(src, where):
    return any(modules.within(modules.module_of(src), d) or src == d for d in where)


def judged(row, built):
    """Whether this build can tell that nobody uses the row."""
    if not isinstance(row, dict):
        return True
    only = row.get("only", row.get("where"))
    return only is None or isinstance(only, list) and any(modules.is_built(d, built) for d in only)


def check_calls(used, table, built=None, whole=True):
    """whole: used has every name of the program; else (one static file) no row is judged stale."""
    errors, seen = [], set()
    for name, files in sorted(used.items()):
        kind, row = row_of(name, table)
        if kind is None:
            errors.append(f"S001 {name} ({', '.join(sorted(files))}): not in {TABLE}")
            continue
        seen.add((kind, row["library"] if kind == "library" else name))
        for src in sorted(files):
            if kind == "posix" and src.startswith("src/") and not SYSTEM_DIRS.match(modules.module_of(src)):
                errors.append(f"S003 {src}: {name} is POSIX, not ISO C: call it in a backend directory")
            if kind == "posix" and WINDOWS in (built or ()):
                errors.append(f"S006 {src}: {name} is POSIX, and this program is for Windows")
            if kind in ("system", "win32", "library") and not allowed(src, row["where"]):
                errors.append(f"S004 {src}: {name} belongs to {', '.join(row['where'])}")
    for kind in (*KINDS, "library"):
        for name, row in table.get(kind, {}).items():
            told = WINDOWS in built if kind == "win32" and built is not None else whole
            if told and (kind, name) not in seen and judged(row, built):
                errors.append(f"S002 {TABLE}: {name} is used by nobody")
    return errors


def check_features(texts, table):
    """texts: path -> text of the C files and the build files."""
    known, errors, seen = table.get("features", {}), [], set()
    for path, text in sorted(texts.items()):
        code = re.sub(r"/\*.*?\*/", "", text, flags=re.S) if not path.endswith((".cmake", ".txt")) else re.sub(r"#.*", "", text)
        for macro in sorted(set(FEATURE.findall(code))):
            seen.add(macro)
            if path not in known.get(macro, []):
                errors.append(f"S005 {path}: {macro} opens more of the C headers than POSIX")
    for macro, files in known.items():
        for path in files:
            if macro not in FEATURE.findall(texts.get(path, "")):
                errors.append(f"S002 {TABLE}: {path} no longer defines {macro}")
    return errors


def feature_texts(root):
    files = [p for ext in ("*.cats", "*.c", "*.h", "*.sats", "*.dats") for p in (root / "src").rglob(ext)]
    files += [*(root / "cmake").glob("*.cmake"), root / "CMakeLists.txt"]
    return {p.relative_to(root).as_posix(): p.read_text(encoding="utf-8", errors="replace") for p in files}


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--build-dir", type=pathlib.Path, required=True)
    parser.add_argument("--list", action="store_true", help="print the names in use with their files")
    args = parser.parse_args()
    table = tomllib.loads((ROOT / TABLE).read_text(encoding="utf-8"))
    built = modules.built_backends(args.build_dir)
    used, whole = calls(args.build_dir, ROOT, built)
    if args.list:
        for name, files in sorted(used.items()):
            print(f"{row_of(name, table)[0] or '-':9} {name}: {', '.join(sorted(files))}")
        return 0
    errors = check_calls(used, table, built, whole) + check_features(feature_texts(ROOT), table)
    print(*errors, sep="\n", end="\n" if errors else "")
    print(f"os_calls names={len(used)} violations={len(errors)}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
