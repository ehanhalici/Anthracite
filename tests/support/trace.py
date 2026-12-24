"""A child process stopped at its system calls (ptrace, x86-64 Linux).

The command starts traced (start); follow then runs it to its end and shows every entry to a system call
and every return from it to a visitor, which may change the registers: another call number, another
answer. Only the first thread of the child is traced.
"""
import ctypes
import os
import platform
import signal
import subprocess
from pathlib import Path

# sys/ptrace.h and the x86-64 struct user_regs_struct (27 words).
TRACEME, GETREGS, SETREGS, SYSCALL, SETOPTIONS = 0, 12, 13, 24, 0x4200
TRACESYSGOOD, EXITKILL = 0x1, 0x100000
Registers = ctypes.c_ulonglong * 27
RAX, RDX, RSI, RDI, ORIG_RAX, RIP = 10, 12, 13, 14, 15, 16
WORD = 1 << 64
AT_FDCWD = -100
# System call numbers (asm/unistd_64.h).
READ, WRITE, CLOSE, POLL = 0, 1, 3, 7
PIPES = 22, 293         # a C library makes pipe(2) with either
NANOSLEEP, FCNTL, FSYNC, RENAME, UNLINK = 35, 72, 74, 82, 87
GETDENTS64, CLOCK_NANOSLEEP = 217, 230
INOTIFY_ADD_WATCH, OPENAT, INOTIFY_INIT1, RENAMEAT2 = 254, 257, 294, 316

LIBC = ctypes.CDLL(None, use_errno=True)
LIBC.ptrace.argtypes = [ctypes.c_long, ctypes.c_long, ctypes.c_void_p, ctypes.c_void_p]
LIBC.ptrace.restype = ctypes.c_long


def is_supported():
    return platform.system() == "Linux" and platform.machine() == "x86_64"


def ptrace(request, pid, data=None):
    if LIBC.ptrace(request, pid, None, data) == -1:
        raise OSError(ctypes.get_errno(), f"ptrace request {request}")


def path_argument(pid, address):
    """The C string at address in the memory of pid."""
    with open(f"/proc/{pid}/mem", "rb", 0) as memory:
        memory.seek(address)
        return Path(os.fsdecode(memory.read(4096).split(b"\0")[0]))


def path_at(pid, directory, address):
    """The path openat is asked for: the name at address, in the open directory unless it is a path."""
    name = path_argument(pid, address)
    descriptor = ctypes.c_int(directory & 0xffffffff).value
    if name.is_absolute() or descriptor == AT_FDCWD:
        return name
    return Path(os.readlink(f"/proc/{pid}/fd/{descriptor}")) / name


def start(command, **options):
    """The command as a process stopped before its first instruction; follow lets it go."""
    return subprocess.Popen(command, preexec_fn=lambda: ptrace(TRACEME, 0), **options)


def skip_call(regs):
    """At its entry: the call is not made; what it answers is set at its return (answer_error)."""
    regs[ORIG_RAX] = WORD - 1


def answer_error(regs, number):
    regs[RAX] = WORD - number


def make_again(regs, number):
    """At the return of a call skip_call kept from being made: the program makes it now, as if it had not
    come to it before."""
    regs[RAX] = number
    regs[RIP] -= 2      # the length of the instruction that enters the system


def follow(process, visit):
    """Runs a process of start to its end and returns its exit code. visit(regs, entering) is called
    at every system call twice and says whether it changed the registers."""
    pid = process.pid
    regs = Registers()
    entering, passed = False, 0
    os.waitpid(pid, 0)
    ptrace(SETOPTIONS, pid, TRACESYSGOOD | EXITKILL)
    while True:
        ptrace(SYSCALL, pid, passed)
        _, status = os.waitpid(pid, 0)
        if not os.WIFSTOPPED(status):
            process.returncode = os.waitstatus_to_exitcode(status)
            return process.returncode
        stop = os.WSTOPSIG(status)
        passed = 0 if stop == signal.SIGTRAP | 0x80 else stop
        if passed:
            continue
        entering = not entering
        ptrace(GETREGS, pid, ctypes.byref(regs))
        if visit(regs, entering):
            ptrace(SETREGS, pid, ctypes.byref(regs))
