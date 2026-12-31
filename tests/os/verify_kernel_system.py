"""What the runtime kernel asks of the system (os/memory.sats, os/threads.sats, os/machine.sats, os/counters.sats): the
calls as they are made, and what the program does without what was refused.

usage: verify_kernel_system.py <kernel_system_contracts>
"""
import ctypes
import errno
import os
import re
import resource
import struct
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "support"))
import trace  # tests/support/trace.py

# System call numbers and the registers of the last three arguments (x86-64).
MMAP, MPROTECT, MUNMAP, MADVISE = 9, 10, 11, 28
CLONE, CLONE3 = 56, 435
IOCTL, SETAFFINITY, GETAFFINITY, PERF_EVENT_OPEN = 16, 203, 204, 298
MEMORY = (MMAP, MPROTECT, MUNMAP, MADVISE)
R10, R8, R9 = 7, 9, 8
PROT_NONE, READ_WRITE = 0, 3
PRIVATE_ANONYMOUS_UNCOUNTED = 0x2 | 0x20 | 0x4000
HUGE, SMALL, FILL = 14, 15, 23
KIB, MIB, GIB = 1 << 10, 1 << 20, 1 << 30
SEGMENT, FIRST_COMMIT, STEP = 2 * MIB, 100 * MIB, 64 * MIB
RESERVED = 4 * MIB      # by the runner itself, for "memory"


def environment(what):
    return dict(os.environ, KERNEL_CONTRACT=what)


def run(what, exe, limits=()):
    """What the runner prints, with these limits on it alone."""
    def limit():
        for name, value in limits:
            resource.setrlimit(name, (value, value))
    res = subprocess.run([exe], capture_output=True, env=environment(what), timeout=60, preexec_fn=limit)
    said = res.stderr.splitlines()
    if trace.is_for_android(exe):       # its C library tells of a thread it could not start
        said = [line for line in said if not line.startswith(b"libc: ")]
    assert (res.returncode, said) == (0, []), res
    return res.stdout.decode()


def signed(word):
    return ctypes.c_int(word & 0xffffffff).value


def traced(what, exe, refuse=lambda call: 0, numbers=MEMORY):
    """What the runner prints and the calls of its first thread with these numbers, each as (number,
    arguments, answer); refuse answers the errno a call is to fail with, 0 to let it be."""
    calls, state = [], {"call": None, "error": 0}

    def visit(regs, entering):
        if entering:
            state["error"], state["call"] = 0, None
            if regs[trace.ORIG_RAX] in numbers:
                arguments = tuple(regs[r] for r in (trace.RDI, trace.RSI, trace.RDX, R10, R8, R9))
                state["call"] = (regs[trace.ORIG_RAX], arguments)
                state["error"] = refuse(state["call"])
            if state["error"]:
                trace.skip_call(regs)
            return bool(state["error"])
        if state["error"]:
            trace.answer_error(regs, state["error"])
        if state["call"]:
            calls.append((*state["call"], regs[trace.RAX]))
        return bool(state["error"])

    process = trace.start([exe], stdout=subprocess.PIPE, env=environment(what))
    code = trace.follow(process, visit)
    assert code == 0, code
    return process.stdout.read().decode(), calls


def address_limit(exe):
    """Too few addresses for a reservation, enough for the rest: the C library of Android takes 8.3 GiB as it starts."""
    return 2 * GIB + (9 * GIB if trace.is_for_android(exe) else 0)


def is_reservation(call):
    """One of the program: the C library of Android makes some like it, of other sizes."""
    number, arguments = call[:2]
    return (number == MMAP and arguments[2] == PROT_NONE and arguments[3] == PRIVATE_ANONYMOUS_UNCOUNTED
            and arguments[1] in (RESERVED, reserved_size() + SEGMENT))


def from_reservation(calls):
    """The reservation and the calls after it."""
    at = next(i for i, call in enumerate(calls) if is_reservation(call))
    return calls[at], calls[at + 1:]


def in_range(calls, start, size):
    return [(n, a[0] - start, *a[1:3]) if n != MUNMAP else (n, a[0] - start, a[1]) for n, a, _ in calls
            if start <= a[0] < start + size]


def memory_face(exe):
    """Each function is the one call it stands for, over the bytes it was given."""
    said, calls = traced("memory", exe)
    physical = os.sysconf("SC_PHYS_PAGES") * os.sysconf("SC_PAGESIZE")
    assert said == f"machine={physical}\nreserve=given\ncommit=given\ncommit_after_release=refused\n", said
    (_, asked, start), rest = from_reservation(calls)
    assert asked[:2] == (0, RESERVED) and signed(asked[4]) == -1 and asked[5] == 0, asked
    assert in_range(rest, start, RESERVED) == [
        (MPROTECT, 2 * MIB, MIB, READ_WRITE), (MADVISE, 2 * MIB, MIB, HUGE), (MADVISE, 2 * MIB, MIB // 2, SMALL),
        (MADVISE, 2 * MIB, 4 * KIB, FILL), (MUNMAP, 0, 4 * MIB), (MPROTECT, 0, 4 * KIB, READ_WRITE)], rest


def reservation_refused(exe):
    said, _ = traced("memory", exe, lambda call: errno.ENOMEM if is_reservation(call) else 0)
    assert said.splitlines()[1:] == ["reserve=refused"], said
    assert run("wide", exe) == "reserve=given\n"
    assert run("wide", exe, [(resource.RLIMIT_AS, address_limit(exe))]) == "reserve=refused\n"


def reserved_size():
    return min(os.sysconf("SC_PHYS_PAGES") * os.sysconf("SC_PAGESIZE") // 4, 64 * GIB) // SEGMENT * SEGMENT


def arena_opened(exe):
    """The arena's calls: one segment more than it uses, the first commit, and one step when that is full."""
    said, calls = traced("arena", exe)
    size = reserved_size()
    assert said == (f"small=true\nenabled=1 reserved={size}\n" + "block=true\n" * 4
                    + f"committed={FIRST_COMMIT + 2 * STEP} fallbacks=0\n"), said
    (_, asked, raw), rest = from_reservation(calls)
    base = -(-raw // SEGMENT) * SEGMENT
    assert asked[1] == size + SEGMENT, asked
    steps = [(0, FIRST_COMMIT), (FIRST_COMMIT, STEP), (FIRST_COMMIT + STEP, STEP)]
    assert in_range(rest, base, size) == [c for at, n in steps for c in ((MPROTECT, at, n, READ_WRITE), (MADVISE, at, n, HUGE))], rest


def arena_without_memory(exe):
    """No reservation, or no first commit: libc serves every block, and nothing stays reserved."""
    limited = run("arena", exe, [(resource.RLIMIT_AS, address_limit(exe))])
    said, _ = traced("arena", exe, lambda call: errno.ENOMEM if is_reservation(call) else 0)
    off = "small=true\nenabled=0 reserved=0\n" + "block=true\n" * 4 + "committed=0 fallbacks=5\n"
    assert limited == off, limited
    assert said == off, said
    said, calls = traced("arena", exe, lambda call: errno.ENOMEM if call[0] == MPROTECT and call[1][1] == FIRST_COMMIT else 0)
    (_, _, raw), rest = from_reservation(calls)
    assert said == off, said
    assert [n for n, *_ in rest[:2]] == [MPROTECT, MUNMAP] and rest[1][1][:2] == (raw, reserved_size() + SEGMENT), rest


def commit_step_refused(exe):
    """A step that is refused leaves the level where it was: the blocks past it are libc's."""
    said, _ = traced("arena", exe, lambda call: errno.ENOMEM if call[0] == MPROTECT and call[1][1] == STEP else 0)
    committed, fallbacks = map(int, re.search(r"committed=(\d+) fallbacks=(\d+)\n$", said).groups())
    assert (committed, fallbacks, said.count("block=true")) == (FIRST_COMMIT, 2, 4), said


def clock(exe):
    """The clock is the one every program reads."""
    before = time.monotonic_ns()
    said = re.fullmatch(r"time=(\d+) forward=true none=0\n", run("clock", exe))
    assert before < int(said[1]) < time.monotonic_ns(), (before, said[0])


def pause(exe):
    """The wait asked for in seconds and nanoseconds; one that is cut short is told apart."""
    asked, answer = [], {"error": 0, "waiting": False}

    def visit(regs, entering):
        if entering:
            answer["waiting"] = regs[trace.ORIG_RAX] in (trace.NANOSLEEP, trace.CLOCK_NANOSLEEP)
            if answer["waiting"]:
                with open(f"/proc/{process.pid}/mem", "rb", 0) as memory:
                    memory.seek(regs[trace.RDX if regs[trace.ORIG_RAX] == trace.CLOCK_NANOSLEEP else trace.RDI])
                    asked.append(struct.unpack("qq", memory.read(16)))
                trace.skip_call(regs)
        elif answer["waiting"]:
            regs[trace.RAX] = 0
            if answer["error"]:
                trace.answer_error(regs, answer["error"])
        return answer["waiting"]

    for error, word in ((0, "0"), (errno.EINTR, "-1")):
        asked.clear()
        answer["error"] = error
        process = trace.start([exe], stdout=subprocess.PIPE, env=environment("pause"))
        assert trace.follow(process, visit) == 0
        said = process.stdout.read().decode()
        assert said == f"none={word} short={word} long={word}\n", said
        assert asked == [(0, 1500000), (2147, 483647000), (0, 0)], asked


def threads(exe):
    """A thread gets its word and its own time is told; one the system refuses is an answer, not an end."""
    said = re.fullmatch(r"word=false\nran=(\d+) timer=true\n", run("thread", exe))
    assert 0 < int(said[1]) <= 150_000_000, said[0]
    assert run("detached", exe) == "word=false\ndetached=started\n"
    none = [(resource.RLIMIT_NPROC, 0)]
    assert run("thread", exe, none) == "thread=refused\n"
    assert run("detached", exe, none) == "detached=refused\n"
    # the thread that brings the first pages in is not needed
    assert run("arena", exe, none) == run("arena", exe)


def stack(exe):
    """A thread has 8 MiB of stack whatever the system would give it unasked: it is told here to give 256 KiB."""
    given = resource.getrlimit(resource.RLIMIT_STACK)
    resource.setrlimit(resource.RLIMIT_STACK, (256 * KIB, given[1]))
    try:
        sizes = [[a[1] for n, a, _ in traced(what, exe)[1] if n == MMAP and 8 * MIB <= a[1] < 9 * MIB] for what in ("thread", "detached")]
    finally:
        resource.setrlimit(resource.RLIMIT_STACK, given)
    assert [len(found) for found in sizes] == [1, 1], sizes


def pool(exe):
    """The pool is as large as the threads the system gave, in the order they were asked for."""
    assert run("pool", exe) == "workers=4 active=true\n"
    assert run("pool", exe, [(resource.RLIMIT_NPROC, 0)]) == "workers=0 active=true\n"
    for given in range(4):
        left = [given]

        def refuse(call):
            if call[0] == CLONE3:       # the C library then asks by clone, one call for a thread
                return errno.ENOSYS
            left[0] -= 1
            return errno.EAGAIN if left[0] < 0 else 0

        said, calls = traced("pool", exe, refuse, (CLONE, CLONE3))
        asked = [number for number, *_ in calls if number == CLONE]
        assert (said, len(asked)) == (f"workers={given} active=true\n", given + 1), (said, calls)


def bytes_at(pid, address, count):
    with open(f"/proc/{pid}/mem", "rb", 0) as memory:
        memory.seek(address)
        return memory.read(count)


def cores_of(allowed):
    """The physical cores of these CPUs, each as those of its CPUs that are allowed."""
    def siblings(cpu):
        listed = Path(f"/sys/devices/system/cpu/cpu{cpu}/topology/thread_siblings_list").read_text()
        spans = [[int(end) for end in span.split("-")] for span in listed.strip().split(",")]
        return {c for span in spans for c in range(span[0], span[-1] + 1)}
    return {frozenset(siblings(cpu) & allowed) for cpu in allowed}


def machine(exe):
    """Every core the thread may run on but its own; a worker is then held to the CPUs of its core."""
    everything = os.sched_getaffinity(0)
    for allowed in (everything, {min(everything)}, set(sorted(everything)[:2])):
        cores, asked, state = cores_of(allowed), [], {"refuse": False}

        def visit(regs, entering):
            number = regs[trace.ORIG_RAX]
            if entering and number in (GETAFFINITY, SETAFFINITY):
                assert (regs[trace.RDI], regs[trace.RSI]) == (0, 128), list(regs)
                mask = int.from_bytes(bytes_at(process.pid, regs[trace.RDX], 128), "little")
                asked.append((number, frozenset(c for c in range(1024) if mask >> c & 1)))
                state["refuse"] = number == GETAFFINITY and refused
                if state["refuse"]:
                    trace.skip_call(regs)
                    return True
            elif state["refuse"]:
                trace.answer_error(regs, errno.EPERM)
                state["refuse"] = False
                return True
            return False

        for refused in (False, True):
            asked.clear()
            os.sched_setaffinity(0, allowed)        # of this script, which the runner starts with
            try:
                process = trace.start([exe], stdout=subprocess.PIPE, env=environment("machine"))
                assert trace.follow(process, visit) == 0
            finally:
                os.sched_setaffinity(0, everything)
            found = 0 if refused else min(len(cores) - 1, 32)
            assert process.stdout.read().decode() == f"cores={found} share=true\n", (allowed, found)
            assert asked[0] == (GETAFFINITY, frozenset()), asked
            pinned = [mask for number, mask in asked if number == SETAFFINITY]
            assert len(pinned) == (found > 0) and all(mask in cores for mask in pinned), (asked, cores)


def counters(exe):
    """The three events, each opened still and for the thread's own code, started, stopped and read."""
    fd, calls, state = 700, [], {"answer": None}

    def visit(regs, entering):
        number = regs[trace.ORIG_RAX]
        if not entering:
            answer, state["answer"] = state["answer"], None
            if answer is not None:
                regs[trace.RAX] = answer % trace.WORD
            return answer is not None
        if number == PERF_EVENT_OPEN:
            kind, size, event = struct.unpack("IIQ", bytes_at(process.pid, regs[trace.RDI], 16))
            asked = bytes_at(process.pid, regs[trace.RDI], size)
            bits = struct.unpack_from("Q", asked, 40)[0]
            rest = asked[16:40] + asked[48:]
            calls.append(("open", kind, event, bits, any(rest), signed(regs[trace.RSI]), signed(regs[trace.RDX]), signed(regs[R10]),
                          regs[R8]))
            state["answer"] = fd if given else -errno.EACCES
        elif regs[trace.RDI] == fd and number == IOCTL:
            calls.append(("ioctl", regs[trace.RSI], regs[trace.RDX]))
            state["answer"] = 0
        elif regs[trace.RDI] == fd and number == trace.READ:
            calls.append(("read", regs[trace.RDX]))
            state["answer"] = 8 if readable else -errno.EIO
            if readable:
                with open(f"/proc/{process.pid}/mem", "r+b", 0) as memory:
                    memory.seek(regs[trace.RSI])
                    memory.write(struct.pack("Q", 123456789012))
        else:
            return False
        trace.skip_call(regs)
        return True

    for given, readable, said in ((True, True, "counted=123456789012\n"), (True, False, "counted=0\n"), (False, False, "counter=none\n")):
        calls.clear()
        process = trace.start([exe], stdout=subprocess.PIPE, env=environment("counters"))
        assert trace.follow(process, visit) == 0
        assert process.stdout.read().decode() == said * 3
        # cycles, instructions, cache misses; disabled, exclude_kernel and exclude_hv are bits 0, 5 and 6
        used = [("ioctl", 0x2400, 0), ("ioctl", 0x2401, 0), ("read", 8)] if given else []
        assert calls == [c for event in (0, 1, 3) for c in [("open", 0, event, 0x61, False, 0, -1, -1, 0), *used]], calls


def main():
    if len(sys.argv) != 2:
        print("usage: verify_kernel_system.py <executable>", file=sys.stderr)
        return 2
    exe = os.path.abspath(sys.argv[1])
    if not trace.is_supported(exe):
        print("SKIP: traces x86-64 Linux alone")
        return 77
    for case in (memory_face, reservation_refused, arena_opened, arena_without_memory, commit_step_refused, clock, pause, threads, stack, pool,
                 machine, counters):
        case(exe)
        print(f"event=kernel_system case={case.__name__} status=ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
