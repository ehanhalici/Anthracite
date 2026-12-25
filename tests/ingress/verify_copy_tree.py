"""The copy of a directory with everything below it (FsCopyTree), checked on the disk.

Every case builds its tree under one mkdtemp root and copies it to a path below that root.
usage: verify_copy_tree.py <copy_tree_contracts>
"""
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

DONE = "event=copy_tree status=done"
TOO_LARGE = "event=copy_tree status=failed reason=too_large"
REFUSED = "event=ingress kind=copy_tree status=rejected reason=too_large fallback=not_copied"
FAILED = "event=copy_tree status=failed reason=io_failed"
UNDONE = "event=ingress kind=copy_tree status=rejected reason=io_failed fallback=not_copied"
LEFT = "event=ingress kind=copy_tree status=rejected reason=io_failed fallback=partial_copy_left"
SKIPPED = "event=ingress kind=copy_tree status=skipped reason=symbolic_link path="
BALANCED = "event=copy_tree buf_errors=0"
# The directories a copy may have below each other, its root among them (COPY_TREE_DEPTH).
LEVELS = 16
# The entries one directory may have, "." and ".." among them (COPY_TREE_ENTRIES).
ENTRIES = 65536
# How long a copy may take to make its first file, in seconds. That says nothing of the program: a disk that has a build to
# write back lets a new file wait for half a minute and more.
STARTS_IN = 200


def tree_of(root):
    """Everything below root: each path with its kind, its mode and what it holds."""
    seen = {}
    for path in sorted(Path(root).rglob("*")):
        mode = path.lstat().st_mode
        if path.is_symlink():
            held = os.readlink(path)
        elif path.is_file() and os.access(path, os.R_OK):
            held = path.read_bytes()
        else:
            held = None
        seen[str(path.relative_to(root))] = (mode, held)
    return seen


def copy(exe, src, dst, want):
    res = subprocess.run([exe, str(src), str(dst)], capture_output=True, text=True, timeout=90)
    assert res.returncode == 0, f"exit {res.returncode}: {res.stdout}\n{res.stderr}"
    assert res.stdout.splitlines() == [*want, BALANCED], res.stdout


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
    assert not (root / "taşan kopya").exists()


def links_are_skipped(exe, root):
    """A link of any kind is passed over and told of; everything beside it is copied."""
    outside = root / "dışarı"
    (outside / "alt").mkdir(parents=True)
    (outside / "alt" / "a.md").write_text("a")
    (outside / "dosya.md").write_text("dosya")
    src, dst = root / "bağlı", root / "bağlı kopya"
    (src / "iç").mkdir(parents=True)
    (src / "boş").mkdir()
    links = {
        src / "dosya-bağı": outside / "dosya.md",
        src / "klasör-bağı": outside,
        src / "kopuk-bağ": root / "yok",
        src / "iç" / "döngü": "..",
        src / "iç" / "kendine": "kendine",
    }
    for link, target in links.items():
        link.symlink_to(target)
    files = {f"{i}.md": f"dış {i}" for i in range(40)} | {f"iç/{i}.md": f"iç {i}" for i in range(40)}
    for name, text in files.items():
        (src / name).write_text(text)
    before, outside_before = tree_of(src), tree_of(outside)
    res = subprocess.run([exe, str(src), str(dst)], capture_output=True, text=True, timeout=90)
    lines = res.stdout.splitlines()
    assert lines[-2:] == [DONE, BALANCED], res.stdout
    assert sorted(lines[:-2]) == sorted(f"{SKIPPED}{link}" for link in links), res.stdout
    link_names = {str(link.relative_to(src)) for link in links}
    assert tree_of(dst) == {k: v for k, v in before.items() if k not in link_names}
    assert tree_of(src) == before
    assert tree_of(outside) == outside_before


def too_deep_is_undone(exe, root):
    """The deepest tree there may be is copied; with one more level nothing is left of the copy."""
    src = root / "derin"
    deepest = src.joinpath(*["alt"] * (LEVELS - 1))
    deepest.mkdir(parents=True)
    (deepest / "dip.md").write_text("dip")
    (src / "a.md").write_text("a")
    copy(exe, src, root / "derin kopya", [DONE])
    assert tree_of(root / "derin kopya") == tree_of(src)
    (deepest / "fazla").mkdir()
    before = tree_of(src)
    copy(exe, src, root / "fazla derin", [REFUSED, TOO_LARGE])
    assert not os.path.lexists(root / "fazla derin")
    assert tree_of(src) == before


def what_cannot_be_copied_undoes(exe, root):
    """An unreadable file or directory, or a pipe: nothing is left of the copy."""
    for kind in ("dosya", "klasör", "kanal"):
        src, dst = root / f"okunmaz {kind}", root / f"okunmaz {kind} kopya"
        (src / "iç").mkdir(parents=True)
        for i in range(40):
            (src / f"{i}.md").write_text(str(i))
            (src / "iç" / f"{i}.md").write_text(str(i))
        bad = src / "iç" / "kötü"
        if kind == "dosya":
            bad.write_text("gizli")
            bad.chmod(0)
        elif kind == "klasör":
            bad.mkdir(mode=0)
        else:
            os.mkfifo(bad)
        before = tree_of(src)
        copy(exe, src, dst, [UNDONE, FAILED])
        assert not os.path.lexists(dst), kind
        assert tree_of(src) == before
        if kind != "kanal":
            bad.chmod(0o700)
    src, dst = root / "okunmaz kök", root / "okunmaz kök kopya"
    src.mkdir(mode=0)
    copy(exe, src, dst, [UNDONE, FAILED])
    assert not os.path.lexists(dst)
    src.chmod(0o700)


def what_was_there_stays(exe, root):
    """A target that is already there is not the copy's: nothing of it is touched."""
    src = root / "kaynak"
    src.mkdir()
    (src / "a.md").write_text("yeni")
    held = root / "var olan"
    (held / "alt").mkdir(parents=True)
    (held / "a.md").write_text("eski")
    (held / "alt" / "b.md").write_text("b")
    note = root / "dosya.md"
    note.write_text("not")
    empty = root / "boş hedef"
    empty.mkdir()
    link, broken = root / "hedef-bağı", root / "kopuk-hedef"
    link.symlink_to(held)
    broken.symlink_to(root / "hiç")
    before = tree_of(root)
    for dst in (held, note, empty, link, broken, root / "yok" / "kopya"):
        copy(exe, src, dst, [UNDONE, FAILED])
        assert tree_of(root) == before, dst


def doing(pid):
    """What the process waits for, as the kernel tells it: the disk (state D), or its reader (a call that writes a pipe)."""
    told = {}
    for name in ("stat", "wchan", "syscall"):
        try:
            told[name] = Path(f"/proc/{pid}/{name}").read_text()[:200]
        except OSError as error:
            told[name] = str(error)
    return told


def interrupted(exe, src, dst, meddle):
    """Copies src while its output waits unread, and calls meddle with the copy part made.

    src/iç gets links and files in turn. The lines of the links do not fit a pipe, so the copy
    cannot end before they are read.
    """
    inner = src / "iç"
    inner.mkdir(parents=True)
    for i in range(1500):
        (inner / f"{i}-{'b' * 200}").symlink_to("yok")
        (inner / f"{i}.md").write_text(str(i))
    with subprocess.Popen([exe, str(src), str(dst)], stdout=subprocess.PIPE, text=True) as run:
        end = time.monotonic() + STARTS_IN
        while not any((dst / "iç").glob("*.md")):
            assert run.poll() is None, run.stdout.read()
            assert time.monotonic() < end, f"the copy did not start: {doing(run.pid)}"
            time.sleep(0.01)
        meddle()
        out = run.communicate(timeout=60)[0]
    assert run.returncode == 0, f"exit {run.returncode}: {out}"
    return [line for line in out.splitlines() if not line.startswith(SKIPPED)]


def a_link_put_in_the_copy_is_not_followed(exe, root):
    """Links another program put in the copy go with it; what they name stays."""
    outside = root / "başkasının"
    outside.mkdir()
    (outside / "kalan.md").write_text("kalan")
    src, dst = root / "araya", root / "araya kopya"

    def meddle():
        (dst / "bağ").symlink_to(outside)
        (dst / "iç" / "bağ").symlink_to(outside)
        for note in (src / "iç").glob("*.md"):
            note.chmod(0)

    assert interrupted(exe, src, dst, meddle) == [UNDONE, FAILED, BALANCED]
    assert not os.path.lexists(dst)
    assert (outside / "kalan.md").read_text() == "kalan"


def a_copy_that_stays_is_told(exe, root):
    """A copy that cannot be removed, or whose root another program made a link, is told to stay."""
    src, dst = root / "kalan", root / "kalan kopya"
    assert interrupted(exe, src, dst, lambda: (dst / "iç").chmod(0o500)) == [LEFT, FAILED, BALANCED]
    assert any((dst / "iç").iterdir())
    (dst / "iç").chmod(0o700)

    src, dst, moved = root / "taşınan", root / "taşınan kopya", root / "taşındı"
    outside = root / "başka yer"
    outside.mkdir()
    (outside / "kalan.md").write_text("kalan")

    def meddle():
        dst.rename(moved)
        dst.symlink_to(outside)

    assert interrupted(exe, src, dst, meddle) == [LEFT, FAILED, BALANCED]
    assert dst.is_symlink()
    assert (outside / "kalan.md").read_text() == "kalan"


def main():
    if len(sys.argv) != 2:
        print("usage: verify_copy_tree.py <executable>", file=sys.stderr)
        return 2
    if os.geteuid() == 0:
        print("SKIP root may read and remove what the test locks")
        return 77
    root = Path(tempfile.mkdtemp(prefix="anthracite-copy-tree-"))
    try:
        for case in (longest_names, no_entry_is_passed_over, links_are_skipped,
                     too_deep_is_undone, what_cannot_be_copied_undoes, what_was_there_stays,
                     a_link_put_in_the_copy_is_not_followed, a_copy_that_stays_is_told):
            place = root / case.__name__
            place.mkdir()
            case(sys.argv[1], place)
            print(f"event=copy_tree_contract case={case.__name__} status=ok")
    finally:
        shutil.rmtree(root)
    return 0


if __name__ == "__main__":
    sys.exit(main())
