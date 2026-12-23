"""The removal of a directory with everything below it (FsRemoveTree), checked on the disk.

Every case builds its tree under one mkdtemp root and removes only a path below that root.
usage: verify_remove_tree.py <remove_tree_contracts>
"""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "support"))
import trace  # tests/support/trace.py

DONE = "event=remove_tree status=done"
FAILED = "event=remove_tree status=failed reason=io_failed"


def remove(exe, root, path, want):
    assert Path(path).parent.is_relative_to(root), f"outside the test root: {path}"
    res = subprocess.run([exe, str(path)], capture_output=True, text=True, timeout=30)
    assert res.returncode == 0, f"exit {res.returncode}: {res.stdout}\n{res.stderr}"
    lines = res.stdout.splitlines()
    assert lines == [want, "event=remove_tree buf_errors=0"], f"{path}: {res.stdout}"


def nested_tree(exe, root):
    """Files, hidden files, empty and deep directories, the longest names."""
    tree = root / "ağaç"
    deep = tree.joinpath(*["alt"] * 40)
    deep.mkdir(parents=True)
    (deep / "dip.md").write_text("dip")
    (tree / "boş").mkdir()
    (tree / ".gizli").write_text("g")
    (tree / "..iki nokta").write_text("n")
    (tree / ("u" * 255)).write_text("uzun")
    (tree / ("v" * 255)).mkdir()
    (tree / ("v" * 255) / "not.md").write_text("n")
    for i in range(300):
        (tree / f"{i}.md").write_text("x")
    remove(exe, root, tree, DONE)
    assert not tree.exists()


def links_are_not_followed(exe, root):
    """A link below the tree goes; what it names stays, whatever its kind."""
    outside = root / "dışarı"
    (outside / "alt").mkdir(parents=True)
    (outside / "alt" / "kalan.md").write_text("kalan")
    (outside / "dosya.md").write_text("dosya")
    tree = root / "bağlı"
    (tree / "iç").mkdir(parents=True)
    (tree / "klasör-bağı").symlink_to(outside, target_is_directory=True)
    (tree / "iç" / "klasör-bağı").symlink_to(outside / "alt", target_is_directory=True)
    (tree / "dosya-bağı").symlink_to(outside / "dosya.md")
    (tree / "kopuk-bağ").symlink_to(root / "yok")
    (tree / "iç" / "döngü").symlink_to("..", target_is_directory=True)
    remove(exe, root, tree, DONE)
    assert not os.path.lexists(tree)
    assert (outside / "alt" / "kalan.md").read_text() == "kalan"
    assert (outside / "dosya.md").read_text() == "dosya"
    assert sorted(p.name for p in outside.iterdir()) == ["alt", "dosya.md"]


def linked_root_is_refused(exe, root):
    """A link given as the tree itself: neither the link nor what it names is touched."""
    target = root / "bağın-hedefi"
    (target / "alt").mkdir(parents=True)
    (target / "alt" / "kalan.md").write_text("kalan")
    link = root / "kök-bağı"
    link.symlink_to(target, target_is_directory=True)
    remove(exe, root, link, FAILED)
    assert link.is_symlink()
    assert (target / "alt" / "kalan.md").read_text() == "kalan"


def swapped_for_a_link(exe, root):
    """Another program puts a link in place of a directory right before the removal opens it, the root
    too: what the link names stays."""
    if not trace.is_supported():
        print("event=remove_tree_contract case=swapped_for_a_link status=skipped reason=not_x86_64")
        return
    outside = root / "başkasının"
    outside.mkdir()
    (outside / "kalan.md").write_text("kalan")
    for name in ("takaslı", "alt"):
        tree, aside = root / "takaslı", root / "kenarda"
        (tree / "alt").mkdir(parents=True)
        (tree / "alt" / "a.md").write_text("a")
        target = tree if name == tree.name else tree / name
        swapped = False

        def visit(regs, entering):
            nonlocal swapped
            if entering and not swapped and regs[trace.ORIG_RAX] == trace.OPENAT:
                if trace.path_at(process.pid, regs[trace.RDI], regs[trace.RSI]) == target:
                    target.rename(aside)
                    target.symlink_to(outside, target_is_directory=True)
                    swapped = True
            return False

        process = trace.start([exe, str(tree)], stdout=subprocess.PIPE, text=True)
        assert trace.follow(process, visit) == 0
        lines = process.stdout.read().splitlines()
        process.stdout.close()
        assert swapped, "the directory was not opened"
        assert lines == [FAILED, "event=remove_tree buf_errors=0"], lines
        assert (outside / "kalan.md").read_text() == "kalan"
        assert target.is_symlink() and aside.is_dir()
        target.unlink()
        shutil.rmtree(aside)
        shutil.rmtree(tree, ignore_errors=True)


def what_stays_is_told(exe, root):
    """An entry that cannot be removed fails the removal, and the rest still goes."""
    outside = root / "hedef"
    outside.mkdir()
    (outside / "kalan.md").write_text("kalan")
    tree = root / "kilitli-ağaç"
    locked = tree / "orta" / "kilitli"
    locked.mkdir(parents=True)
    (locked / "a.md").write_text("a")
    (locked / "bağ").symlink_to(outside, target_is_directory=True)
    (tree / "orta" / "b.md").write_text("b")
    (tree / "serbest").mkdir()
    (tree / "serbest" / "c.md").write_text("c")
    locked.chmod(0o500)
    try:
        remove(exe, root, tree, FAILED)
        assert sorted(p.name for p in locked.iterdir()) == ["a.md", "bağ"]
        assert [p.name for p in tree.iterdir()] == ["orta"]
        assert [p.name for p in (tree / "orta").iterdir()] == ["kilitli"]
        assert (outside / "kalan.md").read_text() == "kalan"
    finally:
        locked.chmod(0o700)
    remove(exe, root, tree, DONE)
    assert not tree.exists()


def unreadable_directories(exe, root):
    """A directory that cannot be listed goes only when it is empty."""
    tree = root / "okunmaz"
    empty, full = tree / "boş", tree / "dolu"
    empty.mkdir(parents=True)
    full.mkdir()
    (full / "a.md").write_text("a")
    empty.chmod(0)
    full.chmod(0)
    try:
        remove(exe, root, tree, FAILED)
        assert [p.name for p in tree.iterdir()] == ["dolu"]
    finally:
        full.chmod(0o700)
    assert (full / "a.md").read_text() == "a"


def no_directory(exe, root):
    """Nothing at the path, or a file there: failed, and the file stays."""
    remove(exe, root, root / "hiç" , FAILED)
    note = root / "not.md"
    note.write_text("not")
    remove(exe, root, note, FAILED)
    assert note.read_text() == "not"


def main():
    if len(sys.argv) != 2:
        print("usage: verify_remove_tree.py <executable>", file=sys.stderr)
        return 2
    if os.geteuid() == 0:
        print("SKIP root may remove what the test locks")
        return 77
    root = Path(tempfile.mkdtemp(prefix="anthracite-remove-tree-"))
    try:
        for case in (nested_tree, links_are_not_followed, linked_root_is_refused, swapped_for_a_link,
                     what_stays_is_told, unreadable_directories, no_directory):
            case(sys.argv[1], root)
            print(f"event=remove_tree_contract case={case.__name__} status=ok")
    finally:
        shutil.rmtree(root)
    return 0


if __name__ == "__main__":
    sys.exit(main())
