"""The Wayland window (src/win_wl) in Weston, a compositor of its own on an X11 display: it opens at the size it is
given, its frame is on the screen, it gets the pointer, buttons, the wheel and keys (through the keyboard map
Weston wrote), text goes from one window to another, and the end of the compositor closes it in order.

usage: verify_weston.py <wl_window_contracts> <weston, or nothing>     (77: there is no Weston, or no display)
"""
import ctypes
import glob
import os
import pathlib
import subprocess
import sys
import tempfile
import time
from ctypes import byref, c_int, c_uint, c_ulong, c_void_p

sys.path.insert(0, str(pathlib.Path(__file__).parent))
sys.path.insert(0, str(pathlib.Path(__file__).parents[1] / "win"))
from verify_wayland_window import CLIPBOARD, FRAME, OWN, PASTE, PENDING, TEXT, Program, digest, text  # noqa: E402
from verify_x11_window import ClassHint, Client  # noqa: E402

WIDTH, HEIGHT = 1024, 640
ABSENT = 77


def xtst():
    """The library that makes input as devices do (as tools/performance/xt_input.py finds it), or None."""
    for path in ("libXtst.so.6", *sorted(glob.glob("/nix/store/*libxtst-*/lib/libXtst.so.6"), reverse=True)):
        try:
            return ctypes.CDLL(path)
        except OSError:
            continue
    return None


class Screen(Client):
    """The X11 display Weston is on, and Weston's window there."""

    def __init__(self, exe):
        super().__init__(exe)
        if not self.dpy:
            return
        x = self.x
        x.XGetImage.restype = c_void_p
        x.XGetPixel.restype = c_ulong
        x.XGetPixel.argtypes = [c_void_p, c_int, c_int]
        x.XGetImage.argtypes = [c_void_p, c_ulong, c_int, c_int, c_uint, c_uint, c_ulong, c_int]
        self.before = set(self.windows())
        self.weston = None
        self.xt = xtst()

    def windows(self):
        root, parent, count = c_ulong(), c_ulong(), c_uint()
        children = ctypes.POINTER(c_ulong)()
        self.x.XQueryTree(self.dpy, c_ulong(self.x.XDefaultRootWindow(self.dpy)), byref(root), byref(parent),
                          byref(children), byref(count))
        return list(children[:count.value])

    def appeared(self):
        """The window that came since, by the class Weston gives its own."""
        for window in set(self.windows()) - self.before:
            hint = ClassHint()
            if self.x.XGetClassHint(self.dpy, c_ulong(window), byref(hint)) and b"Weston" in (hint.kind or b""):
                self.weston = window
        return self.weston

    def takes_keys(self):
        self.x.XSetInputFocus(self.dpy, c_ulong(self.weston), c_int(1), c_ulong(0))
        self.sync()

    def points(self, x, y):
        self.x.XWarpPointer(self.dpy, c_ulong(0), c_ulong(self.weston), 0, 0, c_uint(0), c_uint(0), x, y)
        self.sync()

    def clicks(self, button):
        """Real events of the display: Weston takes none that another program sends."""
        for pressed in (1, 0):
            self.xt.XTestFakeButtonEvent(self.dpy, c_uint(button), pressed, c_ulong(0))
        self.sync()

    def types(self, code):
        """The key of that number of the kernel's: X11 counts from 8."""
        for pressed in (1, 0):
            self.xt.XTestFakeKeyEvent(self.dpy, c_uint(code + 8), pressed, c_ulong(0))
        self.sync()

    def pixel(self, x, y):
        image = self.x.XGetImage(self.dpy, self.weston, x, y, 1, 1, 0xFFFFFFFF, 2)
        return self.x.XGetPixel(image, 0, 0) & 0xFFFFFF if image else None


def until(holds, what, seconds=15):
    end = time.monotonic() + seconds
    while not (found := holds()):
        assert time.monotonic() < end, f"not in time: {what}"
        time.sleep(0.02)
    return found


def after(window, kind, seconds=10):
    """The next event of the kind; what else a compositor tells meanwhile is passed over."""
    end = time.monotonic() + seconds
    while (event := window.next())["event"] != kind:
        assert time.monotonic() < end, f"no {kind}"
    return event


def shows(window, screen, colour):
    """A frame of the colour is on the screen."""
    while not window.told(FRAME, colour).startswith("frame=shown"):
        after(window, "expose")

    def there():
        window.quiet_turn()
        return screen.pixel(WIDTH // 2, HEIGHT // 2) == colour
    until(there, f"the colour {colour:06x}, and not {screen.pixel(WIDTH // 2, HEIGHT // 2)}")


class InWeston(Program):
    def __init__(self, exe, directory):
        super().__init__(exe, {"XDG_RUNTIME_DIR": directory, "WAYLAND_DISPLAY": "in-weston"})
        assert self.first == f"window=open w={WIDTH} h={HEIGHT}", (self.first, self.log)

    def quiet_turn(self):
        """What came is dealt with; an event it brings waits."""
        self.told(PENDING)


def check(exe, screen, directory, compositor):
    first = InWeston(exe, directory)
    others = []
    try:
        first.expect("resize", x=WIDTH, y=HEIGHT)
        shows(first, screen, 0x3366CC)
        shows(first, screen, 0xCC6633)
        screen.takes_keys()
        screen.points(100, 50)
        event = after(first, "motion")
        while (event["x"], event["y"]) != ("100", "50"):
            event = after(first, "motion")
        for number, button in ((1, 1), (3, 3), (2, 2)):
            screen.clicks(number)
            assert after(first, "down")["button"] == str(button)
            assert after(first, "up")["button"] == str(button)
        screen.clicks(5)
        assert after(first, "wheel")["button"] == "5"
        screen.clicks(4)
        assert after(first, "wheel")["button"] == "4"
        for code, typed in ((30, b"a"), (2, b"1"), (57, b" ")):
            screen.types(code)
            event = after(first, "key")
            assert event["typed"] == typed, event
        screen.types(105)
        assert after(first, "key")["key"] == "257"
        assert not [line for line in first.log if "keyboard_map" in line or "connection" in line], first.log
        # from one window to another
        first.told(TEXT, 200000)
        first.told(OWN, CLIPBOARD)
        after(first, "asked")
        first.quiet_turn()
        second = InWeston(exe, directory)
        others.append(second)
        second.expect("resize", x=WIDTH, y=HEIGHT)
        shows(second, screen, 0x118844)
        # the keyboard is there, and with it what is offered
        screen.types(30)
        assert after(second, "key")["typed"] == b"a"
        second.told(PASTE, CLIPBOARD)
        pasted, end = None, time.monotonic() + 10
        while pasted is None:
            assert time.monotonic() < end, "no paste"
            # the first window is asked for the contents: by the second, and by Weston, which keeps them
            if first.told(PENDING) != "pending=0":
                first.next()
            if second.told(PENDING) != "pending=0":
                event = second.next()
                pasted = event if event["event"] == "told" else None
        assert (pasted["bytes"], pasted["sum"]) == ("200000", str(digest(text(200000)))), pasted
        second.ends()
        # the compositor ends, and the window with it
        compositor.terminate()
        compositor.wait(10)
        after(first, "close")
        assert first.log[-1] == "event=connection status=lost reason=closed fallback=window_closes", first.log
        first.ends()
        print("weston:", *first.log[:-1], sep="\n  ")
    finally:
        for window in (first, *others):
            window.close()


def main():
    exe, weston = os.path.abspath(sys.argv[1]), (sys.argv[2:] or [""])[0]
    if not weston or not os.path.exists(weston):
        print("event=weston status=skipped reason=no_weston")
        return ABSENT
    screen = Screen(exe)
    if not screen.dpy:
        print("event=weston status=skipped reason=no_display")
        return ABSENT
    if not screen.xt:
        print("event=weston status=skipped reason=no_libxtst")
        return ABSENT
    with tempfile.TemporaryDirectory(prefix="wl") as directory:
        os.chmod(directory, 0o700)
        with open(os.path.join(directory, "log"), "wb") as log:
            environment = {k: v for k, v in os.environ.items() if k != "WAYLAND_DISPLAY"}
            compositor = subprocess.Popen(
                [weston, "--no-config", "--backend=x11", "--shell=kiosk", "--renderer=pixman", "--socket=in-weston",
                 "--idle-time=0", f"--width={WIDTH}", f"--height={HEIGHT}"],
                env={**environment, "XDG_RUNTIME_DIR": directory}, stdout=log, stderr=log)
            try:
                until(lambda: compositor.poll() is not None or
                      (screen.appeared() and os.path.exists(os.path.join(directory, "in-weston"))), "Weston")
                assert compositor.poll() is None, "Weston ended"
                check(exe, screen, directory, compositor)
            except AssertionError:
                sys.stdout.write(pathlib.Path(directory, "log").read_text(errors="replace"))
                raise
            finally:
                if compositor.poll() is None:
                    compositor.terminate()
                    try:
                        compositor.wait(10)
                    except subprocess.TimeoutExpired:
                        compositor.kill()
                        compositor.wait()
    print("event=weston status=passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
