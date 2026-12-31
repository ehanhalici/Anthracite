"""A display of its own that hands everything on to a real X server and keeps a list of what the program
asks: the requests of the X11 protocol, those that put an image or copy an area with the place and the size
of it.

The program is started with the path of the tap's socket as its DISPLAY.
"""
import os
import re
import selectors
import socket
import struct
import threading

PUT_IMAGE, COPY_AREA = 72, 62
BODY = {PUT_IMAGE: 20, COPY_AREA: 24}   # the bytes of a request that are read, after its length


class Requests:
    """The byte stream of one client, cut into its requests as it comes."""

    def __init__(self):
        self.seen, self.bytes = [], 0
        self.head, self.skip, self.is_set_up = b"", 0, False

    def feed(self, chunk):
        self.bytes += len(chunk)
        while chunk:
            if self.skip:
                taken = min(self.skip, len(chunk))
                self.skip -= taken
                chunk = chunk[taken:]
                continue
            room = self.wanted() - len(self.head)
            self.head += chunk[:room]
            chunk = chunk[room:]
            if len(self.head) == self.wanted():
                self.take()

    def wanted(self):
        """How many bytes of the request there have to be before it is read."""
        head = self.head
        if not self.is_set_up:
            return 12
        if len(head) < 4:
            return 4
        is_long = head[2:4] == b"\0\0"
        return (8 if is_long else 4) + BODY.get(head[0], 0)

    def take(self):
        head, self.head = self.head, b""
        if not self.is_set_up:
            assert head[:1] == b"l", "a client that puts the lowest byte first"
            name, data = struct.unpack("<HH", head[6:10])
            self.skip, self.is_set_up = (name + 3 & ~3) + (data + 3 & ~3), True
            return
        short, = struct.unpack("<H", head[2:4])
        words = short or struct.unpack("<I", head[4:8])[0]
        self.skip = 4 * words - len(head)
        if head[0] == PUT_IMAGE:
            into, _, w, h, x, y, pad, depth = struct.unpack("<IIHHhhBBxx", head[-20:])
            self.seen.append(dict(put=into, x=x, y=y, w=w, h=h, depth=depth, form=head[1], bytes=self.skip))
        elif head[0] == COPY_AREA:
            out_of, into, _, from_x, from_y, x, y, w, h = struct.unpack("<IIIhhhhHH", head[-24:])
            self.seen.append(dict(copy=out_of, into=into, start=(from_x, from_y), x=x, y=y, w=w, h=h))
        else:
            self.seen.append(head[0])


class Tap:
    """One client between its socket at path and the server of DISPLAY."""

    def __init__(self, path, display):
        self.path, self.requests = path, Requests()
        self.listener = socket.socket(socket.AF_UNIX)
        self.listener.bind(path)
        self.listener.listen(1)
        number = re.fullmatch(r":(\d+)(?:\.\d+)?", display)
        assert number, f"a display of this machine: {display}"
        self.server = socket.socket(socket.AF_UNIX)
        place = f"/tmp/.X11-unix/X{number[1]}"
        try:        # as Xlib does: the name without a file first, which nobody who tidies up /tmp takes away
            self.server.connect("\0" + place)
        except OSError:
            self.server.connect(place)
        self.thread = threading.Thread(target=self.run, daemon=True)
        self.thread.start()

    def run(self):
        client, _ = self.listener.accept()
        other = {client: self.server, self.server: client}
        waiting = selectors.DefaultSelector()
        for end in other:
            waiting.register(end, selectors.EVENT_READ)
        while True:
            for key, _ in waiting.select():
                try:
                    chunk = key.fileobj.recv(1 << 20)
                except ConnectionResetError:
                    chunk = b""
                if not chunk:
                    client.close()
                    self.server.close()
                    return
                if key.fileobj is client:
                    self.requests.feed(chunk)
                try:
                    other[key.fileobj].sendall(chunk)
                except BrokenPipeError:
                    pass

    def taken(self):
        """What was asked since this was called last; the program waits for an answer meanwhile."""
        seen, self.requests.seen = self.requests.seen, []
        return seen

    def close(self):
        self.listener.close()
        os.unlink(self.path)
