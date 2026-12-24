#!/usr/bin/env python3
"""verify_win_pure.py WIN_PURE_CONTRACTS [PREFIX...]: what src/os_win decides without a call, held against the same
rules written here from the documentation of Windows, over cases by hand and cases by chance.

PREFIX: what the program is started with (wine)."""
import pathlib
import random
import re
import struct
import subprocess
import sys
import tempfile

SEED = 1809


def asked(command, rule, cases):
    """The line the runner tells of each case."""
    with tempfile.TemporaryDirectory(prefix="anthracite-win-pure-") as work:
        file = pathlib.Path(work, "cases")
        file.write_bytes(b"".join(struct.pack("<I", len(c)) + c for c in cases))
        res = subprocess.run([*command, rule, str(file)], capture_output=True, timeout=120)
    lines = res.stdout.decode().replace("\r\n", "\n").splitlines()
    assert res.returncode == 0 and lines[-1:] == ["event=win_pure_contracts live=0"], (rule, res.returncode, lines[-1:], res.stderr[-300:])
    assert len(lines) == len(cases) + 1, (rule, len(lines), len(cases))
    return lines[:-1]


def held(command, rule, cases, expected):
    cases = list(cases)
    for case, line in zip(cases, asked(command, rule, cases)):
        assert line == expected(case), (rule, case[:200], line[:400], expected(case)[:400])
    print(f"event=win_pure rule={rule} cases={len(cases)}")


# ---- Paths and names ----

DEVICES = re.compile(rb"(con|prn|aux|nul|conin\$|conout\$|(com|lpt)([1-9]|\xc2\xb9|\xc2\xb2|\xc2\xb3)) *(\..*)?", re.I | re.S)


def name_ok(name, dots=False):
    if dots and name in (b".", b".."):
        return True
    if not 1 <= len(name) <= 255 or name[-1:] in (b" ", b"."):
        return False
    if any(c < 32 or c in b'"*:<>?/\\|' for c in name):
        return False
    return not DEVICES.fullmatch(name)


def parts_ok(rest):
    """Parts between single or repeated slashes; one at the end is let through, as everywhere in the program."""
    return all(name_ok(p, dots=True) for p in rest.split(b"/") if p)


def path_told(path):
    """(whether it is sound, whether it is whole, how it is spelled)"""
    spelled = path.replace(b"/", b"\\")
    if path[:2] == b"//":
        parts = path[2:].split(b"/")
        if len(parts) < 2 or not name_ok(parts[0]) or not name_ok(parts[1]) or parts[1].lower() in (b"pipe", b"mailslot"):
            return False, False, b""
        return parts_ok(b"/".join(parts[2:])), True, spelled
    if re.match(rb"[A-Za-z]:", path):
        if path[2:] and path[2:3] != b"/":
            return False, False, b""
        return parts_ok(path[2:]), True, spelled + (b"" if path[2:] else b"\\")
    return bool(path) and parts_ok(path), False, spelled


def path_line(path):
    sound, whole, spelled = path_told(path)
    line = f"{sound:d} {name_ok(path):d}"
    if sound:
        line += f" {whole:d} {spelled.hex()}"
        if whole:
            free = b"\\\\?\\UNC\\" + spelled[2:] if spelled[:2] == b"\\\\" else b"\\\\?\\" + spelled
            line += " " + free.hex()
    return line


def paths(rnd):
    plain = ["a", "a.md", "C:/a", "C:/", "C:", "c:/Users/x/not.md", "//server/share", "//server/share/a", "//server/share/", "a/b", "./a", "../a",
             "Günlük/İğdır.md", "ملاحظات.md", "日本 📝.md", ".hidden", "..two", "a.b.c", "console.md", "com10", "com", "nul1", "xcon", "lpt", "conin$x",
             "a" * 255, "C:/" + "a" * 255, "a//b", "/", "/a", "a/"]
    refused = ["", "C:a", "C:a/b", "//./a", "//?/C:/a", "//server", "//server/", "//", "///", "//server//a", "//a/pipe/x", "//a/MailSlot/x",
               "a\\b", "C:\\a", "note.md:x", "a:", "a?b", "a*", "a<b", "a>b", "a|b", 'a"b', "a\tb", "a\nb", "\x01", "note.", "note ", "note. ", "...",
               "a/note./b", "a/ /b", " ", "CON", "con", "con.md", "CON .md", "nul", "NUL.tar.gz", "a/aux/b", "AUX.", "prn", "com1", "COM9.txt", "com0", "lpt1", "LPT9",
               "com¹", "lpt².md", "COM³", "conin$", "CONOUT$", "conout$.x", "a" * 256, "C:/" + "a" * 256, "1:/a", "ab:/c", ":/a", "C:/a:b"]
    yield from (p.encode() for p in plain + refused)
    words = [b"a", b"/", b"/", b"\\", b".", b"..", b" ", b":", b"C:", b"//", b"con", b"NUL", b"com1", b"lpt\xc2\xb2", b"x.md", "ş".encode(), b"?", b"$", b"conin$", b"\x1f", b"pipe", b"-"]
    for _ in range(6000):
        yield b"".join(rnd.choice(words) for _ in range(rnd.randint(1, 7)))


def fnv(data):
    h = 14695981039346656037
    for byte in data:
        h = (h ^ byte) * 1099511628211 % 2**64
    return b"%016x" % h


def whole_characters(name, size):
    return name[:size].decode(errors="ignore").encode() if len(name) > size else name


def beside_name(name, use, number):
    made = b".anthracite-%s-%s-%03d-%s.tmp" % (use, fnv(name), number, whole_characters(name, 200))
    assert len(made) <= 255
    return made


def beside_line(name):
    """A name is the program's own when it is the one made for the name it says; a cut name's hash is taken as told."""
    told = re.fullmatch(rb"\.anthracite-(new|staged|old)-([0-9a-f]{16})-([0-9]{3})-(.+)\.tmp", name, re.S)
    if not told or b"/" in told[4] or told[4] in (b".", b".."):
        return "none"
    use, digits, _, kept = told.groups()
    if len(kept) > 200 or (len(kept) < 197 and digits != fnv(kept)):
        return "none"
    return use.decode() + " " + kept.hex()


def beside_names(rnd):
    for path in note_paths(rnd):
        name = path[path.rfind(b"/") + 1:]
        if name in (b"", b".", b".."):
            continue
        made = beside_name(name, rnd.choice([b"new", b"staged", b"old"]), rnd.randrange(1000))
        yield made
        at = rnd.randrange(len(made))
        yield made[:at] + rnd.choice([b"", b"0", b"a", b"G", b"/", b"-"]) + made[at + 1:]
    for name in (b"", b".anthracite.tmp", b".anthracite-new-.tmp", b".anthracite-new-" + fnv(b"") + b"-000-.tmp", b"not.md.tmp",
                 b".anthracite-new-" + fnv(b"note") + b".tmp", b".anthracite-old-" + fnv(b"a") + b"-1000-a.tmp",
                 b".anthracite-old-" + fnv(b"a") + b"-00-a.tmp", b".anthracite-old-" + b"g" * 16 + b"-000-" + b"a" * 200 + b".tmp",
                 b".anthracite-old-" + b"0" * 16 + b"-000-" + b"a" * 201 + b".tmp", b"x" + beside_name(b"a", b"new", 0)):
        yield name


def name_line(path):
    cut = path.rfind(b"/") + 1
    folder, name = path[:cut], path[cut:]
    kept = whole_characters(name, 200)
    kept = bytes(95 if c <= 32 or c in b'"*:<>?\\|' else c for c in kept)
    copy = fnv(path) + b"_" + (kept[:-1] + b"_" if kept[-1:] == b"." else kept)
    beside = [b"" if name in (b"", b".", b"..") else folder + beside_name(name, use, number)
              for use, number in ((b"new", 0), (b"staged", 40), (b"old", 7), (b"old", 999))]
    return "name " + " ".join(t.hex() for t in (copy, *beside))


def note_paths(rnd):
    for p in ("a", "C:/x/not.md", "x/", "", ".", "..", "x/..", "x/...", "/kasa/not.md", "a.", "a ", 'x/a"*:<>?\\|b', "x/" + "ş" * 100, "x/a" + "ş" * 100, "x/" + "📝" * 60, "y" * 255):
        yield p.encode()
    for _ in range(500):
        yield "".join(rnd.choice("aş📝/. *:م") for _ in range(rnd.randint(1, 90))).encode()


# ---- Links ----

def link_line(url):
    scheme = re.match(rb"(?i)https?://.|mailto:.", url, re.S)
    return "outside" if scheme and not re.search(rb'[\x00-\x20"\x7f]', url) else "refused"


def links(rnd):
    for u in ("http://a", "HTTPS://Örnek.org/a?b=c#d", "mailto:a@b.c", "MailTo:x", "http://", "https://", "mailto:", "http:a", "file:///C:/Windows/System32/calc.exe",
              "C:/Windows/System32/calc.exe", "calc.exe", "//server/share/x.exe", "\\\\server\\x", "javascript:alert(1)", "ms-settings:", "shell:startup", " http://a",
              "http://a b", 'http://a" x', "http://a\n", "httpx://a", "ftp://a", "", "search-ms:query=x", "note.md", "http//a", "https:/a"):
        yield u.encode()
    for _ in range(2000):
        yield "".join(rnd.choice(["http", "https", ":", "/", "//", "mailto", "a", " ", '"', "S", "file", "%20"]) for _ in range(rnd.randint(1, 7))).encode()


# ---- Times and counts ----

TICKS, START = 10**7, 11644473600


def time_line(case):
    ticks = struct.unpack("<Q", case)[0]
    ticks = 0 if ticks >= 2**63 else ticks
    seconds, part = ticks // TICKS - START, ticks % TICKS * 100
    # the second in which the count of Windows ends is one it cannot count to its end
    back = ticks if ticks and seconds < 2**63 // TICKS - START else -1
    return f"{ticks} {seconds} {part} {back} {ticks >> 32} {ticks & 0xFFFFFFFF}"


def seconds_line(case):
    seconds, part = struct.unpack("<qI", case)
    ticks = (seconds + START) * TICKS + part // 100
    return str(ticks if -START <= seconds < 2**63 // TICKS - START and ticks > 0 else -1)


def seconds_cases(rnd):
    last = 2**63 // TICKS - START
    for s in (-START - 1, -START, -START + 1, -1, 0, 1, last - 1, last, last + 1, 2**62, -2**62, 2**63 - 1, -2**63, 1766540000):
        for part in (0, 1, 99, 100, 999999999, 477580700, 477580800):
            yield struct.pack("<qI", s, part)
    for _ in range(2000):
        yield struct.pack("<qI", rnd.randint(-START - 5, last + 5), rnd.randint(0, 999999999))


def count_line(case):
    ticks, per_second = struct.unpack("<qq", case)
    if ticks < 0 or per_second <= 0:
        return "0"
    whole, part = divmod(ticks, per_second)
    # held at the last whole second 64 bits count the nanoseconds of; a clock past 2^33 ticks a second tells seconds
    return str(min(whole, 9223372035) * 10**9 + (part * 10**9 // per_second if per_second <= 2**33 else 0))


def counts(rnd):
    edge = (0, 1, -1, 10**7, 3 * 10**9, 2**31, 2**32, 2**62, 2**63 - 1, -2**63)
    yield from (struct.pack("<qq", a, b) for a in edge for b in edge)
    for _ in range(2000):
        yield struct.pack("<qq", rnd.getrandbits(rnd.randint(1, 63)), rnd.choice([10**7, 3579545, 24 * 10**6, rnd.randint(1, 5 * 10**9)]))


# ---- Changes ----

CAME, WENT, WRITTEN, AWAY, HERE = 1, 2, 3, 4, 5
KINDS = {1: "came", 2: "went", 3: "written", 4: "away", 5: "here"}


def records(changes):
    """The bytes of FILE_NOTIFY_INFORMATION for (action, name) after (action, name)."""
    out = b""
    for i, (action, name) in enumerate(changes):
        units = name if isinstance(name, bytes) else name.encode("utf-16-le")
        body = struct.pack("<II", action, len(units)) + units
        body += b"\0" * (-(len(body) + 4) % 4)
        out += struct.pack("<I", 0 if i + 1 == len(changes) else len(body) + 4) + body
    return out


SHORT = re.compile(r"[^.]*~[0-9]+(\..{0,3})?", re.S)


def is_short(part):
    stem = part.split(".")[0]
    return bool(SHORT.fullmatch(part)) and len(stem.encode()) <= 8 and len(part.encode()) - len(stem.encode()) <= 4


def changes_line(case):
    """The rules of change_records.sats over a chain that is read as far as it is one."""
    told, whole, o = [], True, 0
    if len(case) < 12:
        return "some 0"
    while True:
        step, action, size = struct.unpack_from("<III", case, o)
        if size >= 2**31 or size % 2 or o + 12 + size > len(case):
            whole = False
            break
        units = case[o + 12:o + 12 + size]
        try:
            name = units.decode("utf-16-le")
        except UnicodeDecodeError:
            name = None
        if action not in KINDS or not name or "\0" in name:
            whole = False
        else:
            note(told, name.replace("\\", "/"), action)
        if step == 0:
            break
        if step >= 2**31 or step % 4 or step < 12 + size or o + step + 12 > len(case):
            whole = False
            break
        o += step
    line = f"{'all' if whole else 'some'} {len(told)}"
    return line + "".join(f" {KINDS[kind]}:{path.encode().hex()}" for path, kind in reversed(told))


def note(told, path, action):
    parts = path.split("/")
    if any(p.startswith(".") for p in parts):
        return
    for i, part in enumerate(parts):
        if is_short(part):
            path, action = "/".join(parts[:i]), CAME
            break
    last = next((i for i in range(len(told) - 1, max(len(told) - 257, -1), -1) if told[i][0] == path), None)
    before = told[last][1] if last is not None else None
    if action == WRITTEN and before not in (None, WENT):
        return
    if action == CAME and before == CAME:
        return
    if before == WRITTEN or before == WENT and action in (CAME, HERE):
        told[last] = (path, action)
        return
    told.append((path, action))


def changes(rnd):
    yield from (records(c) for c in (
        [(CAME, "a.md")], [(CAME, "a.md"), (WRITTEN, "a.md"), (WRITTEN, "a.md")], [(WENT, "a.md"), (HERE, "a.md"), (WRITTEN, "a.md")],
        [(AWAY, "a"), (HERE, "b")], [(AWAY, "a"), (HERE, "b"), (AWAY, "b"), (HERE, "a")], [(CAME, "d\\e\\f.md")], [(CAME, ".git\\x"), (CAME, "d\\.x"), (WRITTEN, "d")],
        [(WRITTEN, "NOTLAR~1.MD")], [(WRITTEN, "d\\NOTLAR~1.MD")], [(CAME, "GNLKLE~1\\a.md")], [(CAME, "a~b.md")], [(CAME, "a~1.html")], [(CAME, "longname~1.md")],
        [(CAME, "Günlük İğdır.md"), (CAME, "ملاحظات.md"), (CAME, "📝.md")], [(6, "a")], [(0, "a")], [(CAME, "")], [(CAME, "x" * 5000)], [(CAME, "a"), (WENT, "a")],
        [(CAME, b"\x3d\xd8")], [(CAME, b"\x1e\xdd\x61\x00")], [(CAME, b"\0\0")], [(CAME, "a"), (CAME, b"\x3d\xd8"), (CAME, "b")]))
    good = records([(CAME, "bir.md"), (WRITTEN, "iki.md"), (AWAY, "üç.md")])
    yield from (good[:n] for n in range(len(good)))
    yield records([(CAME, "a")])[:8] + struct.pack("<I", 1) + b"a\0"        # half a unit
    yield b""
    for at in range(0, len(good) - 3):
        for word in (0, 1, 2, 3, 4, 8, 11, 12, 13, len(good), 2**31 - 1, 2**31, 2**32 - 1, 2**32 - 12):
            yield good[:at] + struct.pack("<I", word) + good[at + 4:]
    names = ["a", "b", "d\\a", "d", ".x", "A~1", "d\\B~2.MD", "ş", "📝"]
    for _ in range(4000):
        yield records([(rnd.randint(1, 5), rnd.choice(names)) for _ in range(rnd.randint(1, 12))])
    yield records([(CAME, "n%d" % i) for i in range(1500)] + [(WRITTEN, "n0"), (WRITTEN, "n1499")])


# ---- The command line ----

def words_of(line):
    """As "Parsing C command-line arguments" and CommandLineToArgvW say; an empty line has no words."""
    words, i = [], 0
    if not line:
        return words
    if line[:1] == b'"':
        end = line.find(b'"', 1)
        words.append(line[1:end] if end >= 0 else line[1:])
        i = end + 1 if end >= 0 else len(line)
    else:
        end = min((line.find(c) for c in (b" ", b"\t") if c in line), default=len(line))
        words.append(line[:end])
        i = end
    while True:
        while line[i:i + 1] in (b" ", b"\t"):
            i += 1
        if i >= len(line):
            return words
        # quotes: how many stand open, of which the third in a row is one of the word
        word, quotes = b"", 0
        while i < len(line):
            c = line[i:i + 1]
            if c == b"\\":
                run = len(line[i:]) - len(line[i:].lstrip(b"\\"))
                i += run
                if line[i:i + 1] != b'"':
                    word += b"\\" * run
                    continue
                word += b"\\" * (run // 2)
                if run % 2:
                    word += b'"'
                    i += 1
            elif c == b'"':
                while line[i:i + 1] == b'"':
                    i, quotes = i + 1, quotes + 1
                    if quotes == 3:
                        word, quotes = word + b'"', 0
                quotes %= 2
            elif c in (b" ", b"\t") and not quotes:
                break
            else:
                word += c
                i += 1
        words.append(word)


def command_line(line):
    words = words_of(line)[:63]
    return str(len(words)) + "".join(f" {len(w)}:{w.hex()}/{(w if w[:1] == b'-' else w.replace(bytes([92]), b'/')).hex()}" for w in words)


def commands(rnd):
    # the table of "Parsing C command-line arguments", and the program's own word
    for rest, told in ((r'"a b c" d e', ["a b c", "d", "e"]), (r'"ab\"c" "\\" d', ['ab"c', "\\", "d"]), (r'a\\\b d"e f"g h', [r"a\\\b", "de fg", "h"]),
                       (r'a\\\"b c d', [r'a\"b', "c", "d"]), (r'a\\\\"b c" d e', [r"a\\b c", "d", "e"]), (r'""', [""]), (r'a "" b', ["a", "", "b"])):
        line = ("x.exe " + rest).encode()
        assert words_of(line) == [b"x.exe", *(t.encode() for t in told)], (rest, words_of(line))
        yield line
    for line in ("x", '"C:\\Program Files\\a.exe" b', '"unclosed a b', "x  \t a\t\tb ", "", " a b", 'x "C:\\kasa\\not.md" C:\\x\\', "x -v\\a", "x " + "a " * 100, "ş 'a b'"):
        yield line.encode()
    for _ in range(6000):
        yield b"x " + b"".join(rnd.choice([b"a", b"b", b" ", b"\t", b'"', b"\\", b"\\\\", "ş".encode()]) for _ in range(rnd.randint(0, 14)))


# ---- The processors ----

CORE, CACHE = 0, 2


def machine(cores, caches, group=0):
    """RelationProcessorCore and RelationCache records of SYSTEM_LOGICAL_PROCESSOR_INFORMATION_EX: (group, mask); (level, kind, bytes, group, mask)."""
    out = struct.pack("<H", group)
    for g, mask in cores:
        out += struct.pack("<IIBB20xH", CORE, 48, 0, 0, 1) + struct.pack("<QH6x", mask, g)
    for level, kind, size, g, mask in caches:
        out += struct.pack("<IIBBHIi18xH", CACHE, 56, level, 8, 64, size, kind, 1) + struct.pack("<QH6x", mask, g)
    return out


def machines():
    eight = [(0, 3 << (2 * i)) for i in range(4)]
    caches = [(2, 0, 1 << 20, 0, 3 << (2 * i)) for i in range(4)] + [(3, 0, 32 << 20, 0, 255), (1, 1, 32768, 0, 3)]
    yield machine(eight, caches), "0 3 12 48 192 L2 3 1048576 1 L3 255 33554432"
    yield machine(eight, []), "0 3 12 48 192 L2 0 0 0 L3 0 0"
    yield machine([(0, 1), (0, 2)], [(2, 0, 4096, 0, 3)]), "0 1 2 L2 3 4096 2 L3 0 0"
    yield machine([(0, 1), (1, 2)], [(2, 0, 4096, 1, 3)], 1), "48 2 L2 3 4096 1 L3 0 0"
    # a cache of instructions alone is none of data
    yield machine([(0, 1)], [(2, 1, 4096, 0, 1)]), "0 1 L2 0 0 0 L3 0 0"
    yield b"\0\0", "-1 L2 0 0 0 L3 0 0"


# ---- The holder of the lock ----

def pid_line(case):
    digits = re.match(rb"[0-9]*", case[:64])[0]
    pid = int(digits or b"0")
    # as in src/os_posix: ten digits are read only where every last one leaves an int
    pid = pid if pid < 2147483640 else 0
    return f"{pid} " + (b"%d\n" % pid).hex()


def pids():
    return [b"", b"1", b"0", b"12\n", b"2147483639\n", b"2147483640\n", b"2147483647\n", b"2147483648\n", b"99999999999999999999", b"x1", b"-5", b"7 8", b"0012\n", b"\n5", b"4294967295"]


def main():
    command, rnd = [*sys.argv[2:], sys.argv[1]], random.Random(SEED)
    held(command, "path", paths(rnd), path_line)
    held(command, "name", note_paths(rnd), name_line)
    held(command, "beside", beside_names(rnd), beside_line)
    held(command, "link", links(rnd), link_line)
    times = [0, 1, 9, TICKS, START * TICKS, START * TICKS - 1, 2**63 - 1, 2**63, 2**64 - 1, 2**32, 2**32 - 1]
    held(command, "time", (struct.pack("<Q", t) for t in times + [rnd.getrandbits(rnd.randint(1, 64)) for _ in range(2000)]), time_line)
    held(command, "seconds", seconds_cases(rnd), seconds_line)
    held(command, "count", counts(rnd), count_line)
    held(command, "change", changes(rnd), changes_line)
    held(command, "command", commands(rnd), command_line)
    table = dict(machines())
    held(command, "machine", table, table.get)
    whole = next(iter(table))
    # records that are cut or say a wrong size end the walk, and nothing else happens
    asked(command, "machine", [whole[:n] for n in range(2, len(whole))] + [whole[:i] + bytes([b]) + whole[i + 1:] for i in range(2, 100) for b in (0, 1, 255)])
    held(command, "pid", pids(), pid_line)
    return 0


if __name__ == "__main__":
    sys.exit(main())
