"""Every number of the Wayland protocol the window uses (src/win_wl/wl_proto.sats), and the arguments of every
request it makes (src/win_wl/wl_requests.sats, .dats), against the protocol's own description
(tests/win_wl/protocol).

usage: check_protocol.py
"""
import collections
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from fake_compositor import FACES  # noqa: E402

ROOT = pathlib.Path(__file__).parents[2]
WINDOW = ROOT / "src" / "win_wl"
KERNEL = {"BTN_LEFT": 0x110, "BTN_RIGHT": 0x111, "BTN_MIDDLE": 0x112}
GLOBALS_OF_NOBODY = {"wl_display": 1, "wl_registry": 1, "wl_callback": 1}
ERRORS = []


def wrong(*words):
    ERRORS.append(" ".join(str(w) for w in words))


def without_comments(text):
    return re.sub(r"\(\*.*?\*\)", lambda m: " " * len(m.group(0)), text, flags=re.S)


def split_name(rest):
    """The interface at the beginning of the name, and what follows it."""
    found = [face for face in FACES if rest == face or rest.startswith(face + "_")]
    face = max(found, key=len, default=None)
    return face, rest[len(face) + 1:] if face else rest


def words_of(args):
    """The words of the arguments at least: a text or a list has one for its length, a descriptor none."""
    return sum(kind != "fd" for kind, *_ in args)


def tops(numbers):
    """The version every interface has at most: that of the global it comes from, which is asked for at TOP."""
    top = dict(GLOBALS_OF_NOBODY)
    waiting = []
    for name, number in numbers.items():
        if name.startswith("TOP_"):
            top[name[4:]] = number
            waiting.append(name[4:])
    while waiting:
        face = waiting.pop()
        for message in [*FACES[face].requests, *(m for _, m in FACES[face].events.values())]:
            for kind, _, made, _ in message.args:
                if kind == "new_id" and made not in top:
                    top[made] = top[face]
                    waiting.append(made)
    return top


def lows(numbers, top):
    """The version every interface has at least, by the same way."""
    low = {face: 1 for face in top}
    for face in top:
        if f"LOW_{face}" in numbers:
            low[face] = numbers[f"LOW_{face}"]
    waiting = [name[4:] for name in numbers if name.startswith("LOW_")]
    seen = set(waiting) | set(GLOBALS_OF_NOBODY)
    while waiting:
        face = waiting.pop()
        for message in [*FACES[face].requests, *(m for _, m in FACES[face].events.values())]:
            for kind, _, made, _ in message.args:
                if kind == "new_id" and made not in seen:
                    low[made] = low[face]
                    seen.add(made)
                    waiting.append(made)
    return low


def enum_values():
    import xml.etree.ElementTree as ElementTree
    from fake_compositor import PROTOCOL
    values = {}
    for path in PROTOCOL.glob("*.xml"):
        for face in ElementTree.parse(path).getroot().findall("interface"):
            for enum in face.findall("enum"):
                for entry in enum.findall("entry"):
                    name = f"{face.get('name')}_{enum.get('name')}_{entry.get('name')}"
                    values[name] = int(entry.get("value"), 0)
    return values


def check_numbers(numbers):
    top = tops(numbers)
    low = lows(numbers, top)
    enums = enum_values()
    counts = collections.Counter()
    for name, number in numbers.items():
        kind, _, rest = name.partition("_")
        counts[kind] += 1
        if name in KERNEL:
            if number != KERNEL[name]:
                wrong(name, "is", number, "and not", KERNEL[name])
            continue
        if kind == "EN":
            if enums.get(rest) != number:
                wrong(name, "is", number, "and not", enums.get(rest))
            continue
        face, rest = split_name(rest)
        if face is None:
            wrong(name, "names no interface")
        elif kind == "TOP":
            if not numbers.get(f"LOW_{face}", 0) <= number <= FACES[face].version:
                wrong(name, "is", number, "of", FACES[face].version)
        elif kind == "LOW":
            if number < 1 or f"TOP_{face}" not in numbers:
                wrong(name, "is", number)
        elif kind == "OP":
            at = {m.name: (i, m) for i, m in enumerate(FACES[face].requests)}
            if rest not in at or at[rest][0] != number:
                wrong(name, "is", number, "and not", at.get(rest, ("there",))[0])
            elif at[rest][1].since > low[face]:
                wrong(name, "is of version", at[rest][1].since, "and", face, "may be of", low[face])
        elif kind == "EV":
            if rest not in FACES[face].events or FACES[face].events[rest][0] != number:
                wrong(name, "is", number, "and not", FACES[face].events.get(rest, ("there",))[0])
            elif FACES[face].events[rest][1].since > top[face]:
                wrong(name, "is of version", FACES[face].events[rest][1].since, "and", face, "at most of", top[face])
        elif kind == "LEN":
            if rest not in FACES[face].events:
                wrong(name, "is of no event")
            elif number != 2 + words_of(FACES[face].events[rest][1].args):
                wrong(name, "is", number, "and not", 2 + words_of(FACES[face].events[rest][1].args))
        elif kind == "AT":
            check_place(name, number, face, rest)
        else:
            wrong(name, "is a number nobody checks")
    return counts


def check_place(name, number, face, rest):
    """The word an argument is in: after the head and the arguments before it, each of them one word."""
    for event, (_, message) in FACES[face].events.items():
        for i, (_, argument, *_) in enumerate(message.args):
            if rest == f"{event}_{argument}":
                before = message.args[:i]
                if any(kind in ("string", "array") for kind, *_ in before):
                    wrong(name, "comes after a text: it has no place of its own")
                elif number != 2 + words_of(before):
                    wrong(name, "is", number, "and not", 2 + words_of(before))
                return
    wrong(name, "is no argument of an event")


def check_interfaces(text):
    """The interfaces have numbers of their own, and constructors that go with them."""
    given = dict((name, int(n)) for name, n in re.findall(r"^stadef K_(\w+) = (\d+)", text, re.M))
    if len(set(given.values())) != len(given):
        wrong("two interfaces have one number")
    for face in given:
        if face not in FACES:
            wrong("K_" + face, "names no interface")
        if not re.search(rf"\| IF_{face}\(K_{face}\) of \(\)", text):
            wrong("IF_" + face, "is not that of", face)
    return len(given)


KINDS = {
    "int": r"Word", "uint": r"Word", "fixed": r"Word", "string": r"ShortText",
    "object": r"Object(?:Or0)?\(K_{0}\)", "new_id": r"Object\(K_{0}\)",
}


def check_requests(declared, implemented, numbers):
    """Each function's arguments are those of the request, by name, kind and order, and go out in that order."""
    names = re.findall(r"^fun (\w+)", declared, re.M)
    marked = set(re.findall(r"\(\* \+ fd \*\)\s*fun (\w+)", declared))
    declared = without_comments(declared)
    for name in names:
        face, rest = split_name(name)
        request = next((m for m in FACES[face].requests if m.name == rest), None) if face else None
        if request is None:
            wrong(name, "is no request")
            continue
        body = re.search(rf"^fun {name}\b.*?\(\n(.*?)\n\):(.*?)$", declared, re.S | re.M)
        given = [tuple(p.strip().split(": ", 1)) for p in body.group(1).split(",\n")][2:]
        if given[0] != ("self", f"Object(K_{face})"):
            wrong(name, "is sent to", given[0])
        args = [a for a in request.args if a[0] != "fd"]
        if (len(args) != len(request.args)) != (name in marked):
            wrong(name, "and its descriptor: the mark (+ fd) is wrong")
        if name == "wl_registry_bind":          # its new object says what it is
            args = [("uint", "name", None, False), ("string", "interface", None, False),
                    ("uint", "version", None, False), ("new_id", "id", None, False)]
        if [n for n, _ in given[1:]] != [a[1] for a in args]:
            wrong(name, "has", [n for n, _ in given[1:]], "and not", [a[1] for a in args])
            continue
        for (argument, kind), (needed, _, of, null) in zip(given[1:], args):
            pattern = KINDS[needed].format(of) if of else KINDS[needed].format(r"\w+").replace(r"K_\w+", r"\w+")
            if not re.fullmatch(pattern, kind):
                wrong(name, argument, "is a", kind, "and not a", needed, of or "")
            if kind.startswith("ObjectOr0") and not null:
                wrong(name, argument, "may not be null")
        count = re.search(r"int\(m \+ (\d+)\)", body.group(2))
        if count and int(count.group(1)) != 2 + words_of(request.args):
            wrong(name, "has", count.group(1), "words and not", 2 + words_of(request.args))
        code = re.search(rf"^implement {name}(?:\{{[^}}]*\}})*\((.*?)\) =(.*?)(?=^implement |\Z)", implemented, re.S | re.M)
        if not code:
            wrong(name, "is not implemented")
            continue
        parameters = [p.strip() for p in code.group(1).split(",")]
        if parameters != [n for n, _ in body_names(body.group(1))]:
            wrong(name, "is implemented with the parameters", parameters)
        if re.findall(r"\bOP_\w+", code.group(2)) != [f"OP_{name}"]:
            wrong(name, "is sent as", re.findall(r"\bOP_\w+", code.group(2)))
        used = [n for n in re.findall(r"\b\w+\b", code.group(2)) if n in {a[1] for a in args}]
        if used != [a[1] for a in args]:
            wrong(name, "writes", used, "and not", [a[1] for a in args])
    for name in numbers:
        if name.startswith("OP_") and name[3:] not in names:
            wrong(name, "is of no function")
    return len(names)


def body_names(parameters):
    return [tuple(p.strip().split(": ", 1)) for p in parameters.split(",\n")]


def check_used(numbers):
    """A number nothing uses is not there."""
    text = "\n".join(p.read_text() for p in WINDOW.iterdir() if p.name != "wl_proto.sats")
    words = set(re.findall(r"\w+", text))
    for name in numbers:
        if name not in words:
            wrong(name, "is used nowhere")


def main():
    text = without_comments((WINDOW / "wl_proto.sats").read_text())
    pairs = re.findall(r"^#define (\w+) (\d+)$", text, re.M)
    numbers = {name: int(n) for name, n in pairs}
    if len(pairs) != len(numbers) or len(pairs) != len(re.findall(r"#define", text)):
        wrong("a number is there twice, or is no number")
    counts = check_numbers(numbers)
    faces = check_interfaces(text)
    requests = check_requests((WINDOW / "wl_requests.sats").read_text(),
                              without_comments((WINDOW / "wl_requests.dats").read_text()), numbers)
    check_used(numbers)
    # the numbers of the protocol are in that one file
    for path in sorted(WINDOW.iterdir()):
        if path.name != "wl_proto.sats":
            for name in re.findall(r"#define ((?:OP|EV|LEN|AT|EN|TOP|LOW)_\w+)", path.read_text()):
                wrong(name, "is defined in", path.name)
    for error in ERRORS:
        print("error:", error)
    told = " ".join(f"{kind}={n}" for kind, n in sorted(counts.items()))
    print(f"event=wayland_protocol interfaces={faces} requests={requests} {told} errors={len(ERRORS)}")
    return 1 if ERRORS else 0


if __name__ == "__main__":
    sys.exit(main())
