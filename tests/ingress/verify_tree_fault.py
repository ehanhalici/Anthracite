"""The file tree over a listing that was cut: the selected row and the open directories it leaves out
come back with the listing that shows them again, and are forgotten once a whole one does not.

The runner walks the application over the vault made here (tree_fault_contracts.dats) and prints the
selected row after each step. The faults are those of verify_dir_fault.py, there only while the
runner's switch directory is.
usage: verify_tree_fault.py <tree_fault_contracts>
"""
import os
import platform
import shutil
import sys
import tempfile
from pathlib import Path

from verify_dir_fault import FAULTY, REFUSALS, expect, run

# The steps of the runner and the row selected after each (~1 is printed as -1).
FAULT_STEPS = [
    ("start", -1), ("open_outer", 0), ("open_inner", 1), ("note_in_inner", 2), ("select_inner", 1),
    ("cut", -1), ("cut_again", -1), ("whole", 1), ("inner_still_open", 2),
    ("select_inner_again", 1), ("cut_third", -1), ("select_note_in_cut", 1),
    ("note_stays_selected", 3),
    ("select_inner_last", 1), ("cut_and_removed", -1), ("whole_without_inner", -1),
    ("inner_made_anew", -1), ("inner_is_closed", 3)]
LIMIT_STEPS = [
    ("start", -1), ("open_b", 0), ("crowded", -1), ("whole", 0), ("b_still_open", 1)]


def steps(lines):
    failed = [x for x in lines if x.startswith("event=tree_fault status=failed")]
    assert not failed, failed
    return [x for x in lines if x.startswith("step=")]


def wanted(table):
    return [f"step={name} selected={row}" for name, row in table]


def cut_tree_keeps_its_state(exes, root):
    """The directory's listing breaks off, or it cannot be opened."""
    for i, fault in enumerate([{"answered": 0}, *({"refusal": r} for r in REFUSALS)]):
        vault, switch = root / f"kasa{i}", root / f"arıza{i}"
        (vault / FAULTY / "alt").mkdir(parents=True)
        (vault / FAULTY / "alt" / "not.md").write_text("not")
        expect(steps(run(exes, 0, ["fault", vault, switch], switch=switch, **fault)),
               wanted(FAULT_STEPS))


def full_tree_keeps_its_state(exes, root):
    """The tree has no row left for a directory."""
    vault = root / "kasa"
    vault.mkdir()
    expect(steps(run(exes, 0, ["limit", vault, "-"])), wanted(LIMIT_STEPS))


def main():
    if len(sys.argv) != 2:
        print("usage: verify_tree_fault.py <runner>", file=sys.stderr)
        return 2
    if platform.machine() != "x86_64":
        print("SKIP the registers of the traced process are those of x86-64")
        return 77
    # the runner's settings go to the fixture it makes
    os.environ.pop("ANTHRACITE_CONFIG_DIR", None)
    os.environ.pop("DISPLAY", None)
    root = Path(tempfile.mkdtemp(prefix="anthracite-tree-fault-")).resolve()
    failures = 0
    try:
        for case in (cut_tree_keeps_its_state, full_tree_keeps_its_state):
            place = root / case.__name__
            place.mkdir()
            try:
                case(sys.argv[1:], place)
                print(f"event=tree_fault_contract case={case.__name__} status=ok")
            except AssertionError as e:
                failures += 1
                print(f"event=tree_fault_contract case={case.__name__} status=failed {e}")
    finally:
        shutil.rmtree(root)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
