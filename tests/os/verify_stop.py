"""The signals that ask the program to end: each is noted instead of ending it, and nothing else is changed.

usage: verify_stop.py <stop_contracts>
"""
import os
import signal
import struct
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "support"))
import trace  # tests/support/trace.py

STOPS = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP, signal.SIGQUIT)
RT_SIGACTION = 13       # x86-64
SA_RESTORER = 0x04000000        # set by the C library itself
ANDROID_OWN = range(32, 42)     # the C library of Android keeps these for itself, and catches one before the program starts
ANDROID_CAUGHT = 39


def started(exe):
    process = subprocess.Popen([exe], stdout=subprocess.PIPE)
    assert process.stdout.readline() == b"came=false\n"
    return process


def ended(process):
    out, _ = process.communicate(timeout=30)
    return process.returncode, out


def noted(exe):
    for stop in STOPS:
        process = started(exe)
        process.send_signal(stop)
        assert ended(process) == (0, b"came=true\n"), stop
    process = started(exe)
    for stop in STOPS * 3:      # another one while the first is being answered
        process.send_signal(stop)
    assert ended(process) == (0, b"came=true\n")


def others_as_before(exe):
    if not trace.is_supported(exe):
        print("event=stop_contracts case=others_as_before status=not_read")
        return
    process = started(exe)
    status = Path(f"/proc/{process.pid}/status").read_text().split()
    caught, blocked = (int(status[status.index(key) + 1], 16) for key in ("SigCgt:", "SigBlk:"))
    assert (caught, blocked) == (sum(1 << (stop - 1) for stop in (*STOPS, *([ANDROID_CAUGHT] if trace.is_for_android(exe) else []))), 0), (hex(caught), hex(blocked))
    process.send_signal(signal.SIGUSR1)
    assert ended(process) == (-signal.SIGUSR1, b"")


def as_asked(exe):
    """Each signal is set once, with no flag and nothing held back: a call that waits comes back."""
    if not trace.is_supported(exe):
        print("event=stop_contracts case=as_asked status=not_traced")
        return
    asked, own = [], ANDROID_OWN if trace.is_for_android(exe) else ()

    def visit(regs, entering):
        if entering and regs[trace.ORIG_RAX] == RT_SIGACTION and regs[trace.RSI] and regs[trace.RDI] not in own:
            with open(f"/proc/{process.pid}/mem", "rb", 0) as memory:
                memory.seek(regs[trace.RSI])
                _, flags, _, held = struct.unpack("4Q", memory.read(32))
            asked.append((regs[trace.RDI], flags & ~SA_RESTORER, held))
            if len(asked) == len(STOPS):
                os.kill(process.pid, signal.SIGTERM)
        return False

    process = trace.start([exe], stdout=subprocess.PIPE)
    assert trace.follow(process, visit) == 0
    assert process.stdout.read().endswith(b"came=true\n")
    assert asked == [(stop, 0, 0) for stop in STOPS], asked


def main():
    if len(sys.argv) != 2:
        print("usage: verify_stop.py <executable>", file=sys.stderr)
        return 2
    exe = os.path.abspath(sys.argv[1])
    for case in (noted, others_as_before, as_asked):
        case(exe)
        print(f"event=stop_contracts case={case.__name__} status=ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
