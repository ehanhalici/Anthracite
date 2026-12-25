"""The file calls only Linux has: creation times, their record in an extended attribute, renames that
exchange or refuse to replace, and the names of the unsaved copies.

The names are worked out here a second time from their definition (32-bit FNV-1a of the whole path, then
its last part, cut where the name would be too long). Nothing below /dev/shm/anthracite is opened, written or removed.
usage: verify_linux_files.py <linux_files_contracts>
"""
import errno
import os
import random
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

FOLDER = b"/dev/shm/anthracite/"
ATTRIBUTE = "user.anthracite.created"
NAME = 241          # of the name of a note, so that ".base" fits behind it
UNTOUCHED = "seconds=-7 nanoseconds=7"
ARGUMENTS = 60      # a command line is read up to its 63rd word and its 8191st byte
ROOM = 7000


def run(exe, *args):
    res = subprocess.run([exe, *args], capture_output=True, timeout=30)
    assert res.returncode == 0, (res.returncode, res.stdout, res.stderr)
    lines = res.stdout.split(b"\n")
    assert lines[-2:] == [b"event=linux_files buf_errors=0", b""], lines
    return lines[:-2]


def text(exe, *args):
    (line,) = run(exe, *args)
    return line.decode()


def copy_of(path):
    digest = 2166136261
    for byte in path:
        digest = (digest ^ byte) * 16777619 % 2**32
    name = path.rsplit(b"/", 1)[-1]
    if len(name) > NAME:        # whole characters
        end = NAME
        while end and name[end] & 0xC0 == 0x80:
            end -= 1
        name = name[:end]
    return FOLDER + b"%08x_" % digest + name if path else b""


def paths():
    """Some hundreds of paths: the plain ones, the edges of the longest name, bytes of every value."""
    yield from (b"x", b"/", b"//", b"a/", b"/a", b"a/b", b"./a", b"not.md", "/ev/Günlük/şu iş.md".encode(), b"/a b/c%sd%n.md")
    yield from (b"/n/" + b"k" * size for size in (*range(238, 245), 255, 510, 1500))
    yield from (b"/n/" + b"k" * shift + "ş".encode() * 130 for shift in (0, 1))
    yield b"/n/" + b"\x9f" * 300
    yield from (b"/" + bytes([value]) + b"/" + bytes([value, value]) for value in range(1, 256) if value != 10)
    pick = random.Random(20261224)
    letters = [bytes([v]) for v in range(1, 256) if v != 10] + [b"/"] * 24
    for _ in range(400):
        yield b"".join(pick.choices(letters, k=pick.randrange(1, 200)))


def batches(all_paths):
    batch, size = [], 0
    for path in all_paths:
        if batch and (len(batch) == ARGUMENTS or size + len(path) + 1 > ROOM):
            yield batch
            batch, size = [], 0
        batch.append(path)
        size += len(path) + 1
    yield batch


def names(exe, _):
    count = 0
    for batch in batches(paths()):
        lines = run(exe, b"names", *batch)
        assert lines == [b"copy=" + copy_of(p) + b" length=0" for p in batch], (batch, lines)
        count += len(batch)
    assert run(exe, b"names", b"") == [b"copy= length=0"]
    assert run(exe, b"names", b"/a\nb/c\nd") == (b"copy=" + copy_of(b"/a\nb/c\nd") + b" length=0").split(b"\n")
    assert count > 600, count


def folder_made(exe, _):
    """Asking for a copy's path makes the folder of the copies and no file in it."""
    path = b"/anthracite-linux-files-contracts/no such note.md"
    assert run(exe, b"folder", path) == [b"copy=" + copy_of(path) + b" length=0"]
    assert os.path.isdir(FOLDER)
    assert not os.path.lexists(copy_of(path))


def births(exe, root):
    note = root / "not.md"
    note.write_text("x")
    told = subprocess.run(["stat", "-c", "%.9W", note], capture_output=True, text=True, check=True).stdout.strip()
    seconds, nanoseconds = told.split(".")
    expected = f"birth known=true seconds={seconds} nanoseconds={int(nanoseconds)}"
    assert int(seconds) > 0, f"{root} keeps no creation times"
    assert text(exe, "birth", note) == expected
    link = root / "bağ"
    link.symlink_to(note)
    assert text(exe, "birth", link) == expected, "a link is followed"
    for none in (root / "yok.md", root / "not.md" / "alt", "", "/proc/self/status"):
        assert text(exe, "birth", none) == f"birth known=false {UNTOUCHED}", none


def records(exe, root):
    note = root / "not.md"
    note.write_text("x")
    assert text(exe, "kept", note) == f"kept not_kept {UNTOUCHED}"
    assert text(exe, "keep", note) == "keep done"
    assert os.getxattr(note, ATTRIBUTE) == struct.pack("ll", -86401, 999999999)
    assert text(exe, "kept", note) == "kept kept seconds=-86401 nanoseconds=999999999"
    for seconds, nanoseconds in ((0, 0), (1766540000, 1), (-2**63, 0), (2**63 - 1, 999999999)):
        os.setxattr(note, ATTRIBUTE, struct.pack("ll", seconds, nanoseconds))
        assert text(exe, "kept", note) == f"kept kept seconds={seconds} nanoseconds={nanoseconds}"
    broken = [b"", b"1", b"7" * 8, b"7" * 15, bytes(17), bytes(24), bytes(4096 - 200)]
    broken += [struct.pack("ll", 5, n) for n in (-1, 1000000000, 2**32, 2**32 + 5, -2**63, 2**63 - 1)]
    for record in broken:
        os.setxattr(note, ATTRIBUTE, record)
        assert text(exe, "kept", note) == f"kept no_time_record {UNTOUCHED}", record[:20]
    assert text(exe, "keep", note) == "keep done", "a broken record is replaced"
    for none in (root / "yok.md", "/proc/self/status", ""):
        assert text(exe, "kept", none) == f"kept not_kept {UNTOUCHED}", none
        assert text(exe, "keep", none) == "keep failed reason=io_failed", none
    if os.geteuid() != 0:
        note.chmod(0o400)
        assert text(exe, "keep", note) == "keep failed reason=io_failed"


def renames(exe, root):
    a, b, c = root / "a", root / "b", root / "c"
    a.write_text("A")
    b.write_text("B")
    assert text(exe, "swap", a, b) == "swap done"
    assert (a.read_text(), b.read_text()) == ("B", "A")
    assert text(exe, "swap", a, c) == "swap failed reason=io_failed"
    assert text(exe, "swap", c, a) == "swap failed reason=io_failed"
    assert (a.read_text(), c.exists()) == ("B", False)
    assert text(exe, "new", a, b) == "new failed reason=io_failed"
    assert (a.read_text(), b.read_text()) == ("B", "A")
    assert text(exe, "new", a, c) == "new done"
    assert (a.exists(), c.read_text()) == (False, "B")
    assert text(exe, "new", a, root / "d") == "new failed reason=io_failed"


def main():
    if len(sys.argv) != 2:
        print("usage: verify_linux_files.py <executable>", file=sys.stderr)
        return 2
    exe = os.path.abspath(sys.argv[1])
    # beside the build: the file system of a temporary directory need not keep attributes
    root = Path(tempfile.mkdtemp(prefix="linux-files-", dir=os.path.dirname(exe)))
    try:
        probe = root / "probe"
        probe.write_text("")
        try:
            os.setxattr(probe, ATTRIBUTE, b"1")
        except OSError as e:
            if e.errno != errno.ENOTSUP:
                raise
            print(f"SKIP: {root} keeps no user attributes")
            return 77
        for case in (names, folder_made, births, records, renames):
            below = root / case.__name__
            below.mkdir()
            case(exe, below)
            print(f"event=linux_files_contracts case={case.__name__} status=ok")
    finally:
        shutil.rmtree(root)
    return 0


if __name__ == "__main__":
    sys.exit(main())
