"""The X11 window (src/win_x11) as another program on the same display sees it: what it tells the window
manager, every event sent to it, its selections asked for in every form, the answers it is given, what
ends a wait, a request the server refuses, and the end.

usage: verify_x11_window.py <x11_window_contracts> [transcript file]
"""
import ctypes
import os
import re
import signal
import subprocess
import sys
import time
from ctypes import byref, c_char, c_char_p, c_int, c_long, c_ubyte, c_uint, c_ulong, c_void_p, sizeof

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import xlib  # noqa: E402  (tests/support/xlib.py)

TEXT, IMAGE = 6, 7
CLIPBOARD, PRIMARY = 0, 1
PNG = b"\x89PNG\r\n\x1a\n"
PASTE_ROOM = 4194305            # INGRESS_PASTE_MAX_BYTES of src/ingress/ingress.sats
PASTE_READ = 4 * (1 << 20)      # what one read of a property asks for
KEY_PRESS, KEY_RELEASE, BUTTON_PRESS, BUTTON_RELEASE, MOTION, FOCUS_IN, EXPOSE = 2, 3, 4, 5, 6, 9, 12
MAP_NOTIFY, CONFIGURE, SELECTION_CLEAR, SELECTION_REQUEST, SELECTION_NOTIFY, CLIENT = 19, 22, 29, 30, 31, 33
SHIFT, LOCK, CONTROL, MOD1 = 1, 2, 4, 8


class Head(ctypes.Structure):
    _fields_ = [("type", c_int), ("serial", c_ulong), ("send_event", c_int), ("display", c_void_p),
                ("window", c_ulong)]


class Pointed(ctypes.Structure):    # a key, button or motion event
    _fields_ = [("head", Head), ("root", c_ulong), ("subwindow", c_ulong), ("time", c_ulong), ("x", c_int),
                ("y", c_int), ("x_root", c_int), ("y_root", c_int), ("state", c_uint), ("detail", c_uint),
                ("same_screen", c_int)]


class Configured(ctypes.Structure):
    _fields_ = [("head", Head), ("window", c_ulong), ("x", c_int), ("y", c_int), ("width", c_int),
                ("height", c_int), ("border", c_int), ("above", c_ulong), ("override", c_int)]


class Exposed(ctypes.Structure):
    _fields_ = [("head", Head), ("x", c_int), ("y", c_int), ("width", c_int), ("height", c_int), ("count", c_int)]


class Message(ctypes.Structure):
    _fields_ = [("head", Head), ("message_type", c_ulong), ("format", c_int), ("words", c_long * 5)]


class Requested(ctypes.Structure):
    _fields_ = [("type", c_int), ("serial", c_ulong), ("send_event", c_int), ("display", c_void_p),
                ("owner", c_ulong), ("requestor", c_ulong), ("selection", c_ulong), ("target", c_ulong),
                ("property", c_ulong), ("time", c_ulong)]


class Told(ctypes.Structure):
    _fields_ = [("type", c_int), ("serial", c_ulong), ("send_event", c_int), ("display", c_void_p),
                ("requestor", c_ulong), ("selection", c_ulong), ("target", c_ulong), ("property", c_ulong),
                ("time", c_ulong)]


class Event(ctypes.Union):
    _fields_ = [("type", c_int), ("head", Head), ("pointed", Pointed), ("configured", Configured),
                ("exposed", Exposed), ("message", Message), ("requested", Requested), ("told", Told),
                ("pad", c_long * 24)]


class SizeHints(ctypes.Structure):
    _fields_ = [("flags", c_long), ("numbers", c_int * 32)]


class ClassHint(ctypes.Structure):
    _fields_ = [("name", c_char_p), ("kind", c_char_p)]


class Client:
    """This side of the display: a window of its own that asks and is asked."""

    def __init__(self, exe):
        self.x = x = xlib.load(exe)
        for name in ("XOpenDisplay", "XGetSelectionOwner", "XCreateSimpleWindow", "XDefaultRootWindow", "XInternAtom",
                     "XGetAtomName", "XStringToKeysym"):
            getattr(x, name).restype = c_void_p if name == "XOpenDisplay" else c_ulong
        x.XGetAtomName.restype = c_char_p
        x.XKeysymToKeycode.restype = c_ubyte
        x.XKeysymToKeycode.argtypes = [c_void_p, c_ulong]
        self.dpy = x.XOpenDisplay(None)
        if not self.dpy:
            return
        self.dpy = c_void_p(self.dpy)
        # a request that comes to a window that is gone by then is no fault here
        self.quiet = ctypes.CFUNCTYPE(c_int, c_void_p, c_void_p)(lambda *_: 0)
        x.XSetErrorHandler(self.quiet)
        self.win = self.window()

    def window(self):
        root = c_ulong(self.x.XDefaultRootWindow(self.dpy))
        return c_ulong(self.x.XCreateSimpleWindow(self.dpy, root, 0, 0, 1, 1, 0, c_ulong(0), c_ulong(0)))

    def atom(self, name):
        return c_ulong(self.x.XInternAtom(self.dpy, name.encode(), 0))

    def sync(self):
        self.x.XSync(self.dpy, 0)

    def send(self, win, event):
        event.head.window = win if event.type not in (SELECTION_NOTIFY,) else event.head.window
        assert self.x.XSendEvent(self.dpy, c_ulong(win), 0, c_long(0), byref(event))
        self.sync()

    def wait_for(self, kind, seconds=10):
        """The next event of the kind sent to this window."""
        event, end = Event(), time.monotonic() + seconds
        while time.monotonic() < end:
            if self.x.XCheckTypedWindowEvent(self.dpy, self.win, kind, byref(event)):
                return event
            time.sleep(0.002)
        raise AssertionError(f"no event {kind}")

    def property(self, win, name, delete=1):
        """(type, format, bytes) of a property: items of 32 bits stand in longs."""
        kind, form, count, rest, data = c_ulong(), c_int(), c_ulong(), c_ulong(), c_void_p()
        self.x.XGetWindowProperty(self.dpy, c_ulong(win), name, c_long(0), c_long(1 << 23), delete, c_ulong(0),
                                  byref(kind), byref(form), byref(count), byref(rest), byref(data))
        size = count.value * {0: 0, 8: 1, 16: 2, 32: sizeof(c_long)}[form.value]
        content = ctypes.string_at(data, size) if data else b""
        if data:
            self.x.XFree(data)
        return kind.value, form.value, content

    def put(self, win, prop, kind, form, content):
        count = len(content) // {8: 1, 16: 2, 32: sizeof(c_long)}[form]
        self.x.XChangeProperty(self.dpy, c_ulong(win), prop, kind, form, 0, content, count)


class Runner:
    """The program with the window."""

    def __init__(self, exe, transcript, fds=()):
        self.log = transcript
        self.process = subprocess.Popen([exe], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                        pass_fds=fds, env={**os.environ, "LC_ALL": "C"})
        self.first = self.line()

    def line(self):
        said = self.process.stdout.readline().decode().rstrip("\n")
        self.log.append(re.sub(r"^window=\d+", "window=here", said))
        return said

    def ask(self, what, number=0):
        self.process.stdin.write(f"{what} {number}\n".encode())
        self.process.stdin.flush()

    def told(self, what, number=0):
        self.ask(what, number)
        return self.line()

    def next(self):
        """The next event there is, as a dictionary of its words."""
        assert self.told(1, 10000) == "ready=1", self.log[-1]
        said = self.told(2)
        words, _, typed = said.partition(" typed=")
        fields = dict(word.split("=") for word in words.split())
        if typed:
            fields["typed"] = bytes(int(b) for b in typed.split()[1:])
        return fields

    def drain(self):
        """Nothing is there afterwards: the window is quiet for a tenth of a second."""
        while self.told(1, 100) != "ready=0":
            self.told(3)
        self.log[:] = [line for line in self.log if not line.startswith(("ready=", "taken="))]


def check_manager(client, win):
    x, count = client.x, c_int()
    protocols, hint, size, supplied, name = ctypes.POINTER(c_ulong)(), ClassHint(), SizeHints(), c_long(), c_char_p()
    assert x.XGetWMProtocols(client.dpy, c_ulong(win), byref(protocols), byref(count))
    assert protocols[:count.value] == [client.atom("WM_DELETE_WINDOW").value]
    assert x.XGetClassHint(client.dpy, c_ulong(win), byref(hint))
    assert (hint.name, hint.kind) == (b"anthracite", b"Anthracite"), (hint.name, hint.kind)
    assert x.XGetWMNormalHints(client.dpy, c_ulong(win), byref(size), byref(supplied))
    # PMinSize, and x, y, width, height before the least width and height
    assert (size.flags, size.numbers[4], size.numbers[5]) == (1 << 4, 640, 400), (size.flags, size.numbers[:8])
    assert x.XFetchName(client.dpy, c_ulong(win), byref(name)) and name.value == b"Anthracite", name.value
    attributes = (c_ubyte * 512)()
    assert x.XGetWindowAttributes(client.dpy, c_ulong(win), byref(attributes))
    masks = ctypes.cast(ctypes.addressof(attributes) + event_mask_place(), ctypes.POINTER(c_long))[0]
    # exposure, key press and release, button press and release, motion, structure, focus, property
    assert masks == 1 << 15 | 1 << 0 | 1 << 1 | 1 << 2 | 1 << 3 | 1 << 6 | 1 << 17 | 1 << 21 | 1 << 22, hex(masks)


def event_mask_place():
    """all_event_masks of XWindowAttributes."""
    class Attributes(ctypes.Structure):
        _fields_ = [("places", c_int * 5), ("visual", c_void_p), ("root", c_ulong), ("kinds", c_int * 4),
                    ("planes", c_ulong), ("pixel", c_ulong), ("save_under", c_int), ("colormap", c_ulong),
                    ("installed", c_int), ("state", c_int), ("masks", c_long)]
    return Attributes.masks.offset


def pointed(kind, detail, state=0, x=11, y=-7):
    event = Event()
    event.type = kind
    event.pointed.x, event.pointed.y, event.pointed.state, event.pointed.detail = x, y, state, detail
    event.pointed.same_screen = 1
    return event


def expect(fields, **wanted):
    whole = {"event": "none", "x": 0, "y": 0, "button": 0, "mods": 0, "key": 0, "letter": 0, **wanted}
    got = {k: (v if k in ("event", "typed") else int(v)) for k, v in fields.items()}
    assert got == whole, (got, whole)


def check_pointer(client, runner, win):
    held = SHIFT | LOCK | CONTROL | 1 << 8
    for button in range(1, 10):
        client.send(win, pointed(BUTTON_PRESS, button, held))
        kind = "down" if button < 4 else "wheel" if button < 6 else None
        said = dict(x=11, y=-7, mods=SHIFT | CONTROL, button=button)
        expect(runner.next(), **(dict(event=kind, **said) if kind else {}))
        client.send(win, pointed(BUTTON_RELEASE, button, held))
        expect(runner.next(), **(dict(event="up", **said) if button < 4 else {}))
    client.send(win, pointed(MOTION, 0, MOD1, 32767, -32768))
    expect(runner.next(), event="motion", x=32767, y=-32768, mods=MOD1)


def check_others(client, runner, win):
    for count, kind in ((2, "none"), (0, "expose")):
        event = Event()
        event.type = EXPOSE
        event.exposed.count = count
        client.send(win, event)
        expect(runner.next(), event=kind)
    event = Event()
    event.type = CONFIGURE
    event.configured.window, event.configured.width, event.configured.height = win, 801, 603
    client.send(win, event)
    expect(runner.next(), event="resize", x=801, y=603)
    for kind in (KEY_RELEASE, FOCUS_IN, MAP_NOTIFY):
        event = Event()
        event.type = kind
        client.send(win, event)
        expect(runner.next())
    for word, kind in (("WM_TAKE_FOCUS", "none"), ("WM_DELETE_WINDOW", "close")):
        event = Event()
        event.type = CLIENT
        event.message.message_type, event.message.format = client.atom("WM_PROTOCOLS").value, 32
        event.message.words[0] = client.atom(word).value
        client.send(win, event)
        expect(runner.next(), event=kind)


# A key by its symbol, what is held with it, and what comes of it: the key, the letter, the bytes.
KEYS = [("a", 0, 97, 97, b"a"), ("a", SHIFT, 97, 97, b"A"), ("a", CONTROL, 97, 97, b"\x01"), ("a", MOD1, 97, 97, b"a"),
        ("7", 0, 55, 55, b"7"), ("space", 0, 32, 0, b" "), ("Return", 0, 265, 0, b"\r"), ("Tab", 0, 266, 0, b"\t"),
        ("Escape", 0, 267, 0, b"\x1b"), ("BackSpace", 0, 261, 0, b"\b"), ("Delete", 0, 262, 0, b"\x7f"),
        ("Left", 0, 257, 0, b""), ("Right", 0, 258, 0, b""), ("Up", 0, 259, 0, b""), ("Down", 0, 260, 0, b""),
        ("Home", 0, 263, 0, b""), ("End", 0, 264, 0, b""), ("Prior", 0, 268, 0, b""), ("Next", 0, 269, 0, b""),
        ("F1", 0, 272, 0, b""), ("F12", 0, 283, 0, b""), ("Shift_L", 0, 0, 0, b"")]


def check_keys(client, runner, win):
    for name, state, key, letter, typed in KEYS:
        code = client.x.XKeysymToKeycode(client.dpy, c_ulong(client.x.XStringToKeysym(name.encode())))
        assert code, name
        client.send(win, pointed(KEY_PRESS, code, state))
        expect(runner.next(), event="key", x=11, y=-7, mods=state, key=key, letter=letter, typed=typed)


# Keys the keyboard of the display lacks, put on codes it leaves free, and what they type one after another
# without an input method: letters of Turkish, a dead accent and the letter it goes to, one that stands for itself.
# A key of a sequence that is not at its end is no event of the program.
TYPED = [("scedilla", "ş"), ("idotless", "ı"), ("gbreve", "ğ"), ("dead_circumflex", ""), ("a", "â"),
         ("Arabic_beh", "ب"), ("dead_diaeresis", ""), ("dead_diaeresis", "¨"), ("a", "a"), ("EuroSign", "€")]


def check_typed(client, runner, win):
    x, names = client.x, sorted({name for name, _ in TYPED if name != "a"})
    low, high, width = c_int(), c_int(), c_int()
    x.XDisplayKeycodes(client.dpy, byref(low), byref(high))
    x.XGetKeyboardMapping.restype = ctypes.POINTER(c_ulong)
    count = high.value - low.value + 1
    held = x.XGetKeyboardMapping(client.dpy, c_ubyte(low.value), count, byref(width))
    rows = [held[n * width.value:(n + 1) * width.value] for n in range(count)]
    free = [low.value + n for n, row in enumerate(rows) if not any(row)][:len(names)]
    assert len(free) == len(names), free
    codes = {"a": x.XKeysymToKeycode(client.dpy, c_ulong(x.XStringToKeysym(b"a")))}

    def assign(code, symbol):
        row = (c_ulong * width.value)(*[symbol] * min(width.value, 2))
        x.XChangeKeyboardMapping(client.dpy, code, width.value, row, 1)

    try:
        for code, name in zip(free, names):
            symbol = x.XStringToKeysym(name.encode())
            assert symbol, name
            assign(code, symbol)
            codes[name] = code
        x.XSync(client.dpy, 0)
        runner.drain()
        for name, text in TYPED:
            client.send(win, pointed(KEY_PRESS, codes[name]))
            told = runner.next()
            assert (told["event"], told.get("typed", b"")) == ("key" if text else "none", text.encode()), (name, told)
    finally:
        for code in free:
            assign(code, 0)
        x.XSync(client.dpy, 0)
        runner.drain()


def pattern(count):
    return bytes(32 + n % 95 for n in range(count, 0, -1))


def digest(content):
    total = 0
    for byte in content:
        total = (total * 31 + byte) % 65521
    return total


FORMS = ["UTF8_STRING", "STRING", "TEXT", "text/plain", "text/plain;charset=utf-8", "text/plain;charset=UTF-8"]


def ask_for(client, runner, selection, target, prop):
    """What a program that asks for the selection is told, and what stands in the property then."""
    client.x.XConvertSelection(client.dpy, client.atom(selection), client.atom(target), prop, client.win, c_ulong(0))
    client.sync()
    expect(runner.next(), event="asked")
    told = client.wait_for(SELECTION_NOTIFY).told
    assert (told.selection, told.target) == (client.atom(selection).value, client.atom(target).value)
    return told.property, client.property(client.win.value, c_ulong(told.property)) if told.property else None


def longs(content):
    return list((c_ulong * (len(content) // sizeof(c_ulong))).from_buffer_copy(content))


def offer(runner, selection):
    """The window owns the selection when this returns: the question after it takes the offer along."""
    runner.told(4, selection)
    owned = ("clipboard", "primary")[selection]
    assert f"{owned}=true" in runner.told(11), runner.log[-1]


def check_offers(client, runner, selection, content, image):
    prop, atom = client.atom("ANTH_TEST"), lambda name: client.atom(name).value
    forms = ["image/png"] if image else FORMS
    where, (kind, form, listed) = ask_for(client, runner, selection, "TARGETS", prop)
    assert (where, kind, form) == (prop.value, atom("ATOM"), 32)
    assert longs(listed) == [atom(name) for name in ["TARGETS", "TIMESTAMP", *forms]]
    _, (kind, form, when) = ask_for(client, runner, selection, "TIMESTAMP", prop)
    assert (kind, form, len(longs(when))) == (atom("INTEGER"), 32, 1)
    for name in [*FORMS, "image/png", "MULTIPLE", "ANTH_NO_SUCH_FORM"]:
        where, found = ask_for(client, runner, selection, name, prop)
        if name in forms:
            kind = name if name in ("STRING", "image/png") else "UTF8_STRING"
            assert (where, found[:2]) == (prop.value, (atom(kind), 8)), (name, where, found[:2])
            assert found[2] == content, (name, len(found[2]), len(content))
        else:
            assert (where, found) == (0, None), (name, where)
    # an old program names no property: the answer is in the one named as the form
    where, found = ask_for(client, runner, selection, forms[0], c_ulong(0))
    assert where == atom(forms[0]) and found[2] == content


def check_selections(client, runner):
    for number, selection in ((CLIPBOARD, "CLIPBOARD"), (PRIMARY, "PRIMARY")):
        offer(runner, number)
        for count in (0, 1, 7, 100000):
            assert runner.told(TEXT, count) == f"contents={count}"
            check_offers(client, runner, selection, pattern(count), False)
        for count in (0, 5000):
            assert runner.told(IMAGE, count) == f"contents={count + 8}"
            check_offers(client, runner, selection, PNG + pattern(count), True)
    assert runner.told(11) == "stopped=false running=true clipboard=true primary=true", runner.log[-1]


def check_lost(client, runner):
    client.x.XSetSelectionOwner(client.dpy, client.atom("CLIPBOARD"), client.win, c_ulong(0))
    client.sync()
    expect(runner.next(), event="lost")
    assert runner.told(11) == "stopped=false running=true clipboard=false primary=true", runner.log[-1]


def paste(client, runner, kind, form, content):
    """The window asks for the clipboard, which is this program's: None is a refusal."""
    runner.told(5, CLIPBOARD)
    runner.told(11)     # a question to the server: the one before goes out with it
    asked = client.wait_for(SELECTION_REQUEST).requested
    assert asked.target == client.atom("UTF8_STRING").value and asked.property == client.atom("ANTHRACITE_SEL").value
    answer = Event()
    answer.type = SELECTION_NOTIFY
    answer.told.requestor, answer.told.selection, answer.told.target = asked.requestor, asked.selection, asked.target
    answer.told.time = asked.time
    if content is not None:
        client.put(asked.requestor, c_ulong(asked.property), client.atom(kind), form, content)
        answer.told.property = asked.property
    client.send(asked.requestor, answer)
    said = runner.next()
    while said["event"] == "none":      # the property that changed
        said = runner.next()
    left = client.property(asked.requestor, c_ulong(asked.property), delete=1)[2]
    assert said["event"] == "told"
    return int(said["bytes"]), int(said["sum"]), len(left)


def check_pastes(client, runner):
    runner.log.append("pastes")
    client.x.XSetSelectionOwner(client.dpy, client.atom("CLIPBOARD"), client.win, c_ulong(0))
    for count in (0, 1, 5, 100000, PASTE_READ):
        content = pattern(count)
        assert paste(client, runner, "UTF8_STRING", 8, content) == (count, digest(content), 0), count
    # more than one read takes: the start of it, and the rest is left in the property
    content = pattern(PASTE_READ + 9)
    assert paste(client, runner, "UTF8_STRING", 8, content) == (PASTE_READ, digest(content[:PASTE_READ]), len(content))
    shorts = pattern(4000)
    assert paste(client, runner, "INTEGER", 16, shorts) == (4000, digest(shorts), 0)
    # items of 32 bits stand in longs: what is taken is as many bytes as were sent
    words = bytes((c_long * 300)(*range(7, 307)))
    assert paste(client, runner, "INTEGER", 32, words) == (1200, digest(words[:1200]), 0)
    assert paste(client, runner, "UTF8_STRING", 8, None) == (0, 0, 0)


def cpu_seconds(pid):
    fields = open(f"/proc/{pid}/stat").read().rsplit(")", 1)[1].split()
    return (int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK")


def timed(runner, ms):
    start = time.monotonic()
    said = runner.told(1, ms)
    return said, time.monotonic() - start


def check_waits(client, runner, win, pipe):
    runner.drain()
    said, took = timed(runner, 300)
    assert said == "ready=0" and took >= 0.29, (said, took)
    ours, theirs = pipe
    assert runner.told(9, theirs) == f"wake={theirs}"
    said, took = timed(runner, 200)
    assert said == "ready=0" and took >= 0.19, (said, took)
    # a long wait takes no time of the processor
    before = cpu_seconds(runner.process.pid)
    assert timed(runner, 1000)[0] == "ready=0"
    assert cpu_seconds(runner.process.pid) - before <= 0.02
    # news of the other descriptor ends a wait without end, and is there until it is read
    runner.ask(1, -1)
    time.sleep(0.2)
    os.write(ours, b"!")
    assert runner.line() == "ready=1"
    assert timed(runner, 5000)[0] == "ready=1"
    client.send(win, pointed(MOTION, 0))
    assert int(runner.told(1, 5000).split("=")[1]) >= 1
    expect(runner.next(), event="motion", x=11, y=-7)
    assert os.read(theirs, 10) == b"!"
    assert timed(runner, 100)[0] == "ready=0"
    # and one of the window does as well
    runner.ask(1, -1)
    time.sleep(0.2)
    client.send(win, pointed(MOTION, 0))
    assert runner.line() == "ready=1"
    expect(runner.next(), event="motion", x=11, y=-7)


def check_broken_wake(client, runner, win, pipe):
    """The other end is gone: that is told once, and the waits after it sleep."""
    os.close(pipe[0])
    assert timed(runner, 5000)[0] == "ready=1"
    said, took = timed(runner, 300)
    assert said == "ready=0" and took >= 0.29, (said, took)
    client.send(win, pointed(MOTION, 0))
    expect(runner.next(), event="motion", x=11, y=-7)
    # a number that is no descriptor of the program
    assert runner.told(9, 1000) == "wake=1000"
    assert timed(runner, 5000)[0] == "ready=1"
    said, took = timed(runner, 300)
    assert said == "ready=0" and took >= 0.29, (said, took)


def check_refused(client, runner):
    """The one who asked is gone before the answer: the server refuses it, and the program goes on."""
    offer(runner, CLIPBOARD)
    runner.told(TEXT, 10)
    gone = client.window()
    client.x.XConvertSelection(client.dpy, client.atom("CLIPBOARD"), client.atom("UTF8_STRING"), client.atom("ANTH_TEST"),
                               gone, c_ulong(0))
    client.x.XDestroyWindow(client.dpy, gone)
    client.sync()
    expect(runner.next(), event="asked")
    assert runner.told(11).startswith("stopped=false"), runner.log[-1]


# BadWindow of ChangeProperty and of SendEvent
REFUSALS = [b"event=x_error status=failed error_code=3 request_code=%d" % request for request in (18, 25)]


def check_signal(runner):
    assert runner.told(10) == "signals=watched"
    runner.ask(1, -1)
    time.sleep(0.2)
    runner.process.send_signal(signal.SIGTERM)
    assert runner.line() == "ready=0"
    assert runner.told(11).startswith("stopped=true running=false"), runner.log[-1]
    assert timed(runner, 5000)[0] == "ready=0"
    assert runner.told(3) == "taken=0"


def check_end(runner, errors):
    assert runner.told(12) == "end=asked"
    assert runner.line() == "live=0"
    out, err = runner.process.communicate(timeout=30)
    assert (runner.process.returncode, out) == (0, b""), (runner.process.returncode, out)
    assert err.splitlines() == errors, err


def main():
    exe, log = sys.argv[1], []
    if ":0" == os.environ.get("DISPLAY", "").split(".")[0]:
        print("SKIP: not on the display of the desktop")
        return 77
    client = Client(exe)
    if not client.dpy:
        print("SKIP: no display to open a window on")
        return 77
    pipe = os.pipe()[::-1]
    runner = Runner(exe, log, fds=(pipe[1],))
    win = int(re.match(r"window=(\d+) w=1100 h=720$", runner.first).group(1))
    runner.drain()
    check_manager(client, win)
    check_pointer(client, runner, win)
    check_others(client, runner, win)
    for method in ("none", "asked"):
        log.append(f"keys method={method}")
        if method == "asked":
            assert runner.told(8) == "input=asked"
            runner.drain()
        check_keys(client, runner, win)
        if method == "none":
            check_typed(client, runner, win)
    check_selections(client, runner)
    check_lost(client, runner)
    check_pastes(client, runner)
    check_refused(client, runner)
    if len(sys.argv) > 2:
        open(sys.argv[2], "w").write("\n".join(log) + "\n")
    check_waits(client, runner, win, pipe)
    check_broken_wake(client, runner, win, pipe)
    check_signal(runner)
    check_end(runner, REFUSALS)
    print("event=x11_window_contracts status=ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
