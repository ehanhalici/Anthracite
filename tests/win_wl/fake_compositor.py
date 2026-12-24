"""A Wayland compositor for the tests of the window (src/win_wl): it shows nothing, but reads the protocol from
its own description (tests/win_wl/protocol), so what the window sends is held against the protocol and not
against the program's idea of it. Every request is taken apart argument by argument, and every rule of the
protocol that the window could break by its own fault ends the test with its name.

It runs in the test's own process: Compositor.turn() takes what has come and sends what waits, without waiting."""
import array
import mmap
import os
import pathlib
import select
import socket
import struct
import xml.etree.ElementTree as ElementTree

PROTOCOL = pathlib.Path(__file__).parent / "protocol"
SERVER_IDS = 0xFF000000
EVERYTHING = {
    "wl_compositor": 6, "wl_shm": 2, "xdg_wm_base": 6, "wl_seat": 9, "wl_output": 4, "wl_data_device_manager": 3,
    "zwp_primary_selection_device_manager_v1": 1, "zxdg_decoration_manager_v1": 1, "wp_viewporter": 1,
    "wp_fractional_scale_manager_v1": 1, "wp_cursor_shape_manager_v1": 1, "zwp_linux_dmabuf_v1": 5,
}


class Broken(AssertionError):
    """The client broke the protocol."""


def rule(holds, *words):
    if not holds:
        raise Broken(" ".join(str(w) for w in words))


class Message:
    def __init__(self, node):
        self.name, self.since = node.get("name"), int(node.get("since", 1))
        self.destroys = node.get("type") == "destructor"
        self.args = [(a.get("type"), a.get("name"), a.get("interface"), a.get("allow-null") == "true")
                     for a in node.findall("arg")]


class Interface:
    def __init__(self, node):
        self.name, self.version = node.get("name"), int(node.get("version"))
        self.requests = [Message(m) for m in node.findall("request")]
        self.events = {m.get("name"): (i, Message(m)) for i, m in enumerate(node.findall("event"))}


def interfaces():
    found = {}
    for path in sorted(PROTOCOL.glob("*.xml")):
        for node in ElementTree.parse(path).getroot().findall("interface"):
            found[node.get("name")] = Interface(node)
    return found


FACES = interfaces()


class Thing:
    """An object of the connection, and what the compositor keeps of it."""

    def __init__(self, face, number, version):
        self.face, self.id, self.version, self.alive = FACES[face], number, version, True

    def __repr__(self):
        return f"{self.face.name}#{self.id}"


class Compositor:
    def __init__(self, directory, offered=None, **ways):
        self.offered = dict(EVERYTHING if offered is None else offered)
        self.name = "wayland-test"
        self.listener = self.link = None
        self.listen(os.path.join(directory, self.name))
        self.things, self.dead, self.next_id, self.free = {1: Thing("wl_display", 1, 1)}, {}, 2, set()
        self.next_server_id = SERVER_IDS
        self.came, self.fds, self.waiting = b"", [], []
        self.serial, self.input_serials, self.enter_serial = 100, set(), None
        # how it behaves: the first size of the window, the scales, how many bytes go out in one piece, and
        # whether the buffers shown before are given back at once
        self.size, self.states = (0, 0), []
        self.output_scale, self.preferred_scale, self.fraction = 1, None, None
        self.decoration = 2
        self.piece, self.gives_back, self.reads, self.answers = None, True, True, True
        self.card, self.imports = None, True
        self.__dict__.update(ways)
        # what it was told
        self.binds, self.frames, self.held, self.offers, self.requests = {}, [], [], [], []
        self.title = self.app_id = self.least = self.cursor = self.shape = None
        self.selection = {"clipboard": None, "primary": None}
        self.pongs, self.syncs = [], 0
        self.closed_by_client = False

    # ---- The socket ----

    def listen(self, path):
        self.listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.listener.bind(path)
        self.listener.listen(1)

    def close(self):
        for end in (self.listener, self.link):
            if end is not None:
                end.close()
        for fd in self.fds:
            os.close(fd)
        self.fds = []

    def turn(self, wait=0.0, beside=()):
        """Everything that can go on now does; at most wait seconds go by before something does, here or at one
        of the descriptors beside."""
        if self.link is None:
            ready, _, _ = select.select([self.listener, *beside], [], [], wait)
            if self.listener not in ready:
                return
            self.link, _ = self.listener.accept()
            self.link.setblocking(False)
        reading = [self.link] if self.reads and not self.closed_by_client else []
        select.select([*reading, *beside], [self.link] if self.waiting else [], [], wait)
        self.flush()
        while self.reads and not self.closed_by_client and self.receive():
            self.take()
        self.flush()

    def receive(self):
        try:
            data, beside, flags, _ = self.link.recvmsg(65536, socket.CMSG_SPACE(4 * 253))
        except BlockingIOError:
            return False
        except ConnectionResetError:
            self.closed_by_client = True
            return False
        for level, kind, content in beside:
            if (level, kind) == (socket.SOL_SOCKET, socket.SCM_RIGHTS):
                numbers = array.array("i")
                numbers.frombytes(content[:len(content) // 4 * 4])
                self.fds += numbers
                rule(len(numbers) <= 28, "more than 28 descriptors with one message")
        rule(not flags & socket.MSG_CTRUNC, "descriptors were cut off")
        self.came += data
        if not data:
            self.closed_by_client = True
        return bool(data)

    def flush(self):
        while self.waiting and self.link is not None:
            data, fds = self.waiting[0]
            piece = data if self.piece is None else data[:self.piece]
            beside = [(socket.SOL_SOCKET, socket.SCM_RIGHTS, array.array("i", fds))] if fds else []
            try:
                sent = self.link.sendmsg([piece], beside, socket.MSG_NOSIGNAL)
            except BlockingIOError:
                return
            except (BrokenPipeError, ConnectionResetError):
                self.waiting.clear()
                return
            for fd in fds:
                os.close(fd)
            if sent == len(data):
                self.waiting.pop(0)
            else:
                self.waiting[0] = (data[sent:], [])

    def send(self, thing, event, *values, fds=()):
        """The event of the name, its arguments in order; a descriptor among them is given with fds."""
        number, message = thing.face.events[event]
        rule(thing.version >= message.since, "the test sends", event, "to a client of version", thing.version)
        words, values = b"", list(values)
        for kind, *_ in message.args:
            if kind == "fd":
                continue
            value = values.pop(0)
            if kind in ("int", "fixed"):
                words += struct.pack("=i", int(round(value * 256)) if kind == "fixed" else value)
            elif kind in ("uint",):
                words += struct.pack("=I", value)
            elif kind in ("object", "new_id"):
                words += struct.pack("=I", value.id if value is not None else 0)
            else:
                content = value.encode() + b"\0" if kind == "string" else bytes(value)
                words += struct.pack("=I", len(content)) + content + b"\0" * (-len(content) % 4)
        assert not values, (event, values)
        head = struct.pack("=II", thing.id, (8 + len(words)) << 16 | number)
        self.raw(head + words, fds)

    def raw(self, data, fds=()):
        self.waiting.append((data, [os.dup(fd) for fd in fds]))

    def together(self):
        """What waits goes out in one piece from here on, as from a compositor that was busy."""
        merged = b"".join(data for data, _ in self.waiting)
        self.waiting = [(merged, [fd for _, fds in self.waiting for fd in fds])]

    # ---- Requests ----

    def take(self):
        while len(self.came) >= 8:
            number, head = struct.unpack_from("=II", self.came)
            size, opcode = head >> 16, head & 0xFFFF
            rule(size >= 8 and size % 4 == 0, "a request of", size, "bytes")
            if len(self.came) < size:
                return
            body, self.came = self.came[8:size], self.came[size:]
            thing = self.things.get(number)
            rule(thing is not None, "a request to the object", number, "that is not there, once",
                 self.dead.get(number), "number", opcode)
            rule(opcode < len(thing.face.requests), thing, "has no request", opcode)
            request = thing.face.requests[opcode]
            rule(thing.version >= request.since, thing, request.name, "is of version", request.since,
                 "and the object of", thing.version)
            values = self.arguments(thing, request, body)
            self.requests.append(f"{thing.face.name}.{request.name}")
            handler = getattr(self, f"on_{thing.face.name}_{request.name}", None)
            if handler:
                handler(thing, *values)
            if request.destroys:
                self.forget(thing)

    def arguments(self, thing, request, body):
        values, at = [], 0

        def word(kind="I"):
            nonlocal at
            rule(at + 4 <= len(body), thing, request.name, "ends too early")
            at += 4
            return struct.unpack_from("=" + kind, body, at - 4)[0]

        def content():
            nonlocal at
            count = word()
            rule(at + count <= len(body), thing, request.name, "has a text beyond its end")
            text, rest = body[at:at + count], body[at + count:at + count + (-count % 4)]
            rule(not any(rest), thing, request.name, "has bytes that are not 0 after a text")
            at += count + (-count % 4)
            return text

        for kind, name, face, may_be_null in request.args:
            if kind == "int":
                values.append(word("i"))
            elif kind == "fixed":
                values.append(word("i") / 256)
            elif kind == "uint":
                values.append(word())
            elif kind == "fd":
                rule(self.fds, thing, request.name, "came without its descriptor")
                values.append(self.fds.pop(0))
            elif kind == "string":
                text = content()
                rule(text[-1:] == b"\0" and b"\0" not in text[:-1], thing, request.name, "has no C string")
                values.append(text[:-1].decode())
            elif kind == "array":
                values.append(content())
            elif kind == "object":
                number = word()
                rule(number or may_be_null, thing, request.name, name, "is null")
                if number:
                    rule(number in self.things, thing, request.name, name, "is not there:", number)
                    rule(face is None or self.things[number].face.name == face, thing, request.name, name,
                         "is a", self.things.get(number))
                values.append(self.things.get(number))
            elif kind == "new_id":
                if face is None:            # wl_registry.bind
                    text = content()
                    face, version = text[:-1].decode(), word()
                else:
                    version = min(thing.version, FACES[face].version)
                number = word()
                rule(number in self.free or number == self.next_id, "a new object", number, "where", self.next_id,
                     "is next")
                rule(number not in self.things, "the number", number, "is still taken")
                self.free.discard(number)
                self.next_id = max(self.next_id, number + 1)
                made = Thing(face, number, version)
                self.things[number] = made
                values.append(made)
        rule(at == len(body), thing, request.name, "is too long")
        return values

    def forget(self, thing):
        thing.alive = False
        del self.things[thing.id]
        self.dead[thing.id] = thing
        if thing.id < SERVER_IDS:
            self.free.add(thing.id)
            self.send(self.things[1], "delete_id", thing.id)

    def new(self, face, version):
        thing = Thing(face, self.next_server_id, version)
        self.things[thing.id] = thing
        self.next_server_id += 1
        return thing

    def one(self, face):
        """The only object of that interface."""
        found = [t for t in self.things.values() if t.face.name == face]
        assert len(found) == 1, (face, found)
        return found[0]

    def has(self, face):
        return any(t.face.name == face for t in self.things.values())

    def next_serial(self, of_input=False):
        self.serial += 1
        if of_input:
            self.input_serials.add(self.serial)
        return self.serial

    # ---- The display and the registry ----

    def on_wl_display_sync(self, _, callback):
        self.syncs += 1
        if self.answers:
            self.send(callback, "done", 0)
            self.forget(callback)

    def on_wl_display_get_registry(self, _, registry):
        self.registry = registry
        for number, (face, version) in enumerate(self.offered.items(), 1):
            self.send(registry, "global", number, face, version)
        self.globals = dict(enumerate(self.offered.items(), 1))

    def on_wl_registry_bind(self, _, number, thing):
        rule(number in self.globals, "bind of the global", number)
        face, version = self.globals[number]
        rule(face == thing.face.name, "bind of", face, "as", thing)
        rule(1 <= thing.version <= version, "bind of", face, "at version", thing.version, "of", version)
        self.binds[face] = self.binds.get(face, []) + [thing]
        thing.number = number
        if face == "wl_shm":
            self.send(thing, "format", 0)
            self.send(thing, "format", 1)
        elif face == "wl_seat":
            self.seat = thing
            self.send(thing, "capabilities", 3)
            self.send(thing, "name", "seat0")
        elif face == "wl_output":
            self.send(thing, "geometry", 0, 0, 0, 0, 0, "test", "test", 0)
            self.send(thing, "mode", 1, 1920, 1080, 60000)
            self.send(thing, "scale", self.output_scale)
            self.send(thing, "done")

    # ---- Shared memory ----

    def on_wl_shm_create_pool(self, _, pool, fd, size):
        rule(size > 0 and os.fstat(fd).st_size >= size, "a pool of", size, "over", os.fstat(fd).st_size)
        pool.memory, pool.size = mmap.mmap(fd, size, prot=mmap.PROT_READ), size
        os.close(fd)

    def on_wl_shm_pool_create_buffer(self, pool, buffer, offset, w, h, stride, form):
        rule(w > 0 and h > 0 and offset >= 0 and stride >= 4 * w, "a buffer of", w, h, offset, stride)
        rule(offset + stride * h <= pool.size, "a buffer beyond its pool")
        rule(form in (0, 1), "a buffer of the format", form)
        buffer.memory, buffer.w, buffer.h, buffer.at, buffer.stride = pool.memory, w, h, offset, stride
        buffer.busy, buffer.form = False, form

    def on_wl_buffer_destroy(self, buffer):
        rule(not buffer.busy, buffer, "is destroyed while it is read")

    # ---- The window ----

    def on_wl_compositor_create_surface(self, compositor, surface):
        surface.role, surface.attached, surface.dest, surface.scale = None, "nothing", None, 1
        surface.damage, surface.shown, surface.acked, surface.began = [], None, None, False

    def on_wl_surface_attach(self, surface, buffer, x, y):
        rule((x, y) == (0, 0), "a buffer attached at", x, y)
        rule(buffer is None or not buffer.busy, buffer, "is attached while it is read")
        surface.attached = buffer

    def on_wl_surface_damage_buffer(self, surface, x, y, w, h):
        rule(w > 0 and h > 0, "damage of", w, h)
        surface.damage.append((x, y, w, h))

    def on_wl_surface_set_buffer_scale(self, surface, scale):
        rule(scale > 0, "a buffer scale of", scale)
        surface.scale = scale

    def on_wl_surface_commit(self, surface):
        if surface.role == "cursor":
            self.commit_cursor(surface)
        elif surface.role == "window":
            self.commit_window(surface)
        elif surface.attached != "nothing":
            surface.shown, surface.attached = surface.attached, "nothing"
            self.commit_size(surface, surface.shown)

    def commit_size(self, surface, buffer):
        rule(buffer.w % surface.scale == 0 and buffer.h % surface.scale == 0, "a buffer of", buffer.w, buffer.h,
             "at the scale", surface.scale)
        return surface.dest or (buffer.w // surface.scale, buffer.h // surface.scale)

    def commit_window(self, surface):
        if not surface.began:
            rule(surface.attached == "nothing", "a frame before the first configure")
            surface.began = True
            if self.preferred_scale is not None and surface.version >= 6:
                self.send(surface, "preferred_buffer_scale", self.preferred_scale)
            if self.fraction is not None and surface.fraction is not None:
                self.send(surface.fraction, "preferred_scale", self.fraction)
            for output in self.binds.get("wl_output", [])[:1]:
                self.send(surface, "enter", output)
            if self.answers:
                self.configure(*self.size)
            return
        if surface.attached == "nothing":
            return
        rule(surface.acked is not None, "a frame before a configure was acknowledged")
        buffer, surface.attached = surface.attached, "nothing"
        frame = {"buffer": buffer, "size": (buffer.w, buffer.h), "shown_at": self.commit_size(surface, buffer),
                 "damage": surface.damage, "acked": surface.acked,
                 "pixels": (self.pixel(buffer, 0), self.pixel(buffer, buffer.w * buffer.h - 1))}
        rule(surface.damage, "a frame without damage")
        surface.damage = []
        if buffer.memory is None:
            frame["card"] = buffer.card
        self.frames.append(frame)
        buffer.busy = True
        self.held.append(buffer)
        if self.gives_back:
            while len(self.held) > 1:
                self.release()

    def release(self):
        buffer = self.held.pop(0)
        buffer.busy = False
        self.send(buffer, "release")

    @staticmethod
    def pixel(buffer, number):
        if buffer.memory is None:       # one of the graphics card
            return None
        at = buffer.at + number // buffer.w * buffer.stride + number % buffer.w * 4
        return struct.unpack_from("=I", buffer.memory, at)[0]

    def on_xdg_wm_base_get_xdg_surface(self, base, xdg, surface):
        rule(surface.role is None, surface, "has a role already")
        surface.role, xdg.surface, surface.fraction, surface.xdg = "window", surface, None, xdg
        xdg.configures, self.surface = [], surface

    def on_xdg_surface_get_toplevel(self, xdg, toplevel):
        self.toplevel, self.xdg = toplevel, xdg

    def on_xdg_surface_ack_configure(self, xdg, serial):
        rule(serial in xdg.configures, "ack_configure of", serial, "of", xdg.configures)
        del xdg.configures[:xdg.configures.index(serial) + 1]
        xdg.surface.acked = serial

    def on_xdg_wm_base_pong(self, _, serial):
        self.pongs.append(serial)

    def on_xdg_toplevel_set_title(self, _, title):
        self.title = title

    def on_xdg_toplevel_set_app_id(self, _, name):
        self.app_id = name

    def on_xdg_toplevel_set_min_size(self, _, w, h):
        self.least = (w, h)

    def configure(self, w, h):
        self.send(self.toplevel, "configure", w, h, struct.pack(f"={len(self.states)}I", *self.states))
        serial = self.next_serial()
        self.xdg.configures.append(serial)
        self.send(self.xdg, "configure", serial)
        return serial

    def on_zxdg_toplevel_decoration_v1_set_mode(self, decoration, mode):
        rule(mode in (1, 2), "the decoration mode", mode)
        self.send(decoration, "configure", self.decoration)

    def on_wp_viewporter_get_viewport(self, _, viewport, surface):
        viewport.surface = surface

    def on_wp_viewport_set_destination(self, viewport, w, h):
        rule(w > 0 and h > 0, "a destination of", w, h)
        viewport.surface.dest = (w, h)

    def on_wp_fractional_scale_manager_v1_get_fractional_scale(self, _, fraction, surface):
        surface.fraction = fraction

    # ---- The seat ----

    def on_wl_seat_get_pointer(self, _, pointer):
        self.pointer = pointer

    def on_wl_seat_get_keyboard(self, _, keyboard):
        self.keyboard = keyboard
        if keyboard.version >= 4:
            self.send(keyboard, "repeat_info", *getattr(self, "repeats", (25, 600)))

    def on_wl_pointer_set_cursor(self, pointer, serial, surface, x, y):
        rule(serial == self.enter_serial, "a cursor with the serial", serial, "of", self.enter_serial)
        if surface is not None:
            rule(surface.role in (None, "cursor"), surface, "has a role already")
            surface.role = "cursor"
            self.cursor = {"surface": surface, "hot": (x, y)}

    def commit_cursor(self, surface):
        if surface.attached != "nothing":
            surface.shown, surface.attached = surface.attached, "nothing"
            self.commit_size(surface, surface.shown)

    def on_wp_cursor_shape_manager_v1_get_pointer(self, _, device, pointer):
        device.pointer = pointer

    def on_wp_cursor_shape_device_v1_set_shape(self, device, serial, shape):
        rule(serial == self.enter_serial, "a shape with the serial", serial, "of", self.enter_serial)
        self.shape = shape

    # ---- Selections ----

    KINDS = {
        "clipboard": ("wl_data_offer", "data_offer", "wl_data_device"),
        "primary": ("zwp_primary_selection_offer_v1", "data_offer", "zwp_primary_selection_device_v1"),
    }

    def offer(self, which, forms):
        """Another program offers the selection in these forms."""
        offer_face, _, device_face = self.KINDS[which]
        source, self.selection[which] = self.selection[which], None
        if source is not None and source.alive:
            self.send(source, "cancelled")
        device = self.one(device_face)
        offer = self.new(offer_face, device.version)
        offer.asked = []
        self.offers.append(offer)
        self.send(device, "data_offer", offer)
        for form in forms:
            self.send(offer, "offer", form)
        self.send(device, "selection", offer)
        return offer

    def on_wl_data_offer_receive(self, offer, form, fd):
        offer.asked.append((form, fd))

    on_zwp_primary_selection_offer_v1_receive = on_wl_data_offer_receive

    def on_wl_data_device_manager_create_data_source(self, _, source):
        source.forms, source.used = [], False

    on_zwp_primary_selection_device_manager_v1_create_source = on_wl_data_device_manager_create_data_source

    def on_wl_data_source_offer(self, source, form):
        rule(not source.used, source, "gets a form after it was used")
        source.forms.append(form)

    on_zwp_primary_selection_source_v1_offer = on_wl_data_source_offer

    def set_selection(self, which, source, serial):
        rule(serial in self.input_serials, "a selection with the serial", serial)
        rule(source is None or not source.used, source, "is used twice")
        before, self.selection[which] = self.selection[which], source
        if source is not None:
            source.used = True
        if before is not None and before.alive:
            self.send(before, "cancelled")

    def on_wl_data_device_set_selection(self, _, source, serial):
        self.set_selection("clipboard", source, serial)

    def on_zwp_primary_selection_device_v1_set_selection(self, _, source, serial):
        self.set_selection("primary", source, serial)

    def forget_source(self, source):
        for which, held in self.selection.items():
            if held is source:
                self.selection[which] = None

    on_wl_data_source_destroy = forget_source
    on_zwp_primary_selection_source_v1_destroy = forget_source

    def ask(self, which, form):
        """Another program asks for the selection in that form: the end of the pipe it reads."""
        mine, theirs = os.pipe()
        self.send(self.selection[which], "send", form, fds=[theirs])
        os.close(theirs)
        os.set_blocking(mine, False)
        return mine

    # ---- The graphics card ----

    def on_zwp_linux_dmabuf_v1_get_default_feedback(self, _, feedback):
        table, device, tranches = self.card
        fd = os.memfd_create("formats")
        os.write(fd, table)
        self.send(feedback, "format_table", len(table), fds=[fd])
        os.close(fd)
        self.send(feedback, "main_device", device)
        for target, rows in tranches:
            self.send(feedback, "tranche_target_device", target)
            self.send(feedback, "tranche_flags", 0)
            self.send(feedback, "tranche_formats", struct.pack(f"={len(rows)}H", *rows))
            self.send(feedback, "tranche_done")
        self.send(feedback, "done")

    def on_zwp_linux_dmabuf_v1_create_params(self, _, params):
        params.planes, params.used = {}, False

    def on_zwp_linux_buffer_params_v1_add(self, params, fd, plane, offset, stride, high, low):
        rule(not params.used, params, "gets a plane after it was used")
        rule(plane not in params.planes and plane < 4, params, "has the plane", plane, "already, or never")
        os.fstat(fd)
        os.close(fd)
        params.planes[plane] = (offset, stride, high << 32 | low)

    def on_zwp_linux_buffer_params_v1_create_immed(self, params, buffer, w, h, form, flags):
        rule(not params.used and 0 in params.planes, params, "has no plane, or was used")
        rule(w > 0 and h > 0 and flags == 0, "a buffer of the card of", w, h, flags)
        params.used = True
        buffer.w, buffer.h, buffer.form, buffer.busy, buffer.memory = w, h, form, False, None
        buffer.card = (form, params.planes)
        if not self.imports:
            self.send(params, "failed")
