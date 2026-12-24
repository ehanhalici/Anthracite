"""What ends a wait (src/os_posix/wait.sats): news, the time, a wake that broke, and the ask to end, also one
that comes after the program looked for it and before it sleeps.

usage: verify_wait.py <wait_contracts>
"""
import errno
import os
import signal
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "support"))
import trace  # tests/support/trace.py

LONG = 60000        # milliseconds: longer than any case here may take
SOON = 20           # seconds
CLOSE_ON_EXEC = 0o2000000


class Runner:
    """The program with a connection and a wake of its own: this side writes into them."""

    def __init__(self, exe, start=subprocess.Popen):
        self.connection, self.to_connection = os.pipe()
        self.wake, self.to_wake = os.pipe()
        self.process = start([exe], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                             pass_fds=(self.connection, self.wake))

    def asks(self, *waits):
        """Each wait is (connection, wake, milliseconds)."""
        self.process.stdin.write("".join("%d %d %d\n" % one for one in waits).encode())
        self.process.stdin.flush()

    def told(self):
        return self.process.stdout.readline().decode().rstrip("\n")

    def ends(self):
        out, _ = self.process.communicate(timeout=SOON)
        for fd in (self.connection, self.to_connection, self.wake, self.to_wake):
            if fd >= 0:
                os.close(fd)
        return self.process.returncode, out.decode()


def news(exe):
    run = Runner(exe)
    assert run.told() == "watching"
    began = time.monotonic()
    run.asks((run.connection, run.wake, 50))
    assert run.told() == f"ready=0 wake={run.wake} came=false"
    assert time.monotonic() - began >= 0.05
    os.write(run.to_wake, b"!")
    run.asks((run.connection, run.wake, LONG), (run.connection, -1, 0))
    assert run.told() == f"ready=1 wake={run.wake} came=false"
    assert run.told() == "ready=0 wake=-1 came=false"
    os.write(run.to_connection, b"!")
    run.asks((run.connection, run.wake, LONG), (run.connection, -1, -1))
    assert run.told() == f"ready=2 wake={run.wake} came=false"
    assert run.told() == "ready=1 wake=-1 came=false"
    assert run.ends() == (0, "")


def broken_wake(exe):
    """A wake nobody can write into any more ends one wait and is not waited for again."""
    run = Runner(exe)
    assert run.told() == "watching"
    os.close(run.to_wake)
    run.to_wake = -1
    run.asks((run.connection, run.wake, LONG), (run.connection, 999, LONG))
    assert run.told() == "ready=1 wake=-1 came=false"
    assert run.told() == "ready=1 wake=-1 came=false"
    assert run.ends() == (0, "")


def asked_to_end(exe):
    run = Runner(exe)
    assert run.told() == "watching"
    run.asks((run.connection, run.wake, LONG))
    time.sleep(0.2)
    run.process.send_signal(signal.SIGTERM)     # a second one could break off the runner's own reading
    assert run.told() == f"ready=0 wake={run.wake} came=true"
    began = time.monotonic()
    run.asks((run.connection, run.wake, LONG))
    assert run.told() == f"ready=0 wake={run.wake} came=true"
    assert time.monotonic() - began < SOON
    assert run.ends() == (0, "")


def kept_to_itself(exe):
    """A program this one starts gets none of the descriptors it opened."""
    run = Runner(exe)
    assert run.told() == "watching"
    of = Path(f"/proc/{run.process.pid}/fdinfo")
    opened = {int(fd.name) for fd in of.iterdir()} - {0, 1, 2, run.connection, run.wake}
    assert len(opened) == 2, opened
    for fd in opened:
        flags = int((of / str(fd)).read_text().split("flags:")[1].split()[0], 8)
        assert flags & CLOSE_ON_EXEC, (fd, oct(flags))
    assert run.ends() == (0, "")


def traced(exe, visit_of):
    """One wait of the program, with a visitor at its system calls."""
    run = Runner(exe, trace.start)
    run.asks((run.connection, run.wake, LONG))
    run.process.stdin.close()
    began = time.monotonic()
    assert trace.follow(run.process, visit_of(run.process.pid)) == 0
    assert time.monotonic() - began < SOON
    told = run.process.stdout.read().decode().splitlines()
    for fd in (run.connection, run.to_connection, run.wake, run.to_wake):
        os.close(fd)
    return told[1].replace(f"wake={run.wake}", "wake=same")


def just_before_the_sleep(exe):
    """The signal comes and is handled when the program is about to enter poll: nothing is left to break
    the sleep off, so what the handler left behind has to."""
    def visit_of(pid):
        steps = []

        def visit(regs, entering):
            if entering and regs[trace.ORIG_RAX] == trace.POLL and not steps:
                steps.append("kept")
                trace.skip_call(regs)
                return True
            if not entering and steps == ["kept"]:
                steps.append("asked")
                os.kill(pid, signal.SIGTERM)
                trace.make_again(regs, trace.POLL)
                return True
            return False
        return visit
    assert traced(exe, visit_of) == "ready=0 wake=same came=true"


def refused(exe, number, error):
    """The first call of this number is not made and answers error."""
    def visit_of(_pid):
        steps = []

        def visit(regs, entering):
            if entering and regs[trace.ORIG_RAX] == number and not steps:
                steps.append("kept")
                trace.skip_call(regs)
                return True
            if not entering and steps == ["kept"]:
                steps.append("answered")
                trace.answer_error(regs, error)
                return True
            return False
        return visit
    return traced(exe, visit_of)


def failed(exe):
    assert refused(exe, trace.POLL, errno.ENOMEM) == "ready=-1 wake=same came=false"


def without_a_pipe(exe):
    """No descriptor is left for the pipe: the program runs, and a signal still breaks a sleep off."""
    def visit_of(pid):
        steps = []

        def visit(regs, entering):
            call = regs[trace.ORIG_RAX]
            if entering and call in trace.PIPES and not steps:
                steps.append("kept")
                trace.skip_call(regs)
                return True
            if not entering and steps == ["kept"]:
                steps.append("refused")
                trace.answer_error(regs, errno.EMFILE)
                return True
            if entering and call == trace.POLL and steps == ["kept", "refused"]:
                steps.append("asked")
                os.kill(pid, signal.SIGTERM)
            assert call != trace.WRITE or regs[trace.RDI] == 1, regs[trace.RDI]
            return False
        return visit
    assert traced(exe, visit_of) == "ready=0 wake=same came=true"


def main():
    if len(sys.argv) != 2:
        print("usage: verify_wait.py <executable>", file=sys.stderr)
        return 2
    exe = os.path.abspath(sys.argv[1])
    for case in (news, broken_wake, asked_to_end, kept_to_itself):
        case(exe)
        print(f"event=wait_contracts case={case.__name__} status=ok")
    if not trace.is_supported():
        print("event=wait_contracts status=not_traced")
        return 77
    for case in (just_before_the_sleep, failed, without_a_pipe):
        case(exe)
        print(f"event=wait_contracts case={case.__name__} status=ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
