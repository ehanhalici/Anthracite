"""What a process is told of itself: the words of its command line and its resident memory.

usage: verify_process.py <process_contracts>
"""
import errno
import os
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "support"))
import trace  # tests/support/trace.py

READ, EXIT_GROUP = 0, 231       # x86-64
LINE = 8191     # the bytes of a command line that are read
WORDS = 63
STATUS, COMMAND = Path("/proc/self/status"), Path("/proc/self/cmdline")


def environment(what):
    return dict(os.environ, PROCESS_CONTRACT=what)


def run(what, exe, *words, name=None):
    # preexec_fn: with it an empty name is let through
    res = subprocess.run([name if name is not None else exe, *words], executable=exe, capture_output=True,
                         env=environment(what), timeout=30, preexec_fn=int)
    assert (res.returncode, res.stderr) == (0, b""), res
    return res.stdout


def told(words):
    """What the runner prints of a command line: the words that end within the bytes read, at most WORDS."""
    line = b"".join(os.fsencode(w) + b"\0" for w in words)[:LINE]
    kept = line.split(b"\0")[:-1][:WORDS]
    shown = [(-1, b""), *enumerate(kept), (len(kept), b""), (len(kept) + 1, b""), (0, kept[0] if kept else b"")]
    body = b"".join(b"word %d=[%s]\n" % item for item in shown)
    return b"count=%d\n" % len(kept) + body + b"count=%d\n" % len(kept)


def command_lines(exe):
    lines = [[exe], [exe, "a", "b c", "ş\n%s"], [exe, ""], [exe, "", "", ""], [exe, "", "x", ""], ["", "x"], ["", ""]]
    lines += [[exe, *("w%d" % i for i in range(count - 1))] for count in (61, 62, 63, 64, 65, 200)]
    lines += [[exe, *[""] * 80]]
    # the last word ends one byte before the end of what is read, at it, and past it
    room = LINE - len(exe) - 1 - len("önce".encode()) - 1
    lines += [[exe, "önce", "k" * size] for size in (room - 2, room - 1, room, room + 1, room + 5000)]
    lines += [[exe, "önce", "k" * (room - 1), "sonra"], [exe, "k" * 100000, "sonra"], ["k" * 9000, "x"]]
    for words in lines:
        got = run("words", exe, *words[1:], name=words[0])
        assert got == told(words), (len(words), [w[:20] for w in words[:4]], got[:300])


def statuses(exe):
    """The number behind the key at the start of a line, whatever is around it; 0 when there is none."""
    before = "Name:\tVmRSS:\nGroups:\t" + "1000 " * 300 + "\nVmHWM:\t    9 kB\n"
    cases = {
        "VmRSS:\t    1234 kB\n": 1234, before + "VmRSS:\t  56780 kB\nRssAnon:\t 7 kB\n": 56780, "VmRSS: 5": 5, "VmRSS:0 kB\n": 0,
        "VmRSS:\t1 kB\nVmRSS:\t2 kB\n": 1, "VmRSS:\t007 kB\n": 7, "VmRSS:\t2147483647 kB\n": 2147483647,
        "VmRSS:\t2147483640 kB\n": 2147483640, "VmRSS:\t2147483648 kB\n": -1, "VmRSS:\t99999999999999999999 kB\n": -1,
        "VmRSS:\t21474836470 kB\n": -1, before: 0, "": 0, "\n\n": 0, "VmRSS": 0, "VmRSS:": 0, "VmRSS:\t kB\n": 0, "VmRSS:\n5 kB\n": 0,
        " VmRSS:\t5 kB\n": 0, "xVmRSS:\t5 kB\n": 0, "VmRS\nVmRSS:\t5 kB\n": 5, "VmRS:\t4\n": 0, "VVmRSS:\t4\n": 0, "VmVmRSS:\t4\n": 0,
        "vmrss:\t4\n": 0, "VmRSS\t:4\n": 0, "VmRSS:\tx4 kB\n": 0, "VmRSS:\t12x4 kB\n": 12, "ş\nVmRSS:\t3 kB": 3,
    }
    got = run("status", exe, *cases).decode().splitlines()
    assert got == [f"kib={kib} pieces=true" for kib in cases.values()], list(zip(cases, got))


def traced(what, exe, visit):
    process = trace.start([exe], stdout=subprocess.PIPE, env=environment(what))
    code = trace.follow(process, lambda regs, entering: visit(process.pid, regs, entering))
    assert code == 0, code
    return process.stdout.read().decode()


def memory(exe):
    """The memory told is the one the system states when the runner ends, give or take a few pages."""
    stated = []

    def at_the_end(pid, regs, entering):
        if entering and regs[trace.ORIG_RAX] == EXIT_GROUP:
            stated.append(int(re.search(r"^VmRSS:\s+(\d+) kB$", Path(f"/proc/{pid}/status").read_text(), re.M)[1]))
        return False

    said = int(re.fullmatch(r"kib=(\d+)\n", traced("memory", exe, at_the_end))[1])
    assert said > 0 and abs(stated[0] - said) <= 1024, (said, stated)


def refused(path, call):
    """The file at path cannot be opened (call OPENAT), or not be read (READ)."""
    state = {"file": None, "refuse": False, "opening": False}

    def visit(pid, regs, entering):
        number = regs[trace.ORIG_RAX]
        if entering:
            state["opening"] = number == trace.OPENAT and trace.path_at(pid, regs[trace.RDI], regs[trace.RSI]) == path
            state["refuse"] = state["opening"] if call == trace.OPENAT else number == READ and regs[trace.RDI] == state["file"]
            if state["refuse"]:
                trace.skip_call(regs)
            return state["refuse"]
        if state["refuse"]:
            trace.answer_error(regs, errno.EACCES)
        elif state["opening"]:
            state["file"] = regs[trace.RAX]
        return state["refuse"]

    return visit


def files_not_there(exe):
    for call in (trace.OPENAT, READ):
        assert traced("memory", exe, refused(STATUS, call)) == "kib=0\n"
        assert traced("words", exe, refused(COMMAND, call)).encode() == told([])


def main():
    if len(sys.argv) != 2:
        print("usage: verify_process.py <executable>", file=sys.stderr)
        return 2
    exe = os.path.abspath(sys.argv[1])
    if not trace.is_supported():
        print("SKIP: traces x86-64 Linux alone")
        return 77
    for case in (command_lines, statuses, memory, files_not_there):
        case(exe)
        print(f"event=process_contracts case={case.__name__} status=ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
