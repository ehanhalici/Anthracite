"""The log line: its bytes for every level on a terminal and elsewhere, and that a line is one write.

usage: verify_log.py <log_contracts>
"""
import errno
import os
import pty
import resource
import signal
import socket
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "support"))
import trace  # tests/support/trace.py

COLOURS = {"D": b"\033[1;30m", "W": b"\033[1;33m", "E": b"\033[1;31m"}
INFORMATION = b"\033[1;36m"
ROOM = 8192     # a line up to here is one write
RDX, WRITE = 12, 1      # x86-64: the third argument of a call, and write's number


def expected(level, file, line, tag, message, detail, terminal=False):
    if level[:1] == b"D":
        return b""
    start = COLOURS.get(level[:1].decode(), INFORMATION) if terminal else b""
    reset = b"\033[0m" if terminal else b""
    rest = b": " + detail if detail else b""
    return start + b"[" + level + b"]" + reset + b" [%s:%d] [%s] %s%s\n" % (file, line, tag, message, rest)


def command(exe, line, times=1):
    level, file, number, tag, message, detail = line
    return [exe, str(times), level, file, str(number), tag, message, detail]


def writes(exe, line, times=1):
    """What the runner writes to its error stream, write by write: a socket keeps them apart."""
    ours, theirs = socket.socketpair(socket.AF_UNIX, socket.SOCK_SEQPACKET)
    with ours, theirs:
        ours.settimeout(20)
        process = subprocess.Popen(command(exe, line, times), stderr=theirs, stdout=subprocess.PIPE)
        theirs.close()
        parts = []
        while part := ours.recv(1 << 20):
            parts.append(part)
        out, _ = process.communicate(timeout=20)
    assert (process.returncode, out) == (0, b""), (process.returncode, out)
    return parts


def on_terminal(exe, line):
    ours, theirs = pty.openpty()
    process = subprocess.Popen(command(exe, line), stderr=theirs, stdout=subprocess.DEVNULL)
    os.close(theirs)
    got = b""
    while True:
        try:
            part = os.read(ours, 65536)
        except OSError as e:        # how a terminal without a writer ends
            assert e.errno == errno.EIO, e
            break
        if not part:
            break
        got += part
    os.close(ours)
    assert process.wait(20) == 0
    return got.replace(b"\r\n", b"\n")


PLAIN = (b"ERROR", b"a.c", 7, b"OS", b"event=x status=failed", b"/ev/not.md")


def lines():
    for level in (b"ERROR", b"WARN", b"INFO", b"DEBUG", b"E", b"D", b"W", b"", b"LOG", b"error", b"Danger"):
        yield (level, *PLAIN[1:])
    for number in (0, 1, 9, 10, 11, 99, 100, 101, 65535, 999999999, 1000000000, 2147483647, -1, -10, -2147483647, -2147483648):
        yield (*PLAIN[:2], number, *PLAIN[3:])
    yield (b"WARN", b"", 0, b"", b"", b"")
    yield (b"INFO", b"b.c", 12, b"IMAGE", b"loaded successfully", b"")
    yield (b"INFO", "şğü.dats".encode(), 12, "ETİKET".encode(), b"%s %d %n \\ \" ]", b": \t\x01\xff\x80 100%s")
    yield (b"INFO", b"b.c", 12, b"T", b"two\nlines", b"and\nmore\n")


def bytes_of_every_line(exe):
    count = 0
    for line in lines():
        assert b"".join(writes(exe, line)) == expected(*line), line
        assert on_terminal(exe, line) == expected(*line, terminal=True), line
        count += 1
    assert count > 25, count


def long_lines(exe):
    """A detail is never cut; a line that fits the room is one write."""
    bare = len(expected(*PLAIN[:5], b"x")) - 1
    for size in (*range(ROOM - 3, ROOM + 4), 2 * ROOM - 1, 2 * ROOM, 2 * ROOM + 1, 100000):
        detail = bytes(33 + i % 90 for i in range(size - bare))
        line = (*PLAIN[:5], detail)
        parts = writes(exe, line)
        assert len(expected(*line)) == size
        assert b"".join(parts) == expected(*line), size
        if size <= ROOM:
            assert len(parts) == 1, (size, [len(p) for p in parts])
    assert len(writes(exe, PLAIN, 50)) == 50


def lines_of_many_programs(exe):
    """Four programs that write to one file: every line is whole."""
    with tempfile.TemporaryFile() as log:
        tags = [b"P%d" % i for i in range(4)]
        fd = os.open(f"/proc/self/fd/{log.fileno()}", os.O_WRONLY | os.O_APPEND)
        running = [subprocess.Popen(command(exe, (*PLAIN[:3], tag, PLAIN[4], tag * 900), 400), stderr=fd) for tag in tags]
        os.close(fd)
        assert [p.wait(30) for p in running] == [0] * 4
        log.seek(0)
        got = sorted(log.read().splitlines(keepends=True))
    assert got == sorted(expected(*PLAIN[:3], tag, PLAIN[4], tag * 900) for tag in tags for _ in range(400))


def refused_writes(exe):
    """An error stream that takes nothing, or is not there, ends no program."""
    with open("/dev/full", "wb") as full:
        assert subprocess.run(command(exe, PLAIN, 3), stderr=full).returncode == 0
    closed = subprocess.run(command(exe, PLAIN, 3), preexec_fn=lambda: os.close(2))
    assert closed.returncode == 0
    with tempfile.TemporaryFile() as log:
        def small():
            signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
            resource.setrlimit(resource.RLIMIT_FSIZE, (10, 10))
        assert subprocess.run(command(exe, PLAIN), stderr=log, preexec_fn=small, restore_signals=False).returncode == 0
        log.seek(0)
        assert log.read() == expected(*PLAIN)[:10]


def traced(exe, line, visit_write):
    """The error stream of a runner whose nth write to it is shown to visit_write(n, regs, entering)."""
    count = 0

    def visit(regs, entering):
        nonlocal count
        if entering:
            visit.inside = regs[trace.ORIG_RAX] == WRITE and regs[trace.RDI] == 2
            count += visit.inside
        return visit.inside and visit_write(count, regs, entering)

    visit.inside = False
    with tempfile.TemporaryFile() as log:
        process = trace.start(command(exe, line), stderr=log)
        assert trace.follow(process, visit) == 0
        log.seek(0)
        return log.read(), count


def cut_writes(exe):
    """The system may write less than it is given: the line goes on where it stopped. An error ends it."""
    if not trace.is_supported(exe):
        print("event=log_contracts case=cut_writes status=not_traced")
        return
    whole = expected(*PLAIN)

    def seven_bytes(_, regs, entering):
        if entering:
            regs[RDX] = min(regs[RDX], 7)
        return entering

    assert traced(exe, PLAIN, seven_bytes) == (whole, -(-len(whole) // 7))

    def broken_off(count, regs, entering):
        if entering and count == 1:
            regs[RDX] = 7
        elif entering:
            trace.skip_call(regs)
        elif count > 1:
            trace.answer_error(regs, errno.EINTR)
        return entering or count > 1

    assert traced(exe, PLAIN, broken_off) == (whole[:7], 2)


def main():
    if len(sys.argv) != 2:
        print("usage: verify_log.py <executable>", file=sys.stderr)
        return 2
    exe = os.path.abspath(sys.argv[1])
    for case in (bytes_of_every_line, long_lines, lines_of_many_programs, refused_writes, cut_writes):
        case(exe)
        print(f"event=log_contracts case={case.__name__} status=ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
