"""The copy of a directory with everything below it (FsCopyTree), checked on the disk.

Every case builds its tree under one mkdtemp root and copies it to a path below that root.
usage: verify_copy_tree.py <copy_tree_contracts>
"""
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

DONE = "event=copy_tree status=done"
TOO_LARGE = "event=copy_tree status=failed reason=too_large"
REFUSED = "event=ingress kind=copy_tree status=rejected reason=too_large fallback=not_copied"
# The entries one directory may have, "." and ".." among them (COPY_TREE_ENTRIES).
ENTRIES = 65536


def copy(exe, src, dst, want):
    res = subprocess.run([exe, str(src), str(dst)], capture_output=True, text=True, timeout=90)
    assert res.returncode == 0, f"exit {res.returncode}: {res.stdout}\n{res.stderr}"
    assert res.stdout.splitlines() == [*want, "event=copy_tree buf_errors=0"], res.stdout


def longest_names(exe, root):
    """A name of 255 bytes, the longest there is, is copied whole: files, directories, UTF-8."""
    src, dst = root / "uzun", root / "uzun kopya"
    names = ["u" * 255, "v" * 254, "ş" * 127 + "x"]
    src.mkdir()
    for name in names:
        (src / name).write_text(name)
    (src / ("d" * 255)).mkdir()
    (src / ("d" * 255) / ("n" * 255)).write_text("iç")
    copy(exe, src, dst, [DONE])
    assert sorted(p.name for p in dst.iterdir()) == sorted([*names, "d" * 255])
    for name in names:
        assert (dst / name).read_text() == name
    assert (dst / ("d" * 255) / ("n" * 255)).read_text() == "iç"


def no_entry_is_passed_over(exe, root):
    """A directory with every entry it may have is copied; with one more the copy fails."""
    src = root / "dolu"
    src.mkdir()
    for i in range(ENTRIES - 2):
        (src / str(i)).mkdir()
    copy(exe, src, root / "dolu kopya", [DONE])
    assert sum(1 for _ in (root / "dolu kopya").iterdir()) == ENTRIES - 2
    (src / "fazla").mkdir()
    copy(exe, src, root / "taşan kopya", [REFUSED, TOO_LARGE])


def main():
    if len(sys.argv) != 2:
        print("usage: verify_copy_tree.py <executable>", file=sys.stderr)
        return 2
    root = Path(tempfile.mkdtemp(prefix="anthracite-copy-tree-"))
    try:
        for case in (longest_names, no_entry_is_passed_over):
            case(sys.argv[1], root)
            print(f"event=copy_tree_contract case={case.__name__} status=ok")
    finally:
        shutil.rmtree(root)
    return 0


if __name__ == "__main__":
    sys.exit(main())
