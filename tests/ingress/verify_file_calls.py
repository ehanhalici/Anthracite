"""The file calls of os/files.sats, and the lock of os/instance_lock.sats, on real files and on calls that
fail.

The runner makes one call; what is on the disk afterwards is looked at here. For the failures it is traced
(ptrace): a system call on a file below the test's root is cut short, interrupted or refused, as a full
disk, a signal or a broken one would do it. Whatever fails, the file that was there is as it was and
nothing is left beside it. Every case works under one mkdtemp root.
usage: verify_file_calls.py <file_calls_contracts>
"""
import errno
import fcntl
import os
import re
import resource
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "support"))
import trace  # tests/support/trace.py

DONE = "event=file_calls status=done"
FAILED = "event=file_calls status=failed reason=io_failed"
MISSING = "event=file_calls status=failed reason=missing"
BALANCED = "event=file_calls buf_errors=0"
OLD = "eski metin\n"
# The longest path and the longest name the system takes, and the bytes a save's own name has more than the note's.
PATH_BYTES, NAME_BYTES = 4096, 255
TEMP_MORE_BYTES = len(".anthracite-new-0123456789abcdef-000-.tmp")


def beside(name):
    """The file a save of the file of that name writes first (os/beside_names.sats)."""
    h = 14695981039346656037
    for byte in name.encode():
        h = (h ^ byte) * 1099511628211 % 2**64
    return f".anthracite-new-{h:016x}-000-{name}.tmp"


TEMP = beside("not.md")
# The signals in a row after which a call is given up (files_io.dats INTERRUPTIONS_MAX).
INTERRUPTIONS_MAX = 4096
# The directories below each other the removal at exit opens, its own among them; one more goes when it is
# empty (files_selftest.dats WALK_DEPTH).
WALK_DEPTH = 64
NAMES = {trace.READ: "read", trace.WRITE: "write", trace.FSYNC: "fsync", trace.CLOSE: "close",
         trace.OPEN: "open", trace.OPENAT: "open", trace.RENAME: "rename", trace.UNLINK: "unlink", trace.FCNTL: "fcntl"}


def letters(n):
    return bytes(97 + i % 26 for i in range(26)) * (n // 26) + bytes(97 + i for i in range(n % 26))


def lines_of(out):
    lines = out.splitlines()
    assert lines and lines[-1] == BALANCED, out
    return lines[:-1]


def run(exe, *args, **options):
    res = subprocess.run([exe, *map(str, args)], capture_output=True, text=True, timeout=60, **options)
    assert res.returncode == 0, f"exit {res.returncode}: {res.stdout}\n{res.stderr}"
    return lines_of(res.stdout)


class Step:
    """What becomes of one system call: refused with an errno, made and then answered with one (close:
    the descriptor is gone all the same), or made for fewer bytes."""

    def __init__(self, refuse=None, answer=None, bytes=None):
        self.refuse, self.answer, self.bytes = refuse, answer, bytes


def traced(exe, root, args, plan):
    """The runner's lines and the calls it made on files below root, in order. plan(name, nth, path) is
    asked before each: a Step, or None for the call as it is. A descriptor's path is its file's."""
    process = trace.start([exe, *map(str, args)], stdout=subprocess.PIPE, text=True)
    pid, made, counts = process.pid, [], {}
    step = None

    def path_of(name, regs):
        if name == "open":
            return trace.opened_path(pid, regs)
        if name in ("rename", "unlink"):
            return trace.path_argument(pid, regs[trace.RDI])
        try:
            return Path(os.readlink(f"/proc/{pid}/fd/{regs[trace.RDI]}"))
        except OSError:
            return Path()

    def visit(regs, entering):
        nonlocal step
        if not entering:
            now, step = step, None
            number = now and (now.refuse or now.answer)
            if number:
                trace.answer_error(regs, number)
            return bool(number)
        name = NAMES.get(regs[trace.ORIG_RAX])
        if name == "fcntl" and regs[trace.RSI] == fcntl.F_SETFD:
            name = None     # musl's own, after an open with O_CLOEXEC
        path = path_of(name, regs) if name else Path()
        if name is None or not path.is_relative_to(root):
            return False
        counts[name] = counts.get(name, 0) + 1
        made.append((name, path.name))
        step = plan(name, counts[name], path)
        if step and step.refuse:
            trace.skip_call(regs)
        elif step and step.bytes is not None:
            regs[trace.RDX] = min(regs[trace.RDX], step.bytes)
        return bool(step)

    code = trace.follow(process, visit)
    out = process.stdout.read()
    assert code == 0, f"exit {code}: {out}"
    return lines_of(out), made


def at(which, nth, step):
    """The plan that takes step at the nth call named which, and leaves the others as they are."""
    return lambda name, n, path: step if (name, n) == (which, nth) else None


def folder(root):
    return Path(tempfile.mkdtemp(dir=root))


def note_in(place, text=OLD):
    note = place / "not.md"
    note.write_text(text)
    return note


def holds(place, files):
    """The directory holds these files with these bytes, and nothing else."""
    seen = {p.name: p.read_bytes() for p in place.iterdir()}
    want = {n: t if isinstance(t, bytes) else t.encode() for n, t in files.items()}
    assert seen.keys() == want.keys(), sorted(seen)
    for name in want:
        assert seen[name] == want[name], f"{name}: {len(seen[name])} bytes, not {len(want[name])}"


# ---- The save ----------------------------------------------------------------------------------------

def saves(exe, root):
    """Every size, over nothing, over a file, over a leftover of an earlier save."""
    for size in (0, 1, 4095, 4096, 4097, 5_000_003):
        place = folder(root)
        note = place / "not.md"
        assert run(exe, "write", note, size, umask=0o022) == [DONE]
        assert stat.S_IMODE(note.stat().st_mode) == 0o644
        holds(place, {"not.md": letters(size)})
        (place / TEMP).write_bytes(b"x" * (size + 100))
        assert run(exe, "write", note, 7) == [DONE]
        holds(place, {"not.md": letters(7)})
    place = folder(root)
    note = note_in(place)
    assert run(exe, "empty", note) == [DONE]
    holds(place, {"not.md": b""})


def save_order(exe, root):
    """The new bytes are on the disk before they have the name."""
    place = folder(root)
    lines, made = traced(exe, root, ["write", note_in(place), 100], lambda *_: None)
    assert lines == [DONE]
    temp = TEMP
    assert made == [("open", temp), ("write", temp), ("fsync", temp), ("close", temp), ("rename", temp)], made


def save_goes_on(exe, root):
    """A write cut short or interrupted, over and over, and an interrupted fsync: every byte is there."""
    def plan(name, n, path):
        if name == "write":
            return Step(refuse=errno.EINTR) if n % 3 == 0 else Step(bytes=n % 7 + 1)
        return Step(refuse=errno.EINTR) if name == "fsync" and n < 4 else None

    place = folder(root)
    lines, made = traced(exe, root, ["write", note_in(place), 500], plan)
    assert lines == [DONE]
    assert [name for name, _ in made].count("fsync") == 4
    holds(place, {"not.md": letters(500)})


def save_gives_up(exe, root):
    """A call interrupted without an end, and a write that takes nothing: failed, not asked for ever."""
    place = folder(root)
    note = note_in(place)
    for plan in (lambda name, n, path: Step(refuse=errno.EINTR) if name == "write" else None,
                 lambda name, n, path: Step(refuse=errno.EINTR) if name == "fsync" else None):
        lines, made = traced(exe, root, ["write", note, 10], plan)
        assert lines == [FAILED]
        assert len(made) <= INTERRUPTIONS_MAX + 6, len(made)
        holds(place, {"not.md": OLD})
    lines, _ = traced(exe, root, ["write", note, 10], at("write", 1, Step(bytes=0)))
    assert lines == [FAILED]
    holds(place, {"not.md": OLD})


def save_fails_whole(exe, root):
    """Each step of a save refused in turn: the note is as it was and nothing is beside it."""
    place = folder(root)
    note = note_in(place)
    plans = {
        "open": at("open", 1, Step(refuse=errno.EACCES)),
        "write": at("write", 1, Step(refuse=errno.ENOSPC)),
        "fsync": at("fsync", 1, Step(refuse=errno.EIO)),
        "close": at("close", 1, Step(answer=errno.EIO)),
        "rename": at("rename", 1, Step(refuse=errno.EACCES)),
    }
    for name, plan in plans.items():
        lines, made = traced(exe, root, ["write", note, 100], plan)
        assert lines == [FAILED], f"{name}: {lines}"
        assert [n for n, _ in made].count("close") == (0 if name == "open" else 1), f"{name}: {made}"
        assert ("rename", TEMP) not in made or name == "rename", f"{name}: {made}"
        holds(place, {"not.md": OLD})

    def part_then_full(name, n, path):
        return (Step(bytes=30) if n == 1 else Step(refuse=errno.ENOSPC)) if name == "write" else None

    lines, _ = traced(exe, root, ["write", note, 100], part_then_full)
    assert lines == [FAILED]
    holds(place, {"not.md": OLD})


def full_disk(exe, root):
    """The kernel's own answers: a device that is always full, and a file that may not grow further."""
    place = folder(root)
    note = note_in(place)
    (place / TEMP).symlink_to("/dev/full")
    assert run(exe, "write", note, 100) == [FAILED]
    holds(place, {"not.md": OLD})

    def limited():
        signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
        resource.setrlimit(resource.RLIMIT_FSIZE, (5000, 5000))

    options = dict(preexec_fn=limited, restore_signals=False)
    assert run(exe, "write", note, 9000, **options) == [FAILED]
    holds(place, {"not.md": OLD})
    big = place / "büyük"
    big.write_bytes(letters(9000))
    assert run(exe, "copy", big, place / "kopya", **options) == [FAILED]
    holds(place, {"not.md": OLD, "büyük": letters(9000)})


def no_way_to_save(exe, root):
    """A directory that takes no file, one that is not there, and a directory where the note should be."""
    place = folder(root)
    note = note_in(place)
    place.chmod(0o500)
    try:
        assert run(exe, "write", note, 10) == [FAILED]
        assert run(exe, "empty", note) == [FAILED]
        holds(place, {"not.md": OLD})
    finally:
        place.chmod(0o700)
    assert run(exe, "write", place / "yok" / "not.md", 10) == [FAILED]
    (place / "klasör").mkdir()
    assert run(exe, "write", place / "klasör", 10) == [FAILED]
    assert sorted(p.name for p in place.iterdir()) == ["klasör", "not.md"]


def longest_path(exe, root):
    """The longest name there is; the longest path a save has room beside, and one byte more: nothing is made."""
    place = folder(root)
    note = place / ("n" * NAME_BYTES)
    assert run(exe, "write", note, 10) == [DONE]
    holds(place, {note.name: letters(10)})
    room = PATH_BYTES - 1 - TEMP_MORE_BYTES
    while room - len(bytes(place)) - 1 > 200:
        place = place / ("d" * 100)
    place.mkdir(parents=True)
    note = place / ("n" * (room - len(bytes(place)) - 1))
    assert len(bytes(note)) == room
    assert run(exe, "write", note, 10) == [DONE]
    holds(place, {note.name: letters(10)})
    assert run(exe, "write", note.with_name(note.name + "n"), 10) == [FAILED]
    holds(place, {note.name: letters(10)})


# ---- The reads ---------------------------------------------------------------------------------------

def reads(exe, root):
    """A whole file and the head of one; an interrupted read is asked again, a short or failed one told."""
    place = folder(root)
    note = place / "not.md"
    note.write_bytes(letters(5000))
    read = lambda n: [f"{DONE} bytes={n}"]
    assert run(exe, "read", note) == read(5000)
    assert run(exe, "head", note, 16) == read(16)
    assert run(exe, "head", note, 9000) == read(5000)
    assert run(exe, "head", note, 0) == read(0)
    (place / "boş").write_bytes(b"")
    assert run(exe, "read", place / "boş") == read(0)
    assert run(exe, "read", place / "yok") == [MISSING]
    assert run(exe, "head", place / "yok", 16) == [MISSING]
    # a directory opens and does not read
    assert run(exe, "head", place, 16) == [FAILED]
    lines, made = traced(exe, root, ["read", note], at("read", 1, Step(refuse=errno.EINTR)))
    assert lines == read(5000) and made.count(("read", "not.md")) == 2, made
    for step in (Step(refuse=errno.EIO), Step(bytes=4999)):
        lines, made = traced(exe, root, ["read", note], at("read", 1, step))
        assert lines == [FAILED] and made.count(("close", "not.md")) == 1, made
    sparse = place / "seyrek"
    with open(sparse, "wb") as f:
        f.truncate(1 << 31)
    assert run(exe, "read", sparse) == [MISSING]
    assert run(exe, "head", sparse, 16) == read(16)


# ---- The copy ---------------------------------------------------------------------------------------

def copies(exe, root):
    """Every size, and the mode: the permissions alone, and the owner may read and write the copy."""
    place = folder(root)
    src, dst = place / "a", place / "b"
    for size in (0, 1, 4095, 4096, 4097, 3_000_001):
        src.write_bytes(letters(size))
        assert run(exe, "copy", src, dst, umask=0) == [DONE]
        holds(place, {"a": letters(size), "b": letters(size)})
        dst.unlink()
    for mode, want in ((0o644, 0o644), (0o400, 0o600), (0o755, 0o755), (0o4751, 0o751), (0o666, 0o666)):
        src.chmod(mode)
        assert run(exe, "copy", src, dst, umask=0) == [DONE]
        assert stat.S_IMODE(dst.stat().st_mode) == want, oct(mode)
        dst.unlink()


def copy_goes_on(exe, root):
    """Reads and writes cut short or interrupted, over and over: the copy is whole."""
    def plan(name, n, path):
        if name in ("read", "write"):
            return Step(refuse=errno.EINTR) if n % 3 == 0 else Step(bytes=n % 5 * 100 + 1)
        return Step(refuse=errno.EINTR) if name == "fsync" and n < 4 else None

    place = folder(root)
    (place / "a").write_bytes(letters(9000))
    lines, _ = traced(exe, root, ["copy", place / "a", place / "b"], plan)
    assert lines == [DONE]
    holds(place, {"a": letters(9000), "b": letters(9000)})


def copy_fails_whole(exe, root):
    """Each step refused in turn: nothing is at the destination, and every descriptor is closed."""
    place = folder(root)
    (place / "a").write_bytes(letters(9000))
    plans = {
        "open the source": (0, at("open", 1, Step(refuse=errno.EACCES))),
        "open the copy": (1, at("open", 2, Step(refuse=errno.ENOSPC))),
        "read": (2, at("read", 2, Step(refuse=errno.EIO))),
        "write": (2, at("write", 2, Step(refuse=errno.ENOSPC))),
        "fsync": (2, at("fsync", 1, Step(refuse=errno.EIO))),
        "close": (2, lambda name, n, path: Step(answer=errno.EIO) if name == "close" and path.name == "b" else None),
    }
    for what, (opened, plan) in plans.items():
        lines, made = traced(exe, root, ["copy", place / "a", place / "b"], plan)
        assert lines == [FAILED], f"{what}: {lines}"
        assert [n for n, _ in made].count("close") == opened, f"{what}: {made}"
        holds(place, {"a": letters(9000)})


def copy_takes_regular_files(exe, root):
    """A link, a pipe, a directory, nothing, a file without the right to read: not copied. Something at the
    destination stays what it is."""
    place = folder(root)
    (place / "a").write_text("a")
    (place / "bağ").symlink_to("a")
    os.mkfifo(place / "kanal")
    (place / "klasör").mkdir()
    (place / "gizli").write_text("gizli")
    (place / "gizli").chmod(0)
    for name in ("bağ", "kanal", "klasör", "yok", "gizli"):
        assert run(exe, "copy", place / name, place / "b") == [FAILED], name
        assert not os.path.lexists(place / "b"), name
    (place / "gizli").chmod(0o600)
    (place / "var").write_text("var")
    (place / "kopuk").symlink_to("yok")
    for name in ("var", "kopuk", "klasör"):
        assert run(exe, "copy", place / "a", place / name) == [FAILED], name
    assert (place / "var").read_text() == "var" and not (place / "yok").exists()


# ---- Directories and paths --------------------------------------------------------------------------

def listing(lines):
    """The entries told, without the two dot names, and the last line."""
    return sorted(line for line in lines[:-1] if line not in ("sub=.", "sub=..")), lines[-1]


def lists(exe, root):
    """What the listing says an entry is: a link is never a directory there."""
    place = folder(root)
    names = ["n" * 255, "ş" * 127, "düz", ".gizli"]
    for name in names:
        (place / name).write_text("")
    (place / "alt").mkdir()
    (place / "bağ").symlink_to("alt")
    os.mkfifo(place / "kanal")
    want = sorted([f"file={n}" for n in [*names, "bağ", "kanal"]] + ["sub=alt"])
    assert listing(run(exe, "list", place)) == (want, DONE)
    assert listing(run(exe, "list", folder(root))) == ([], DONE)
    for absent in (place / "yok", place / "düz", place / "düz" / "yok"):
        assert run(exe, "list", absent) == ["event=file_calls status=absent"]
    place.chmod(0)
    try:
        assert run(exe, "list", place) == ["event=file_calls status=refused reason=io_failed"]
    finally:
        place.chmod(0o700)


def lists_without_kinds(exe, root):
    """A file system that reports no kinds (d_type 0): every entry is told as unknown."""
    place = folder(root)
    (place / "düz").write_text("")
    (place / "alt").mkdir()
    process = trace.start([exe, "list", str(place)], stdout=subprocess.PIPE, text=True)

    def visit(regs, entering):
        if not entering and regs[trace.ORIG_RAX] == trace.GETDENTS64:
            with open(f"/proc/{process.pid}/mem", "r+b", 0) as memory:
                offset, end = regs[trace.RSI], regs[trace.RSI] + regs[trace.RAX]
                while offset < end:
                    # struct linux_dirent64: d_ino, d_off, d_reclen (2 bytes at 16), d_type (at 18)
                    memory.seek(offset + 16)
                    length = int.from_bytes(memory.read(2), "little")
                    memory.seek(offset + 18)
                    memory.write(b"\0")
                    offset += length
        return False

    assert trace.follow(process, visit) == 0
    lines = lines_of(process.stdout.read())
    assert sorted(lines) == sorted(["unknown=.", "unknown=..", "unknown=alt", "unknown=düz", DONE]), lines


def working_directory(exe, root):
    """The path in a room that just holds it, in one byte less, and of a directory that is gone."""
    place = folder(root).resolve()
    told, size = f"{DONE} path={place}", len(bytes(place)) + 1
    refused = ["event=file_calls status=failed"]
    assert run(exe, "cwd", 4096, cwd=place) == [told]
    assert run(exe, "cwd", size, cwd=place) == [told]
    for room in (size - 1, 1, 0):
        assert run(exe, "cwd", room, cwd=place) == refused, room
    assert run(exe, "cwd", 4096, cwd=place, preexec_fn=lambda: os.rmdir(place)) == refused


# ---- The directory of a self test -------------------------------------------------------------------

def fixtures(exe, root, fill, **variables):
    """The runner makes two directories; fill(first) puts something in the first before it ends. What it
    told, by name. The directories that are left are the caller's to remove."""
    place = folder(root)
    env = {k: v for k, v in os.environ.items()
           if k not in ("ANTHRACITE_CONFIG_DIR", "ANTHRACITE_KEEP_SELFTEST_DIR")}
    process = subprocess.Popen([exe, "fixture", str(place / "told"), str(place / "ready")], text=True,
                               stdout=subprocess.PIPE, env=dict(env, **variables))
    end = time.monotonic() + 60
    while not (place / "told").exists():
        assert process.poll() is None and time.monotonic() < end, "no directory was told"
        time.sleep(0.005)
    fill(Path((place / "told").read_text()))
    (place / "ready").touch()
    out, _ = process.communicate(timeout=60)
    lines = lines_of(out)
    assert process.returncode == 0 and DONE in lines and lines[-1] == "ready=true", out
    told = dict(line.split("=", 1) for line in lines if line != DONE)
    for name in ("first", "second"):
        assert re.fullmatch(r"/tmp/anthracite-selftest-[A-Za-z0-9]{6}", told[name]), told
    assert told["opened"] == "true" and told["first"] != told["second"]
    return Path(told["first"]), Path(told["second"]), told["config"]


def fixture_is_removed(exe, root):
    """The first directory goes with everything in it, and nothing outside it: a link goes itself. The
    configuration of the process is there, unless one is named already."""
    outside = folder(root)
    (outside / "not.md").write_text("not")

    def fill(first):
        assert stat.S_IMODE(first.stat().st_mode) == 0o700 and not any(first.iterdir())
        deep = first
        for i in range(60):
            deep = deep / f"alt{i}"
            deep.mkdir()
            (deep / ".gizli").write_text("x")
        for i in range(300):
            (first / f"dosya{i}").write_text("x")
        (first / ("n" * 255)).write_text("x")
        (first / "bağ").symlink_to(outside)
        (first / "alt0" / "bağ").symlink_to(outside / "not.md")
        (first / "kopuk").symlink_to("yok")
        os.mkfifo(first / "kanal")

    first, second, config = fixtures(exe, root, fill)
    assert not os.path.lexists(first), "the directory outlived its process"
    assert config == str(first)
    second.rmdir()  # the exit removes the first one alone
    holds(outside, {"not.md": b"not"})
    first, second, config = fixtures(exe, root, lambda first: None, ANTHRACITE_CONFIG_DIR=str(outside),
                                     ANTHRACITE_KEEP_SELFTEST_DIR="")
    assert not os.path.lexists(first) and config == str(outside)
    second.rmdir()
    holds(outside, {"not.md": b"not"})


def fixture_is_kept(exe, root):
    """The user's word for it (ANTHRACITE_KEEP_SELFTEST_DIR), and what cannot be removed: a directory that
    does not open, one that lies too deep, a directory that another one took the place of."""
    first, second, _ = fixtures(exe, root, lambda first: (first / "a").write_text("x"),
                                ANTHRACITE_KEEP_SELFTEST_DIR="1")
    assert (first / "a").read_text() == "x"
    shutil.rmtree(first)
    second.rmdir()

    def close_one(first):
        (first / "a").write_text("x")
        (first / "kapalı").mkdir()
        (first / "kapalı" / "b").write_text("x")
        (first / "kapalı").chmod(0)

    first, second, _ = fixtures(exe, root, close_one)
    assert [p.name for p in first.iterdir()] == ["kapalı"]
    (first / "kapalı").chmod(0o700)
    shutil.rmtree(first)
    second.rmdir()

    for depth in (WALK_DEPTH, WALK_DEPTH + 1):
        first, second, _ = fixtures(exe, root, lambda first: (first / "/".join(["d"] * depth)).mkdir(parents=True))
        assert os.path.lexists(first) == (depth > WALK_DEPTH), depth
        shutil.rmtree(first, ignore_errors=True)
        second.rmdir()

    outside = folder(root)
    (outside / "not.md").write_text("not")

    def replace(first):
        first.rmdir()
        first.symlink_to(outside)

    first, second, _ = fixtures(exe, root, replace)
    holds(outside, {"not.md": b"not"})
    first.unlink()
    second.rmdir()


# ---- The lock ---------------------------------------------------------------------------------------

def lock_holder(exe, place):
    """A runner that has asked for the lock twice and waits for the file ready."""
    process = subprocess.Popen([exe, "lock", str(place / "kilit"), str(place / "told"), str(place / "ready")],
                               text=True, stdout=subprocess.PIPE)
    end = time.monotonic() + 60
    while not (place / "told").exists():
        assert process.poll() is None and time.monotonic() < end, "the lock was not answered"
        time.sleep(0.005)
    return process


def asked_once(exe, place):
    """What another process is told of the lock, all three times it asks."""
    (place / "da").touch()
    lines = run(exe, "lock", place / "kilit", place / "told2", place / "da")
    assert lines[2:4] == [DONE, "ready=true"] and lines[0] == lines[4], lines
    return lines[0]


def lock_is_held(exe, root):
    """One process has the lock, names itself in the file and is told so when it asks again, which opens and
    closes the file; another one is refused still. The lock ends with its holder, however that ends."""
    place = folder(root)
    lock = place / "kilit"
    lock.write_text("1234567890123456789\nkalan\n")
    with lock_holder(exe, place) as holder:
        assert lock.read_text() == f"{holder.pid}\n"
        with open(lock, "r+b") as file:
            try:
                fcntl.lockf(file, fcntl.LOCK_EX | fcntl.LOCK_NB)
                raise AssertionError("the lock is free")
            except OSError as refused:
                assert refused.errno == errno.EAGAIN, refused
        assert asked_once(exe, place) == f"lock=busy pid={holder.pid}"
        assert lock.read_text() == f"{holder.pid}\n"
        (place / "ready").touch()
        out, _ = holder.communicate(timeout=60)
        assert lines_of(out) == ["lock=taken", f"lock=busy pid={holder.pid}", DONE, "ready=true", "lock=taken"]
    (place / "told").unlink()
    (place / "ready").unlink()
    with lock_holder(exe, place) as holder:
        assert asked_once(exe, place) == f"lock=busy pid={holder.pid}"
        holder.kill()
        holder.wait()
    assert asked_once(exe, place) == "lock=taken", "the lock outlived its holder"
    new = folder(root)
    assert asked_once(exe, new) == "lock=taken"
    assert stat.S_IMODE((new / "kilit").stat().st_mode) == 0o644 & ~os.umask(os.umask(0o22))


def lock_names_its_holder(exe, root):
    """The pid is what the file starts with; a file that names no process names 0."""
    place = folder(root)
    with open(place / "kilit", "w+b", 0) as lock:
        fcntl.lockf(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        for text, pid in ((b"424242\n", 424242), (b"7", 7), (b"0012\n", 12), (b"12abc", 12), (b"4194304\n", 4194304),
                          (b"", 0), (b"abc\n", 0), (b"0\n", 0), (b"-5\n", 0), (b"\xff\xfe", 0), (b"5" * 40, 0),
                          (b"99999999999\n", 0)):
            os.ftruncate(lock.fileno(), 0)
            os.pwrite(lock.fileno(), text, 0)
            # the file is not read here: its close would give the lock of this process back
            assert asked_once(exe, place) == f"lock=busy pid={pid}", text
            assert os.pread(lock.fileno(), 64, 0) == text


def lock_answers(exe, root):
    """What the system says no with: another holder, or no lock at all. A holder that cannot name itself holds
    the lock all the same, and the close of the file asked with in vain does not give it back."""
    place = folder(root)
    lock = place / "kilit"
    (place / "ready").touch()
    args = ["lock", lock, place / "told", place / "ready"]
    ends = [DONE, "ready=true"]
    lock.write_text("77\n")
    for refused, answer in ((errno.EACCES, "lock=busy pid=77"), (errno.EAGAIN, "lock=busy pid=77"),
                            (errno.ENOLCK, "lock=none"), (errno.EINVAL, "lock=none")):
        always = lambda name, n, path: Step(refuse=refused) if name == "fcntl" else None
        lines, made = traced(exe, root, args, always)
        assert lines == [answer, answer, *ends, answer], lines
        assert lock.read_text() == "77\n"
        calls = [n for n, p in made if p == "kilit"]
        assert calls.count("open") == calls.count("close") == 3, made
    taken = ["open", "fcntl", "write"]
    lines, made = traced(exe, root, args, at("write", 1, Step(refuse=errno.ENOSPC)))
    assert lines[0] == lines[4] == "lock=taken" and lines[1].startswith("lock=busy pid="), lines
    assert [n for n, p in made if p == "kilit"] == [*taken, "open", "fcntl", "read", "close", "close", *taken, "close"], made
    lines, _ = traced(exe, root, args, lambda name, n, path: Step(refuse=errno.EACCES)
                      if name == "open" and path == lock else None)
    assert lines == ["lock=none", "lock=none", *ends, "lock=none"], lines
    for nowhere in (place, place / "yok" / "kilit"):
        assert run(exe, "lock", nowhere, place / "told", place / "ready")[0] == "lock=none", nowhere


CASES = (saves, save_order, save_goes_on, save_gives_up, save_fails_whole, full_disk, no_way_to_save,
         longest_path, reads, copies, copy_goes_on, copy_fails_whole, copy_takes_regular_files, lists,
         lists_without_kinds, working_directory, fixture_is_removed, fixture_is_kept, lock_is_held,
         lock_names_its_holder, lock_answers)


def main():
    if len(sys.argv) < 2:
        print("usage: verify_file_calls.py <executable> [case...]", file=sys.stderr)
        return 2
    if os.geteuid() == 0 or not trace.is_supported():
        print("SKIP needs x86-64 Linux ptrace and a user that is not root")
        return 77
    exe = os.path.abspath(sys.argv[1])  # a case runs it in another directory
    root = Path(tempfile.mkdtemp(prefix="anthracite-file-calls-"))
    try:
        for case in CASES:
            if len(sys.argv) == 2 or case.__name__ in sys.argv[2:]:
                case(exe, root)
                print(f"event=file_calls_contract case={case.__name__} status=ok", flush=True)
    finally:
        shutil.rmtree(root)
    return 0


if __name__ == "__main__":
    sys.exit(main())
