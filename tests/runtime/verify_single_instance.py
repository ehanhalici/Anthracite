"""Single-instance lock verification for the Anthracite executable.

headless: the lock without a window (no display is asked). live: two windows at once, on the display of
DISPLAY; without one the test is skipped (exit 77). What a failed run knew (the output of the processes,
the lock files, /proc/locks, the load) is written to a file of its own in the diagnostics directory.
usage: verify_single_instance.py headless|live <executable> <diagnostics directory>
"""
import errno
import fcntl
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "support"))
import trace  # tests/support/trace.py

# Not a time to expect, only the end of a wait for a process that hangs: on a busy machine a start takes
# many times as long as on an idle one. The test's own limit (cmake) is above the sum of them.
PATIENCE_SECONDS = 60
BLOCKED = "event=single_instance status=blocked reason=already_running"
NO_DISPLAY = "event=display_error status=failed error=cannot_open_display"
NO_LOCK = "event=single_instance status=unavailable reason=io_failed fallback=run_without_lock"
SKIPPED = 77


class Session:
    """The processes of one run, their output kept in files: a pipe nobody reads could fill up and stop
    its writer, and what a process wrote is still there when the test fails."""

    def __init__(self, exe, root):
        self.exe, self.root, self.outputs = exe, root, []
        self.config = root / "cfg"
        self.config.mkdir()
        self.lock_path = self.config / "instance.lock"

    def start(self, name, args, env, launch=subprocess.Popen):
        output = self.root / f"{len(self.outputs)}-{name}.txt"
        self.outputs.append(output)
        with open(output, "wb") as out:
            return launch([self.exe, *args], stdout=out, stderr=subprocess.STDOUT, env=env), output

    def probe(self, name, args, env):
        """The exit code and the output of a process that ends by itself."""
        process, output = self.start(name, args, env)
        try:
            code = process.wait(PATIENCE_SECONDS)
        finally:
            process.kill()
            process.wait()
        return code, text_of(output)

    def report(self, failure):
        """What the failed run knew, as one text."""
        parts = [f"failure: {failure}", f"load: {text_of('/proc/loadavg')}"]
        parts += [f"--- output {p.name}\n{text_of(p)}" for p in self.outputs]
        parts += [f"--- {p} (inode {p.stat().st_ino})\n{text_of(p)}"
                  for p in self.root.rglob("instance.lock") if p.is_file()]
        parts.append(f"--- /proc/locks\n{text_of('/proc/locks')}")
        return "\n".join(parts) + "\n"


def text_of(path):
    return Path(path).read_text(errors="replace")


class HeldLock:
    """The instance lock, held by this test as another instance would, with pid as what the file tells."""

    def __init__(self, path, pid):
        self.path, self.pid = path, pid

    def __enter__(self):
        self.fd = os.open(self.path, os.O_CREAT | os.O_RDWR, 0o644)
        fcntl.lockf(self.fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        self.tell(self.pid)
        return self

    def tell(self, pid):
        os.ftruncate(self.fd, 0)
        os.pwrite(self.fd, f"{pid}\n".encode(), 0)

    def __exit__(self, *_):
        fcntl.lockf(self.fd, fcntl.LOCK_UN)
        os.close(self.fd)


def expect_blocked(code, output, pid):
    assert code == 1, f"expected exit 1, got {code}"
    assert BLOCKED in output, "missing single_instance blocked log"
    assert f"pid={pid} " in output, f"expected pid={pid}"
    assert "event=display_error" not in output, "must block before opening display"


def held_lock_blocks(session, env):
    """A held lock blocks both a normal launch and a selftest sharing ANTHRACITE_CONFIG_DIR."""
    with HeldLock(session.lock_path, 424242):
        expect_blocked(*session.probe("app", [], env), 424242)
        expect_blocked(*session.probe("selftest", ["--selftest"], env), 424242)


def late_pid_is_told(session, env):
    """A holder that has the lock and not yet written its pid: the file names the holder before it. The
    second instance waits and asks again; it is stopped just as that wait begins, and the new pid is
    written then."""
    if not trace.is_supported(session.exe):
        print("event=single_instance_contracts case=late_pid status=skipped reason=not_x86_64")
        return
    asked = []
    with HeldLock(session.lock_path, 111111) as lock:
        def visit(regs, entering):
            number = regs[trace.ORIG_RAX]
            if entering and number == trace.FCNTL and regs[trace.RSI] == fcntl.F_OFD_SETLK:
                asked.append("lock")
            elif entering and number in (trace.NANOSLEEP, trace.CLOCK_NANOSLEEP):
                asked.append("wait")
                lock.tell(424242)
            return False

        process, output = session.start("late-pid", [], env, launch=trace.start)
        code = trace.follow(process, visit)
        assert asked == ["lock", "wait", "lock"], f"the second instance did {asked}"
        expect_blocked(code, text_of(output), 424242)


def stale_file_does_not_block(session, env):
    """The lock file a crash left behind does not block the next launch: it goes on to the display."""
    assert session.lock_path.exists()
    code, output = session.probe("after", [], env)
    assert code == 1 and NO_DISPLAY in output, "expected lock acquisition to proceed to display check"


def no_lock_is_told(session, env):
    """Without a lock the session still starts, and says why it has none: no configuration directory can
    be made below a regular file, and a directory cannot be opened as a lock file."""
    blocker = session.root / "dosya"
    blocker.write_text("")
    taken = session.root / "taken"
    (taken / "instance.lock").mkdir(parents=True)
    for config in (blocker / "cfg", taken):
        free = dict(env, HOME=str(session.root), ANTHRACITE_CONFIG_DIR=str(config))
        code, output = session.probe("no-lock", [], free)
        lines = output.splitlines()
        assert code == 1
        assert lines.count(NO_LOCK) == 1, "missing unavailable log"
        assert NO_DISPLAY in lines[lines.index(NO_LOCK):], "expected the session to go on without the lock"


def headless(session):
    env = dict(os.environ, DISPLAY="", WAYLAND_DISPLAY="", ANTHRACITE_CONFIG_DIR=str(session.config))
    for case in (held_lock_blocks, late_pid_is_told, stale_file_does_not_block, no_lock_is_told):
        case(session, env)


def is_named(process, lock_path):
    """Whether process has written its pid to the lock file, which it does once it holds the lock. The
    file is only read: a lock tried here could be held just when process asks for it, and process would
    then end as a second instance."""
    return lock_path.exists() and lock_path.read_bytes() == f"{process.pid}\n".encode()


def wait_for_pid(process, lock_path):
    end = time.monotonic() + PATIENCE_SECONDS
    while not is_named(process, lock_path):
        assert process.poll() is None, f"the first instance ended with {process.returncode}"
        assert time.monotonic() < end, "the first instance did not write its pid"
        time.sleep(0.02)


def is_locked(lock_path):
    """Whether another process holds the lock; asked only of one that has it already."""
    with open(lock_path, "r+b") as lock:
        try:
            fcntl.lockf(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as exc:
            assert exc.errno in (errno.EWOULDBLOCK, errno.EAGAIN), exc
            return True
    return False


def live(session):
    """The second window is refused while the first is there; the kernel gives the lock back at once
    when the first is killed."""
    vault = session.root / "vault"
    vault.mkdir()
    env = dict(os.environ, ANTHRACITE_CONFIG_DIR=str(session.config))
    first, _ = session.start("first", [str(vault)], env)
    try:
        wait_for_pid(first, session.lock_path)
        locked = is_locked(session.lock_path)
        code, output = session.probe("second", [str(vault)], env)
        # one that could not open its window is gone, and its lock with it: that is no second window
        assert first.poll() is None, f"the first instance ended with {first.returncode}"
        assert locked, "the first instance published its pid without the lock"
        expect_blocked(code, output, first.pid)
    finally:
        first.kill()
        first.wait()
    assert not is_locked(session.lock_path), "the lock outlived its holder"


def main():
    parts = {"headless": headless, "live": live}
    if len(sys.argv) != 4 or sys.argv[1] not in parts:
        print(__doc__.splitlines()[-1], file=sys.stderr)
        return 2
    part, exe, diagnostics = sys.argv[1], sys.argv[2], Path(sys.argv[3])
    if part == "live" and not os.environ.get("DISPLAY"):
        print("SKIP the two windows need an X display (DISPLAY is not set)")
        return SKIPPED
    with tempfile.TemporaryDirectory(prefix="anth-single-inst-") as tmp:
        session = Session(exe, Path(tmp))
        try:
            parts[part](session)
        except (AssertionError, OSError, subprocess.TimeoutExpired) as failure:
            report = session.report(repr(failure))
            stamp = time.strftime("%Y%m%d-%H%M%S")
            kept = diagnostics / f"single_instance_{part}_{stamp}_{os.getpid()}.txt"
            kept.write_text(report)
            print(report)
            print(f"event=single_instance_contracts part={part} status=failed report={kept}")
            return 1
    print(f"event=single_instance_contracts part={part} status=passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
