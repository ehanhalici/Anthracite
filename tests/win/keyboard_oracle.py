#!/usr/bin/env python3
"""Makes the keyboard tables of src/win/private and the expected answers of tests/win/data.

Both are taken from libxkbcommon, xkeyboard-config and the en_US.UTF-8 Compose file of X11, none of
which the program or its tests need: this script is run by hand when a table is to be made again.

  XKBCOMMON=<libxkbcommon.so.0> XKBCOMMON_KEYSYMS=<xkbcommon-keysyms.h> \\
  XKB_CONFIG_ROOT=<.../share/X11/xkb> XLOCALEDIR=<.../share/X11/locale> \\
  python3 tests/win/keyboard_oracle.py tables | answers | all

tables writes src/win/private/{symbol,name,compose}_rows.hats (format them with atsfmt afterwards),
answers writes tests/win/data (the layout of the files is at their writers below: numbers are of two
bytes, of four where it says so, the low byte first). Made with libxkbcommon 1.13.1,
xkeyboard-config 2.47 and libX11 1.8.14.

What is kept (the program is for Latin, Turkish first, and Arabic):
  - characters: the blocks of BLOCKS;
  - symbols: those of keysymdef.h whose character is in BLOCKS; those a layout of xkeyboard-config
    gives besides them, when it gives at most FOREIGN such (a Latin layout with pi and omega, not a
    Greek one); and the capitals of all these;
  - names: those of the kept symbols, and of the dead, modifier, function and control keys;
  - Compose: every sequence each key of which is a dead key, Multi_key or a kept character. What
    the sequence types is not filtered, and a beginning of a longer sequence is kept as one, so for
    those keys the table answers what X11 answers.
"""
import ctypes
import os
import random
import re
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PRIVATE = ROOT / "src/win/private"
DATA = ROOT / "tests/win/data"

BLOCKS = [
    (0x0000, 0x036F),  # Latin, its modifiers and combining marks
    (0x0600, 0x06FF),  # Arabic
    (0x1D00, 0x1EFF),  # phonetic letters and marks, Latin Extended Additional
    (0x2000, 0x27FF),  # punctuation, currency, letterlike, arrows, mathematics, shapes
    (0x2900, 0x2BFF),  # arrows, mathematics
    (0x2C60, 0x2C7F),  # Latin Extended-C
    (0xA720, 0xA7FF),  # Latin Extended-D
    (0xFB00, 0xFB06),  # Latin ligatures
    (0xFE70, 0xFEFF),  # Arabic letter forms, lam-alef among them
]
FOREIGN = 8
LAYOUTS = [
    ("us", ""), ("us", "intl"), ("tr", ""), ("tr", "f"), ("tr", "alt"), ("tr", "intl"),
    ("ara", ""), ("de", ""), ("fr", ""), ("tr,ara", ""), ("us,tr", ""),
]
# The same maps as compositors with a libxkbcommon before 1.13 write them: symbols by name.
NAMED_LAYOUTS = [("tr", ""), ("ara", "")]

UNICODE = 0x1000000
MULTI_KEY = 0xFF20
VOID = 0xFFFFFF
COMPOSE_STATES = 1024


# ---- libxkbcommon ----

class RuleNames(ctypes.Structure):
    _fields_ = [(f, ctypes.c_char_p) for f in ("rules", "model", "layout", "variant", "options")]


class Oracle:
    def __init__(self):
        self.lib = ctypes.CDLL(os.environ["XKBCOMMON"])
        p, c, u, i, z = (ctypes.c_void_p, ctypes.c_char_p, ctypes.c_uint32, ctypes.c_int,
                         ctypes.c_size_t)
        self.context = self.bind("xkb_context_new", p, i)(0)
        self.bind("xkb_context_set_log_level", None, p, i)(self.context, 10)
        self.utf32 = self.bind("xkb_keysym_to_utf32", u, u)
        self.upper = self.bind("xkb_keysym_to_upper", u, u)
        self.from_name = self.bind("xkb_keysym_from_name", u, c, i)
        self.get_name = self.bind("xkb_keysym_get_name", i, u, c, z)
        self.from_names = self.bind("xkb_keymap_new_from_names", p, p, p, i)
        self.from_string = self.bind("xkb_keymap_new_from_string", p, p, c, i, i)
        self.as_string = self.bind("xkb_keymap_get_as_string2", c, p, i, i)
        self.unref = self.bind("xkb_keymap_unref", None, p)
        self.repeats = self.bind("xkb_keymap_key_repeats", i, p, u)
        self.layouts = self.bind("xkb_keymap_num_layouts", u, p)
        self.state = self.bind("xkb_state_new", p, p)
        self.state_unref = self.bind("xkb_state_unref", None, p)
        self.update = self.bind("xkb_state_update_mask", i, p, u, u, u, u, u, u)
        self.one = self.bind("xkb_state_key_get_one_sym", u, p, u)
        self.key_utf8 = self.bind("xkb_state_key_get_utf8", i, p, u, c, z)
        table = self.bind("xkb_compose_table_new_from_locale", p, p, c, i)(
            self.context, b"en_US.UTF-8", 0)
        self.compose = self.bind("xkb_compose_state_new", p, p, i)(table, 0)
        self.reset = self.bind("xkb_compose_state_reset", None, p)
        self.feed = self.bind("xkb_compose_state_feed", i, p, u)
        self.status = self.bind("xkb_compose_state_get_status", i, p)
        self.compose_utf8 = self.bind("xkb_compose_state_get_utf8", i, p, c, z)

    def bind(self, name, result, *args):
        f = getattr(self.lib, name)
        f.restype, f.argtypes = result, list(args)
        return f

    def layout_map(self, layout, variant, options="", flags=0):
        names = RuleNames(b"evdev", b"pc105", layout.encode(), variant.encode(), options.encode())
        keymap = self.from_names(self.context, ctypes.byref(names), 0)
        if not keymap:
            raise ValueError(f"no layout {layout} {variant}")
        return self.as_string(keymap, 1, flags).decode()

    def compile(self, text):
        return self.from_string(self.context, text.encode(), 1, 0)

    def symbol_name(self, symbol):
        room = ctypes.create_string_buffer(64)
        self.get_name(symbol, room, 64)
        return room.value.decode()

    def composed(self, symbols):
        """What the sequence comes to: 0 nothing, 1 going on, 2 composed, 3 given up; its text."""
        self.reset(self.compose)
        for symbol in symbols:
            self.feed(self.compose, symbol)
        room = ctypes.create_string_buffer(64)
        self.compose_utf8(self.compose, room, 64)
        return self.status(self.compose), room.value.decode()


def kept_char(c):
    return any(a <= c <= b for a, b in BLOCKS)


# ---- What is kept ----

def every_layout():
    """The layouts of xkeyboard-config and their variants."""
    listed = (Path(os.environ["XKB_CONFIG_ROOT"]) / "rules/evdev.lst").read_text()
    section = {name: body for name, body in re.findall(r"! (\w+)\n(.*?)(?:\n\n|\Z)", listed, re.S)}
    layouts = [(m, "") for m in re.findall(r"^\s+(\S+)", section["layout"], re.M) if m != "custom"]
    return layouts + [(b, a) for a, b in re.findall(r"^\s+(\S+)\s+(\S+): ", section["variant"], re.M)]


class Kept:
    def __init__(self, oracle):
        self.oracle = oracle
        text = Path(os.environ["XKBCOMMON_KEYSYMS"]).read_text()
        self.names = [(m[1], int(m[2], 16)) for m in
                      re.finditer(r"#define XKB_KEY_(\w+)\s+0x([0-9a-fA-F]+)", text)]
        extra = set()
        for layout, variant in every_layout():
            section = oracle.layout_map(layout, variant).split("xkb_symbols")[1]
            given = {int(x, 16) for x in re.findall(r"0x([0-9a-f]+)", section)}
            foreign = {s for s in given if oracle.utf32(s) and not kept_char(oracle.utf32(s))}
            if len(foreign) <= FOREIGN:
                extra |= foreign
        kept = {s for s in range(1, 0x10000) if oracle.utf32(s) and kept_char(oracle.utf32(s))}
        kept |= {s for s in extra if s < 0x10000}
        kept |= {t for t in map(oracle.upper, kept) if t < 0x10000}
        self.symbols = sorted(kept)
        self.numbered = {s for s in extra if s >= UNICODE}

    def named(self):
        """name, symbol: in the byte order of the names."""
        rows = {}
        for name, s in self.names:
            char = self.oracle.utf32(s)
            special = 0xFE00 <= s <= 0xFEFF or (
                0xFF00 <= s <= 0xFFFF and not 0xFF21 <= s <= 0xFF3F and not 0xFFF1 <= s <= 0xFFFA)
            if s in self.symbols or s == VOID or (char and s >= UNICODE and kept_char(char)) \
                    or (not char and special):
                rows[name] = s
        return sorted(rows.items())

    def sequence_key(self, s):
        char = self.oracle.utf32(s)
        return s == MULTI_KEY or 0xFE50 <= s <= 0xFE93 or (char != 0 and kept_char(char))

    def sequences(self):
        """The sequences of the Compose file as {symbols: text}, and the beginnings that go on."""
        path = Path(os.environ["XLOCALEDIR"]) / "en_US.UTF-8/Compose"
        ends, begun = {}, {()}
        for line in path.read_text(encoding="utf8").splitlines():
            m = re.match(r'\s*((?:<\w+>\s*)+):\s*"((?:[^"\\]|\\.)*)"', line)
            if not m:
                continue
            keys = tuple(self.oracle.from_name(k.encode(), 0) for k in re.findall(r"<(\w+)>", m[1]))
            for n in range(1, len(keys)):
                if all(map(self.sequence_key, keys[:n])):
                    begun.add(keys[:n])
            if all(map(self.sequence_key, keys)):
                ends[keys] = re.sub(r"\\(.)", r"\1", m[2])
        return ends, sorted(begun, key=lambda k: (len(k), k))


# ---- Rows in string constants ----

def digits(value, count):
    """Six bits a character, the low ones first; the reader takes the character's code mod 64."""
    out = ""
    for _ in range(count):
        d = value % 64
        out += "?" if d == 63 else chr(64 + d)
        value //= 64
    assert value == 0
    return out


def constant(name, size, text, comment):
    lines, line, room = [], "", 94
    for piece in text:
        piece = piece.replace("\\", "\\\\")
        if len(line) + len(piece) > room:
            lines.append(line + "\\")
            line, room = "", 98
        line += piece
    lines.append(line)
    body = "\n".join(lines)
    return f'(* {comment} *)\nfn {name}():<> string({size}) =\n    "{body}"\n'


def column(name, rows, unit, widths, comment):
    text = ["".join(digits(v, w) for v, w in zip(row, widths)) for row in rows]
    return constant(name, f"{sum(widths)} * {unit}", text, comment)


def runs(pairs):
    """Symbols one or two apart whose capitals are as far from them: first, span, step, capital."""
    out = []
    for s, to in pairs:
        if out:
            first, span, step, target = out[-1]
            gap = s - (first + span)
            if to - s == target - first and gap in (1, 2) and (span == 0 or gap == step):
                out[-1] = (first, s - first, gap, target)
                continue
        out.append((s, 0, 1, to))
    return out


ONE_KEY = ("xkb_keymap { xkb_keycodes { <A>=10; }; xkb_types { "
           'type "ONE_LEVEL" {modifiers=none;}; '
           'type "TWO_LEVEL" {modifiers=Shift; map[Shift]=2;}; '
           'type "ALPHABETIC" {modifiers=Shift+Lock; map[Shift]=2; map[Lock]=2;}; '
           'type "KEYPAD" {modifiers=Shift+Mod2; map[Mod2]=2;}; }; xkb_compatibility { }; ')


def letter_cases(oracle, kept):
    """Which letters a key type is found from as lower and as upper case: asked of the oracle, by the
    type it gives a key of two symbols."""
    def alphabetic(a, b):
        keymap = oracle.compile(ONE_KEY + f"xkb_symbols {{ key <A> {{ [{a:#x}, {b:#x}] }}; }}; }};")
        state = oracle.state(keymap)
        oracle.update(state, 0, 0, 2, 0, 0, 0)
        answer = oracle.one(state, 10) == b
        oracle.state_unref(state)
        oracle.unref(keymap)
        return answer

    letters = sorted({*(s for s in kept.symbols if s >= 0x20), *kept.numbered,
                      *(UNICODE + c for a, b in BLOCKS for c in range(max(a, 0x100), b + 1))})
    lower = [s for s in letters if alphabetic(s, 0x41 if s in (0x42, 0x62) else 0x42)]
    upper = [s for s in letters if alphabetic(0x61, s)]
    return lower, upper


def write_tables(oracle, kept):
    PRIVATE.mkdir(exist_ok=True)
    made = ("(* Made by tests/win/keyboard_oracle.py, which says what is kept and from where: not written by\n"
            "   hand. Six bits a character, read by table_rows.hats. *)\n")
    chars = [(s, oracle.utf32(s)) for s in kept.symbols if s >= 0x100]
    lower, upper = letter_cases(oracle, kept)
    low, up = runs([(s, oracle.upper(s)) for s in lower]), runs([(s, s) for s in upper])
    names = kept.named()
    text, offsets = [], []
    for name, _ in names:
        offsets.append(sum(map(len, text[-1:])) + (offsets[-1] if offsets else 0))
        text.append(name + " ")
    size = sum(map(len, text))
    out = made
    out += f"stadef CHAR_ROWS = {len(chars)}\nmacdef CHAR_ROW_COUNT = {len(chars)}\n"
    out += f"stadef LOWER_RUNS = {len(low)}\nmacdef LOWER_RUN_COUNT = {len(low)}\n"
    out += f"stadef UPPER_RUNS = {len(up)}\nmacdef UPPER_RUN_COUNT = {len(up)}\n"
    out += "\n"
    out += column("char_keys", [(s,) for s, _ in chars], "CHAR_ROWS", (5,),
                  "The symbols that are not their character's number.") + "\n"
    out += column("char_values", [(c,) for _, c in chars], "CHAR_ROWS", (3,),
                  "The character of each.") + "\n"
    out += column("lower_keys", [(r[0],) for r in low], "LOWER_RUNS", (5,),
                  "The first symbol of each run of lower-case letters.") + "\n"
    out += column("lower_values", [r[1:] for r in low], "LOWER_RUNS", (2, 1, 5),
                  "How far the last is from it, how far one is from the next, and the capital of the first\n"
                  "   (itself when it has none).") + "\n"
    out += column("upper_keys", [(r[0],) for r in up], "UPPER_RUNS", (5,),
                  "The first symbol of each run of upper-case and title-case letters.") + "\n"
    out += column("upper_values", [r[1:3] for r in up], "UPPER_RUNS", (2, 1),
                  "How far the last is from it, and how far one is from the next.")
    (PRIVATE / "symbol_rows.hats").write_text(out)
    out = made + f"stadef NAME_ROWS = {len(names)}\nmacdef NAME_ROW_COUNT = {len(names)}\n"
    out += f"stadef NAME_BYTES = {size}\nmacdef NAME_BYTE_COUNT = {size}\n\n"
    out += column("name_values", [(o, s) for o, (_, s) in zip(offsets, names)], "NAME_ROWS", (3, 5),
                  "Where the name begins in name_text, and its symbol; in the byte order of the names.") + "\n"
    out += constant("name_text", "NAME_BYTES", text, "The names, a space after each.")
    (PRIVATE / "name_rows.hats").write_text(out)

    ends, begun = kept.sequences()
    numbers = {keys: n for n, keys in enumerate(begun)}
    rows, texts = [], {}
    code = lambda s: s if s < 0x10000 else s - UNICODE + 0x10000
    for keys, number in numbers.items():
        if keys:
            rows.append((numbers[keys[:-1]] * 0x20000 + code(keys[-1]), 0x110000 + number))
    for keys, typed in ends.items():
        if len(typed) == 1:
            value = ord(typed)
        else:
            if typed not in texts:
                texts[typed] = len(numbers) + len(texts)
                rows += [(texts[typed] * 0x20000 + n, ord(c)) for n, c in enumerate(typed)]
            value = 0x120000 + texts[typed]
        rows.append((numbers[keys[:-1]] * 0x20000 + code(keys[-1]), value))
    rows.sort()
    assert len(numbers) + len(texts) <= COMPOSE_STATES and len({k for k, _ in rows}) == len(rows)
    out = made + f"stadef COMPOSE_ROWS = {len(rows)}\nmacdef COMPOSE_ROW_COUNT = {len(rows)}\n\n"
    out += column("compose_keys", [(k,) for k, _ in rows], "COMPOSE_ROWS", (5,),
                  "What was pressed so far, and the symbol that comes next (compose_key).") + "\n"
    out += column("compose_values", [(v,) for _, v in rows], "COMPOSE_ROWS", (4,),
                  "What that makes of it (compose_end).")
    (PRIVATE / "compose_rows.hats").write_text(out)
    print(f"chars {len(chars)} lower {len(low)} upper {len(up)} names {len(names)}/{size} "
          f"sequences {len(ends)} states {len(numbers)} texts {len(texts)} rows {len(rows)}")


# ---- Answers ----

MODIFIERS = [*range(0xFE01, 0xFE10), 0xFF7E, 0xFF7F, *range(0xFFE1, 0xFFEF)]
CONTROL = 4


def u16(*numbers):
    return struct.pack(f"<{len(numbers)}H", *numbers)


class Answers:
    """What the keys of a map answer: known(symbol) is false for the symbols the program has none for."""

    def __init__(self, oracle, known=lambda s: True):
        self.oracle, self.known, self.rows = oracle, known, {}
        self.single, self.control = {}, {}

    def symbol_text(self, state, key, held):
        """The symbol and the text the key types when nothing was pressed before it."""
        o = self.oracle
        symbol = o.one(state, key)
        if not self.known(symbol):
            return 0, b""
        if symbol not in self.single:
            self.single[symbol] = o.composed([symbol])
        status, text = self.single[symbol]
        if status == 1:
            return symbol, b""
        if status == 2:
            return symbol, text.encode()
        # With Control libxkbcommon looks for a symbol of ASCII in the key's other layouts, and types no
        # control character when the key's level was chosen by Control. The program has no use for what a
        # key types with Control held: it is asked for what the symbol types on a key of its own.
        if held & CONTROL:
            return symbol, self.control_text(symbol)
        room = ctypes.create_string_buffer(64)
        size = o.key_utf8(state, key, room, 64)
        return symbol, room.raw[:size]

    def control_text(self, symbol):
        if symbol not in self.control:
            o = self.oracle
            keymap = o.compile(f"{ONE_KEY} xkb_symbols {{ key <A> {{ [{symbol:#x}] }}; }}; }};")
            state = o.state(keymap)
            o.update(state, CONTROL, 0, 0, 0, 0, 0)
            room = ctypes.create_string_buffer(64)
            size = o.key_utf8(state, 10, room, 64)
            self.control[symbol] = room.raw[:size]
            o.state_unref(state)
            o.unref(keymap)
        return self.control[symbol]

    def of_map(self, text):
        """Layouts asked, answers, rows; the keys that repeat, a bit each; the answers: the symbol (4
        bytes), the bytes typed and 7 bytes of room for them; the rows: the key, its layout (1 byte), the
        modifiers that matter to it (1 byte), and for each set of those the number of its answer. A key
        without a row has no symbol."""
        o = self.oracle
        keymap = o.compile(text)
        assert keymap
        layouts = o.layouts(keymap) + 1
        state = o.state(keymap)
        table = [[[None] * 256 for _ in range(layouts)] for _ in range(1024)]
        for layout in range(layouts):
            for held in range(256):
                o.update(state, held, 0, 0, 0, 0, layout)
                for key in range(1024):
                    table[key][layout][held] = self.symbol_text(state, key, held)
        numbers, rows = {}, []
        for key in range(1024):
            for layout in range(layouts):
                row = table[key][layout]
                if not any(s for s, _ in row):
                    continue
                mask = sum(1 << b for b in range(8)
                           if any(row[h] != row[h ^ (1 << b)] for h in range(256)))
                sets = [h for h in range(256) if h & ~mask == 0]
                rows.append(u16(key) + bytes((layout, mask)) + u16(
                    *(numbers.setdefault(row[h], len(numbers)) for h in sets)))
        repeats = bytearray(128)
        for key in range(1024):
            if o.repeats(keymap, key):
                repeats[key // 8] |= 1 << key % 8
        out = u16(layouts, len(numbers), len(rows)) + bytes(repeats)
        for symbol, typed in numbers:
            out += struct.pack("<IB7s", symbol, len(typed), typed)
        o.state_unref(state)
        o.unref(keymap)
        return out + b"".join(rows)


def mixed_map(seed, kept):
    """A map of 250 keys no one has: every way a key can be written, over random symbols."""
    r = random.Random(seed)
    letters = [s for s in kept.symbols if s >= 0x20]
    others = [*range(0xFE50, 0xFE60), *range(0xFF80, 0xFFBE), *range(0xFFBE, 0xFFCA), 0xFF08, 0xFF0D,
              0xFFE1, 0xFFE5, 0xFFE9, 0xFFEB, 0xFF7F, 0xFE03, 0xFF7E, 0x1001E9E, 0x100011F, 0x1002019]
    pairs = [(0x61, 0x41), (0x2BB, 0x2AB), (0x100011F, 0x100011E), (0x2B9, 0x49),
             (0xFF95, 0xFFB7), (0xDF, 0x1001E9E), (0xB5, 0x7CC), (0x5D9, 0x5DA), (0xE7, 0xC7)]

    def symbol():
        s = r.choice(letters if r.random() < 0.7 else others)
        n = kept.oracle.symbol_name(s)
        return r.choice([n, n, f"{s:#x}", "NoSymbol"]) if r.random() < 0.95 else "NoSymbol"

    def levels():
        n = r.choice([0, 1, 1, 2, 2, 2, 3, 4, 4, 4, 5, 6, 8])
        row = [symbol() for _ in range(n)]
        if n >= 2 and r.random() < 0.5:
            row[0:2] = [f"{s:#x}" for s in r.choice(pairs)]
        if n >= 4 and r.random() < 0.5:
            row[2:4] = [f"{s:#x}" for s in r.choice(pairs)]
        if n and r.random() < 0.05:
            row[r.randrange(n)] = "{ NoSymbol, " + kept.oracle.symbol_name(r.choice(letters)) + " }"
        return "[" + r.choice([", ", ",", " ,\n "]).join(row) + "]"

    types = ["ONE_LEVEL", "TWO_LEVEL", "ALPHABETIC", "KEYPAD", "FOUR_LEVEL", "FOUR_LEVEL_ALPHABETIC",
             "FOUR_LEVEL_SEMIALPHABETIC", "FOUR_LEVEL_KEYPAD", "EIGHT", "LOCKED"]
    actions = ["NoAction()", "SetMods(modifiers=Shift)", "LockGroup(group=+1)"]
    mods = ["Shift", "Lock", "Control", "Mod1", "Mod2", "Mod3", "Mod4", "Mod5"]
    vmods = ["NumLock", "Alt", "LevelThree", "LevelFive", "ScrollLock", "Unused"]

    def key(n):
        parts, count = [], r.choice([1, 1, 1, 2, 2, 3, 4])
        if r.random() < 0.3:
            parts.append(f'type= "{r.choice(types[1:])}"')
        if r.random() < 0.2:
            parts.append(f'type[{r.choice(["", "Group", "group"])}{r.randint(1, count)}]= "{r.choice(types[1:])}"')
        numbered = r.random() < 0.5
        lists = [levels() for _ in range(count)]
        for g, row in enumerate(lists, 1):
            parts.append((f"symbols[{r.choice(['', 'Group'])}{g}]= " if numbered else "") + row)
        if r.random() < 0.2:
            g = r.randint(1, count) if r.random() < 0.7 else 1
            size = len(re.sub("{.*?}", "", lists[g - 1]).split(","))
            row = ", ".join(r.choice(actions) for _ in range(size))
            parts.append(("" if g == 1 and r.random() < 0.5 else f"actions[Group{g}]= ") + f"[ {row} ]")
        if r.random() < 0.2:
            parts.append(f"{r.choice(['repeat', 'Repeats', 'repeating'])}= {r.choice(['Yes', 'No', 'True', 'false', 'on', 'OFF'])}")
        if r.random() < 0.1:
            parts.append(f"{r.choice(['vmods', 'virtualMods'])}= {r.choice(vmods)}")
        if r.random() < 0.2:
            parts.append(r.choice(["groupsClamp", "clampGroups", "groupsWrap", "groupsRedirect= Group2",
                                   "groupsRedirect= 1", "redirectGroups= 4"]))
        if r.random() < 0.3:
            r.shuffle(parts)
        return f"key <{n}> {{ {', '.join(parts)} }};"

    names = [f"K{n:03d}" for n in range(250)]
    codes = r.sample(range(9, 1000), 250)
    out = "xkb_keymap {\nxkb_keycodes \"a\" { minimum = 8; maximum = 1000;\n"
    out += "".join(f"<{n}> = {c};\n" for n, c in zip(names, codes))
    out += "alias <LAST> = <K249>; indicator 1 = \"Caps Lock\"; };\n"
    head = "virtual_modifiers " + ", ".join(
        v + (r.choice(["", "=" + r.choice(mods), "=0x" + f"{r.choice([8, 16, 0x20, 0x80, 0x1000]):x}"])
             if v != "Unused" else "") for v in vmods) + ";\n"
    out += "xkb_types \"b\" {" + head
    for t in r.sample(types, len(types)):
        used = r.sample(mods[:3] + vmods, r.randint(1, 4)) if t != "ONE_LEVEL" else []
        out += f'type "{t}" {{ modifiers= {"+".join(used) or "none"};\n'
        sets = {frozenset(r.sample(used, r.randint(1, len(used)))) for _ in range(5 if used else 0)}
        if used:  # a kind of eight levels, as many as a key here has symbols
            out += f"  map[{'+'.join(used)}] = 8;\n"
        for chosen in sorted("+".join(sorted(s)) for s in sets - {frozenset(used)}):
            out += f"  map[{chosen}] = {r.choice(['', 'Level'])}{r.randint(1, 8)};\n"
            if r.random() < 0.3:
                out += f"  preserve[{chosen}] = {r.choice(chosen.split('+'))};\n"
        out += '  level_name[1] = "Base; }"; // ] }\n };\n'
    out += "};\nxkb_compatibility \"c\" {" + head
    out += "interpret.useModMapMods= AnyLevel; interpret.repeat= False;\n" if r.random() < 0.7 else ""
    seen = set()
    for _ in range(12):
        what = r.choice(["Any", "Any", symbol(), symbol(), "Num_Lock", "Alt_L", "Caps_Lock", "F1"])
        test = r.choice(["", "+Any", "+AnyOf(Lock)", "+Exactly(Shift)", "+NoneOf(Mod1+Mod2)", "+AllOf(Mod3)",
                         "+AnyOfOrNone(Mod5)", "+Lock", "+AnyOf(Control+Mod4)"])
        if what == "NoSymbol":
            what = "Any"
        if (what, test) in seen:
            continue
        seen.add((what, test))
        said = r.choice(["", f"virtualModifier= {r.choice(vmods)};"])
        said += r.choice(["", "repeat= True;", "repeat= False;", "useModMapMods= level1;"])
        out += f"interpret {what}{test} {{ {said} action= {r.choice(actions)}; }};\n"
    out += "indicator \"Caps Lock\" { whichModState= locked; modifiers= Lock; };\n};\n"
    out += "xkb_symbols \"d\" {" + head + "name[Group1]=\"x { [\"; name[2]=\"y\";\n"
    out += "\n".join(key(n) for n in names[:245]) + "\n"
    r.shuffle(names)
    for n, m in enumerate(mods):
        some = names[20 * n:20 * n + r.randint(1, 20)]
        out += f"modifier_map {m} {{ {', '.join(f'<{k}>' for k in some)} }};\n"
    return out + "};\n};\n"


def capitals_map(kept, lower):
    """Every lower-case letter with a capital, on keys Lock says nothing of: four layouts a key."""
    letters = [s for s in lower if kept.oracle.upper(s) != s]
    keys = [letters[n:n + 4] for n in range(0, len(letters), 4)]
    out = "xkb_keymap { xkb_keycodes {\n" + "".join(f"<{n}>={n + 8};\n" for n in range(len(keys)))
    out += '}; xkb_types { type "ONE_LEVEL" { modifiers= none; }; }; xkb_compatibility { }; xkb_symbols {\n'
    for n, key in enumerate(keys):
        out += f"key <{n}> {{ {', '.join(f'[{s:#x}]' for s in key)} }};\n"
    return out + "}; };\n"


def write_characters(oracle, kept):
    """The symbols below 0x10000 that have a character: how many, then symbol and character of each."""
    rows = [(s, oracle.utf32(s)) for s in kept.symbols]
    (DATA / "characters").write_bytes(u16(len(rows)) + b"".join(u16(s, c) for s, c in rows))


def write_sequences(oracle, kept):
    """How many modifiers, symbols and beginnings; the modifiers and the symbols (4 bytes each); of each
    beginning its length (1 byte), its symbols by their numbers, how many symbols a sequence goes on with,
    and of each of those the number, whether it is an end (1 byte), and how many bytes it types and they
    (1 byte each). The beginning before all others is empty."""
    ends, begun = kept.sequences()
    symbols = sorted({s for keys in [*ends, *begun] for s in keys} | {0x61, 0x5B1, 0xFF0D, VOID})
    number = {s: n for n, s in enumerate(symbols)}
    out = u16(len(MODIFIERS), len(symbols), len(begun)) + struct.pack(
        f"<{len(MODIFIERS) + len(symbols)}I", *MODIFIERS, *symbols)
    for keys in begun:
        for m in MODIFIERS:
            assert oracle.composed([*keys, m]) == oracle.composed(keys)
        edges = [(n, *oracle.composed([*keys, s])) for n, s in enumerate(symbols)]
        edges = [(n, status, text) for n, status, text in edges if status in (1, 2)]
        out += bytes((len(keys),)) + u16(*(number[s] for s in keys), len(edges))
        for n, status, text in edges:
            typed = text.encode() if status == 2 else b""
            out += u16(n) + bytes((status - 1, len(typed))) + typed
    (DATA / "sequences").write_bytes(out)


def write_answers(oracle, kept):
    DATA.mkdir(exist_ok=True)
    known = Answers(oracle)
    names = {0, *(s for _, s in kept.named())}
    named = Answers(oracle, lambda s: s in names or oracle.symbol_name(s) == f"U{s - UNICODE:04X}")

    def write(name, text, answers):
        (DATA / f"{name}.xkb").write_text(text)
        (DATA / f"{name}.answers").write_bytes(answers.of_map(text))

    for layout, variant in LAYOUTS:
        name = f"{layout.replace(',', '_')}{'_' + variant if variant else ''}"
        write(name, oracle.layout_map(layout, variant), known)
        if (layout, variant) in NAMED_LAYOUTS:
            write(name + "_names", oracle.layout_map(layout, variant, "", 1), named)
    write("mixed", mixed_map(1, kept), known)
    write("capitals", capitals_map(kept, letter_cases(oracle, kept)[0]), known)
    write_characters(oracle, kept)
    write_sequences(oracle, kept)
    print("bytes", sum(f.stat().st_size for f in DATA.iterdir()))


if __name__ == "__main__":
    work = sys.argv[1] if len(sys.argv) > 1 else "all"
    the_oracle = Oracle()
    the_kept = Kept(the_oracle)
    if work in ("tables", "all"):
        write_tables(the_oracle, the_kept)
    if work in ("answers", "all"):
        write_answers(the_oracle, the_kept)
