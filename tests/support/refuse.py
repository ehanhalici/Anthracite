"""System calls a child process gets an error for (seccomp, x86-64 Linux): a file system or a kernel that does
not know them, at full speed. The calls of the child's own children are refused too.
"""
import ctypes
import struct

from trace import LIBC  # tests/support/trace.py

# sys/prctl.h, linux/seccomp.h, linux/filter.h
NO_NEW_PRIVS, SET_SECCOMP, MODE_FILTER = 38, 22, 2
LOAD, EQUAL, RETURN = 0x20, 0x15, 0x06
ALLOW, ERRNO = 0x7fff0000, 0x00050000


class Program(ctypes.Structure):
    _fields_ = [("length", ctypes.c_ushort), ("filter", ctypes.c_char_p)]


def refuse(calls):
    """In the child, before it runs its command: each call of the dict is answered with its error number."""
    steps = [struct.pack("HBBI", LOAD, 0, 0, 0)]        # the number of the call
    for number, error in calls.items():
        steps.append(struct.pack("HBBI", EQUAL, 0, 1, number))
        steps.append(struct.pack("HBBI", RETURN, 0, 0, ERRNO | error))
    steps.append(struct.pack("HBBI", RETURN, 0, 0, ALLOW))
    program = Program(len(steps), b"".join(steps))
    zero = ctypes.c_ulong(0)
    if LIBC.prctl(NO_NEW_PRIVS, ctypes.c_ulong(1), zero, zero, zero) or \
            LIBC.prctl(SET_SECCOMP, ctypes.c_ulong(MODE_FILTER), ctypes.byref(program), zero, zero):
        raise OSError(ctypes.get_errno(), "seccomp")
