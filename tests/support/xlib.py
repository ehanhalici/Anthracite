"""Xlib for the scripts that look at a program's window from their own side of the display."""
import ctypes
import ctypes.util
import re
import subprocess


def libraries(exe):
    """What ldd says of a program; nothing for one that is one static file."""
    return subprocess.run(["ldd", str(exe)], capture_output=True, text=True).stdout


def load(exe):
    """The Xlib the program itself uses, else the one of this environment."""
    linked = re.search(r"libX11\.so\.6 => (\S+)", libraries(exe))
    return ctypes.CDLL(linked[1] if linked else ctypes.util.find_library("X11") or "libX11.so.6")
