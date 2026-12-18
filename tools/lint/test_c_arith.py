#!/usr/bin/env python3
"""Rule tests for c_arith.py on small fixture trees (a src/ unit and its generated C)."""
import os
import subprocess
import sys
import tempfile

TOOL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "c_arith.py")

CHECKED = ("#define atspre_g0int_add_int anth_checked_add_int\n"
           "#define atspre_g0int_mul_int anth_checked_mul_int\n")


def located(root, path, line):
    return f"/*\nemit_instr: loc0 = {root}/{path}: 10(line={line}, offs=1) -- 20(line={line}, offs=9)\n*/\n"


def generated(root):
    """Two calls from the unit's own hats, one from common.hats, one commented out, one int32."""
    return (located(root, "src/a/private/x.hats", 3)
            + "ATSINSmove(tmp1, atspre_g1int_add_int(arg0, arg1)) ;\n"
            + "ATSINSmove(tmp2, atspre_g0int_mul_int(arg0, ATSPMVi0nt(4))) ;\n"
            + "/* INSfcall(atspre_g0int_add_int(arg0, arg1)) */\n"
            + "ATSINSmove(tmp3, atspre_g0int_add_int32(arg0, arg1)) ;\n"
            + located(root, "src/common.hats", 7)
            + "ATSINSmove(tmpret0, atspre_g0int_add_int(arg0, arg1)) ;\n")


def run(table, extra=()):
    with tempfile.TemporaryDirectory() as root:
        files = {"src/checked_int.cats": CHECKED, "src/a/x.dats": "\n",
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
    ("a module above its row fails", '[checked_calls]\n"src" = 1\n"src/a" = 1\n', (), 1, "src/a: 2 checked"),
    ("a module below its row must be lowered", '[checked_calls]\n"src" = 1\n"src/a" = 3\n', (), 1,
     "lower [checked_calls] \"src/a\""),
    ("a module missing from the table is frozen at 0", '[checked_calls]\n"src/a" = 2\n', (), 1, "src: 1 checked"),
    ("a row that reached 0 is deleted (stop at 0)", '[checked_calls]\n"src" = 1\n"src/a" = 2\n"src/b" = 0\n', (), 1,
     "src/b: [checked_calls] row holds 0"),
    ("a module that fell to 0 deletes its row", '[checked_calls]\n"src" = 1\n"src/a" = 2\n"src/b" = 4\n', (), 1,
     "delete [checked_calls] \"src/b\""),
    ("no table at all fails", None, (), 1, "status=failed"),
    ("freeze prints the real counts", None, ("--freeze",), 0, EXACT),
    ("per-unit origins", EXACT, ("--unit", "src/a/x.dats"), 0,
     "src/a/private/x.hats = 2\nsrc/common.hats = 1\n"),
]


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
        with open(os.path.join(root, "src", "checked_int.cats"), "w") as f:
            f.write(CHECKED)
        with open(os.path.join(root, "src", "a", "y.dats"), "w") as f:
            f.write("\n")
        out = subprocess.run([sys.executable, TOOL, "--root", root, "--build-dir", root], capture_output=True,
                             text=True)
        missing_rc, missing_out = out.returncode, out.stdout
    if missing_rc != 1 or "missing_generated_c" not in missing_out:
        failed += 1
        print(f"FAIL a unit without generated C fails: rc={missing_rc}\n{missing_out}")
    print(f"event=c_arith_rules cases={len(CASES) + 1} failed={failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
