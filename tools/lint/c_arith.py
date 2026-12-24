#!/usr/bin/env python3
"""C-ARITH: unproven int arithmetic left in the generated C.

The prelude's int/lint/llint operations (+ - * / %, nmod, neg, abs, succ, pred; g0 and g1) are
the unchecked C operators: an overflow is undefined behaviour that no proof rules out. Proven
arithmetic (foundation/arith_strict.hats) lowers through src/airlock.sats to the prelude's
fixed-width instructions instead (atspre_g0int_*_int32, atspre_g0int_*_int64), which are not
counted here, so a file whose arithmetic is proven counts 0.

Each src/ unit's generated C (<build>/<name>_dats.c; for the units linked with
the kernel kernel_<name>_dats.c) is scanned for calls of those names. patsopt's
--debug2 location comments name the ATS source of every instruction, so a call
is counted for the file that wrote it (a header's function is counted in every
unit that includes it). The counts are summed per module of that file
(ats_modules.module_of) and frozen in tools/lint/c_arith.toml [checked_calls]:
above the table fails, below it fails until the row is lowered, so the table
always equals the tree and only shrinks (ATS035 guards it against HEAD). Code
outside the repository (the prelude's template bodies) counts for the unit's
own module.

A build compiles the backends it was configured for (ats_modules.built_backends). A unit of another
one is counted where its C is there, for a test; where it is not, that backend's own build counts it,
and its module's row is not called too high here.

  c_arith.py --build-dir build          check (run after check-build)
  c_arith.py --build-dir build --freeze print the table of the current counts
  c_arith.py --build-dir build --unit src/a/b.dats   per-source counts of one unit
"""

from __future__ import annotations

import argparse
import bisect
import os
import pathlib
import re
import sys
import tomllib

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ats_modules as modules  # noqa: E402  (module_of)

ROOT = pathlib.Path(__file__).resolve().parents[2]
TABLE = "checked_calls"
LOCATION = re.compile(r"(/[^\s:]+\.(?:dats|hats|sats)): \d+\(line=")

# The prelude's plain int operations (prelude/CATS/integer.cats); the fixed-width int32/int64
# names of the proven path are other names, and a call is the name followed by "(".
OPERATIONS = ("add", "sub", "mul", "div", "mod", "nmod", "neg", "abs", "succ", "pred")
KINDS = ("int", "lint", "llint")


def unproven_names() -> list:
    """The prelude names of unproven int/lint/llint arithmetic, g0 and their g1 macro aliases."""
    return sorted(f"atspre_{g}int_{op}_{kind}" for g in ("g0", "g1") for op in OPERATIONS for kind in KINDS)


def call_pattern(names: list) -> re.Pattern:
    """A call of one of the names."""
    return re.compile(r"\b(?:" + "|".join(map(re.escape, names)) + r")\s*\(")


COMMENT = re.compile(r"/\*.*?\*/", re.S)
# The units linked with the kernel: the kernel and the base directory of an operating system backend
# (ATS_KERNEL_SOURCES of CMakeLists.txt).
KERNEL_UNIT = re.compile(r"src/(?:core_runtime/kernel|os_\w+/base)/[^/]+$")


def units(root: pathlib.Path) -> list:
    """(source, generated C name) of every src/ unit, as CMake compiles them."""
    out = []
    for path in sorted((root / "src").rglob("*.dats")):
        rel = path.relative_to(root).as_posix()
        kernel = KERNEL_UNIT.match(rel)
        out.append((rel, ("kernel_" if kernel else "") + path.stem + "_dats.c"))
    return out


def origin_of(path: str, root: pathlib.Path, unit: str) -> str:
    """The repository file a location names; a path outside it counts for the unit."""
    try:
        return pathlib.Path(os.path.realpath(path)).relative_to(root.resolve()).as_posix()
    except ValueError:
        return unit


def unit_counts(text: str, pattern: re.Pattern, root: pathlib.Path, unit: str) -> dict:
    """Calls (outside comments) per source file of one generated C file: a call
    belongs to the file of the latest location comment before it."""
    spans = [(m.start(), m.end()) for m in COMMENT.finditer(text)]
    starts = [a for a, _ in spans]
    marks = [(m.start(), m.group(1)) for m in LOCATION.finditer(text)]
    mark_pos = [p for p, _ in marks]
    counts: dict = {}
    for m in pattern.finditer(text):
        k = bisect.bisect_right(starts, m.start()) - 1
        if k >= 0 and m.start() < spans[k][1]:
            continue
        j = bisect.bisect_right(mark_pos, m.start()) - 1
        origin = origin_of(marks[j][1], root, unit) if j >= 0 else unit
        counts[origin] = counts.get(origin, 0) + 1
    return counts


def module_key(origin: str, unit: str) -> str:
    return modules.module_of(origin if origin.startswith("src/") else unit)


def measure(root: pathlib.Path, build: pathlib.Path) -> tuple:
    """({module: calls}, {unit: {origin: calls}}, [missing generated C], {modules counted elsewhere})."""
    pattern = call_pattern(unproven_names())
    built = modules.built_backends(build)
    elsewhere: set = set()
    per_module: dict = {}
    per_unit: dict = {}
    missing = []
    for unit, cname in units(root):
        cpath = build / cname
        if not cpath.is_file():
            if modules.is_built(unit, built):
                missing.append(cname)
            else:
                elsewhere.add(modules.module_of(unit))
            continue
        counts = unit_counts(cpath.read_text(errors="replace"), pattern, root, unit)
        per_unit[unit] = counts
        for origin, n in counts.items():
            key = module_key(origin, unit)
            per_module[key] = per_module.get(key, 0) + n
    return per_module, per_unit, missing, elsewhere


def check(per_module: dict, frozen: dict, elsewhere: set = frozenset()) -> list:
    errors = []
    for mod in sorted(set(per_module) | set(frozen)):
        n, limit = per_module.get(mod, 0), frozen.get(mod, 0)
        if n > limit:
            errors.append(f"{mod}: {n} unproven arithmetic calls > frozen {limit}: prove the new "
                          f"arithmetic (foundation/arith_strict.hats)")
        elif n < limit and mod in elsewhere:
            continue
        elif n < limit:
            errors.append(f"{mod}: {n} < frozen {limit}: {'delete' if n == 0 else 'lower'} [{TABLE}] \"{mod}\" in "
                          f"tools/lint/c_arith.toml")
        elif mod in frozen and limit == 0:
            # Stop at 0: a module that reached 0 leaves the table (and ATS035 keeps it out).
            errors.append(f"{mod}: [{TABLE}] row holds 0: delete it from tools/lint/c_arith.toml")
    return errors


def print_unit(per_unit: dict, unit: str) -> int:
    for origin, n in sorted(per_unit.get(unit, {}).items()):
        print(f"{origin} = {n}")
    return 0


def print_freeze(per_module: dict) -> int:
    print(f"[{TABLE}]")
    for mod in sorted(per_module):
        print(f"\"{mod}\" = {per_module[mod]}")
    return 0


def run_check(root: pathlib.Path, per_module: dict, per_unit: dict, elsewhere: set) -> int:
    table = root / "tools" / "lint" / "c_arith.toml"
    frozen = tomllib.loads(table.read_text()).get(TABLE, {}) if table.is_file() else {}
    errors = check(per_module, frozen, elsewhere)
    for e in errors:
        print(f"C-ARITH {e}")
    status = "failed" if errors else "ok"
    print(f"event=c_arith status={status} units={len(per_unit)} calls={sum(per_module.values())} "
          f"modules={len(per_module)}{f' elsewhere={len(elsewhere)}' if elsewhere else ''}")
    return 1 if errors else 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--root", default=str(ROOT))
    ap.add_argument("--build-dir", required=True)
    ap.add_argument("--freeze", action="store_true")
    ap.add_argument("--unit")
    args = ap.parse_args()
    root = pathlib.Path(args.root)
    per_module, per_unit, missing, elsewhere = measure(root, pathlib.Path(args.build_dir))
    if missing:
        print(f"event=c_arith status=failed reason=missing_generated_c count={len(missing)} "
              f"first={missing[0]} (build check-build first)")
        return 1
    if args.unit:
        return print_unit(per_unit, args.unit)
    if args.freeze:
        return print_freeze(per_module)
    return run_check(root, per_module, per_unit, elsewhere)


if __name__ == "__main__":
    sys.exit(main())
