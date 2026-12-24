"""Runs a command with a Weston of its own as the Wayland display: the tests of a program built for the Wayland
window (ANTHRACITE_WINDOW=wayland) that open one. Weston is as large as the window of the program opens. It is a
window on the X11 display of the environment, or on the one that is given, and takes no buffers of the graphics
card; with "card" it has no screen, draws with the card, and takes them.

usage: in_weston.py [--on <X11 display, or card>] <weston> <command> [argument ...]
"""
import contextlib
import os
import pathlib
import subprocess
import sys
import tempfile
import time

SOCKET = "in-weston"
CARD = "card"


def x11_part(weston):
    """The library of Weston that opens its window, and is linked with those of X11."""
    return next(iter(pathlib.Path(weston).resolve().parents[1].glob("lib/libweston-*/x11-backend.so")), None)


@contextlib.contextmanager
def running(weston, w, h, shown=lambda: True, display=None):
    """Weston, and the directory its socket is in; what it said is told when something goes wrong."""
    with tempfile.TemporaryDirectory(prefix="wl") as directory:
        os.chmod(directory, 0o700)
        path = pathlib.Path(directory, "log")
        environment = {k: v for k, v in os.environ.items() if k != "WAYLAND_DISPLAY"}
        environment |= {"XDG_RUNTIME_DIR": directory, **({"DISPLAY": display} if display not in (None, CARD) else {})}
        place = ("--backend=x11", "--renderer=pixman")
        if display == CARD:
            place = ("--backend=headless", "--renderer=gl", "--debug")
        with open(path, "wb") as log:
            compositor = subprocess.Popen(
                [weston, "--no-config", *place, "--shell=kiosk", f"--socket={SOCKET}", "--idle-time=0",
                 f"--width={w}", f"--height={h}"], env=environment, stdout=log, stderr=log)
        try:
            end = time.monotonic() + 15
            while not (shown() and os.path.exists(os.path.join(directory, SOCKET))):
                assert compositor.poll() is None, "Weston ended"
                assert time.monotonic() < end, "not in time: Weston"
                time.sleep(0.02)
            yield compositor, directory
        except AssertionError:
            sys.stdout.write(path.read_text(errors="replace"))
            raise
        finally:
            if compositor.poll() is None:
                compositor.terminate()
                try:
                    compositor.wait(10)
                except subprocess.TimeoutExpired:
                    compositor.kill()
                    compositor.wait()


def main():
    given = sys.argv[1:]
    display = given[1] if given[0] == "--on" else None
    weston, *command = given[2:] if display else given
    # 15.0.1 may crash when a window comes after one that is gone (kiosk_shell_output_set_active_surface_tree):
    # the next program then finds a new one behind the same path
    with tempfile.TemporaryDirectory(prefix="in") as place:
        os.chmod(place, 0o700)
        link = os.path.join(place, SOCKET)
        program, crashes = None, 0
        while program is None or program.poll() is None:
            with running(weston, 1100, 720, display=display) as (compositor, directory):
                os.symlink(os.path.join(directory, SOCKET), link + ".new")
                os.replace(link + ".new", link)
                program = program or subprocess.Popen(
                    command, env={**os.environ, "XDG_RUNTIME_DIR": place, "WAYLAND_DISPLAY": SOCKET})
                while program.poll() is None and compositor.poll() is None:
                    time.sleep(0.05)
                crashes += program.poll() is None
        print(f"event=in_weston crashes_of_weston={crashes}")
        return program.returncode


if __name__ == "__main__":
    sys.exit(main())
