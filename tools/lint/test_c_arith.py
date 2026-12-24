#!/usr/bin/env python3
"""Rule tests for c_arith.py on small fixture trees (a src/ unit and its generated C), and on a
unit patsopt really compiles: a plain int a + b must be counted."""
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import c_arith  # noqa: E402

TOOL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "c_arith.py")


def located(root, path, line):
    return f"/*\nemit_instr: loc0 = {root}/{path}: 10(line={line}, offs=1) -- 20(line={line}, offs=9)\n*/\n"


def generated(root):
    """Two calls from the unit's own hats, one from common.hats, one commented out, and the int32
    and int64 instructions of the proven path (airlock.sats), which are not counted."""
    return (located(root, "src/a/private/x.hats", 3)
            + "ATSINSmove(tmp1, atspre_g1int_add_int(arg0, arg1)) ;\n"
            + "ATSINSmove(tmp2, atspre_g0int_mul_int(arg0, ATSPMVi0nt(4))) ;\n"
            + "/* INSfcall(atspre_g0int_add_int(arg0, arg1)) */\n"
            + "ATSINSmove(tmp3, atspre_g0int_add_int32(arg0, arg1)) ;\n"
            + "ATSINSmove(tmp4, atspre_g0int_sub_int64(arg2, arg3)) ;\n"
            + located(root, "src/common.hats", 7)
            + "ATSINSmove(tmpret0, atspre_g0int_add_int(arg0, arg1)) ;\n")


def run(table, extra=()):
    with tempfile.TemporaryDirectory() as root:
        files = {"src/a/x.dats": "\n",
                 "build/x_dats.c": generated(root)}
        if table is not None:
            files["tools/lint/c_arith.toml"] = table
        for path, text in files.items():
            full = os.path.join(root, path)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, "w") as f:
                f.write(text)
        out = subprocess.run([sys.executable, TOOL, "--root", root, "--build-dir", os.path.join(root, "build"),
                              *extra], capture_output=True, text=True)
        return out.returncode, out.stdout


EXACT = '[checked_calls]\n"src" = 1\n"src/a" = 2\n'
CASES = [
    ("table equal to the tree passes", EXACT, (), 0, "status=ok"),
    ("a module above its row fails", '[checked_calls]\n"src" = 1\n"src/a" = 1\n', (), 1, "src/a: 2 unproven"),
    ("a module below its row must be lowered", '[checked_calls]\n"src" = 1\n"src/a" = 3\n', (), 1,
     "lower [checked_calls] \"src/a\""),
    ("a module missing from the table is frozen at 0", '[checked_calls]\n"src/a" = 2\n', (), 1, "src: 1 unproven"),
    ("a row that reached 0 is deleted (stop at 0)", '[checked_calls]\n"src" = 1\n"src/a" = 2\n"src/b" = 0\n', (), 1,
     "src/b: [checked_calls] row holds 0"),
    ("a module that fell to 0 deletes its row", '[checked_calls]\n"src" = 1\n"src/a" = 2\n"src/b" = 4\n', (), 1,
     "delete [checked_calls] \"src/b\""),
    ("no table at all fails", None, (), 1, "status=failed"),
    ("freeze prints the real counts", None, ("--freeze",), 0, EXACT),
    ("per-unit origins", EXACT, ("--unit", "src/a/x.dats"), 0,
     "src/a/private/x.hats = 2\nsrc/common.hats = 1\n"),
]


# A unit with one unproven int sum, compiled by patsopt as CMake compiles src/ (--debug2).
PLAIN_SUM = """#include "share/atspre_staload.hats"
fun plain_sum(a: int, b: int): int = a + b
implement main0() = println!(plain_sum(1, 2))
"""


def compiled_case():
    """patsopt's real C of a + b on int is counted for the module of the file that wrote it."""
    patsopt = shutil.which("patsopt")
    patshome = os.environ.get("PATSHOME", "")
    if patsopt is None or not patshome:
        print("FAIL a compiled a + b is counted: patsopt or PATSHOME missing (run inside nix-shell)")
        return 1
    with tempfile.TemporaryDirectory() as root:
        os.makedirs(os.path.join(root, "src", "a"))
        os.makedirs(os.path.join(root, "build"))
        source = os.path.join(root, "src", "a", "plain_sum.dats")
        with open(source, "w") as f:
            f.write(PLAIN_SUM)
        cfile = os.path.join(root, "build", "plain_sum_dats.c")
        comp = subprocess.run([patsopt, "--debug2", "-IATS", patshome, "-o", cfile, "-d", source],
                              capture_output=True, text=True)
        if comp.returncode != 0:
            print(f"FAIL a compiled a + b is counted: patsopt rc={comp.returncode}\n{comp.stderr}")
            return 1
        os.makedirs(os.path.join(root, "tools", "lint"))
        with open(os.path.join(root, "tools", "lint", "c_arith.toml"), "w") as f:
            f.write("[checked_calls]\n")
        out = subprocess.run([sys.executable, TOOL, "--root", root, "--build-dir", os.path.join(root, "build")],
                             capture_output=True, text=True)
    if out.returncode != 1 or "src/a: 1 unproven" not in out.stdout:
        print(f"FAIL a compiled a + b is counted: rc={out.returncode}\n{out.stdout}")
        return 1
    return 0


def names_case():
    """The kernel and the base directories of the operating system are compiled as kernel_<name>."""
    sources = {"src/core_runtime/kernel/arena.dats": "kernel_arena_dats.c",
               "src/os_linux/base/machine_linux.dats": "kernel_machine_linux_dats.c",
               "src/os/base/log_line.dats": "kernel_log_line_dats.c",
               "src/os_linux/watch_linux.dats": "watch_linux_dats.c",
               "src/a/base/x.dats": "x_dats.c"}
    with tempfile.TemporaryDirectory() as root:
        for path in sources:
            os.makedirs(os.path.dirname(os.path.join(root, path)), exist_ok=True)
            open(os.path.join(root, path), "w").close()
        found = dict(c_arith.units(pathlib.Path(root)))
    if found != sources:
        print(f"FAIL generated names: {found}")
        return 1
    return 0


def elsewhere_case():
    """A unit of a backend the build does not have needs no C here, and its row stays; of one it has, it does."""
    failed = 0
    for built, want_rc, want_out in (("gfx_gl\n", 0, "elsewhere=1"), ("gfx_cpu\n", 1, "missing_generated_c")):
        with tempfile.TemporaryDirectory() as root:
            files = {"src/a/x.dats": "\n", "src/gfx_cpu/y.dats": "\n", "build/x_dats.c": generated(root),
                     "build/backend_dirs.txt": built, "tools/lint/c_arith.toml": EXACT + '"src/gfx_cpu" = 1\n'}
            for path, text in files.items():
                full = os.path.join(root, path)
                os.makedirs(os.path.dirname(full), exist_ok=True)
                with open(full, "w") as f:
                    f.write(text)
            out = subprocess.run([sys.executable, TOOL, "--root", root, "--build-dir", os.path.join(root, "build")],
                                 capture_output=True, text=True)
        if out.returncode != want_rc or want_out not in out.stdout:
            failed = 1
            print(f"FAIL a build of {built.strip()}: rc={out.returncode} (want {want_rc}), output:\n{out.stdout}")
    return failed


def main():
    failed = 0
    for name, table, extra, want_rc, want_out in CASES:
        rc, out = run(table, extra)
        if rc != want_rc or want_out not in out:
            failed += 1
            print(f"FAIL {name}: rc={rc} (want {want_rc}), output:\n{out}")
    missing_rc, missing_out = 0, ""
    with tempfile.TemporaryDirectory() as root:
        os.makedirs(os.path.join(root, "src", "a"))
        with open(os.path.join(root, "src", "a", "y.dats"), "w") as f:
            f.write("\n")
        out = subprocess.run([sys.executable, TOOL, "--root", root, "--build-dir", root], capture_output=True,
                             text=True)
        missing_rc, missing_out = out.returncode, out.stdout
    if missing_rc != 1 or "missing_generated_c" not in missing_out:
        failed += 1
        print(f"FAIL a unit without generated C fails: rc={missing_rc}\n{missing_out}")
    failed += elsewhere_case()
    failed += compiled_case()
    failed += names_case()
    print(f"event=c_arith_rules cases={len(CASES) + 4} failed={failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
