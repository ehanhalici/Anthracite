"""The units of src/ whose C depends on the drawing backend: those that reach src/gfx/gfx.sats, whose
Rend and Tex are the backend's own, and all of src/gfx_cpu. A program that draws with the processor
needs its own compilation of each of them (cmake/InfrastructureTests.cmake).

usage: drawing_units.py <source directory> <list file>

Writes the list, one unit a line. 1 when it was another one before: the build is configured for that.
"""
import os
import sys

TREE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(TREE, "tools", "depgen"))
from ats_depfile import COMMENT_RE, IMPORT_RE, resolve  # noqa: E402

# what draws in another way, opens a window, or is the program itself
APART = ("gfx_", "surf_", "win_", "os_", "main.dats")


def imports(path, src):
    with open(path, encoding="utf-8", errors="replace") as file:
        text = COMMENT_RE.sub(" ", file.read())
    found = (resolve(path, name, [src]) for name in IMPORT_RE.findall(text))
    return [dep for dep in found if dep]


def units(src):
    """The files that reach the drawing interface, by going from it to whoever names it."""
    files = [os.path.join(top, name) for top, _, names in os.walk(src) for name in names
             if name.endswith((".sats", ".hats", ".dats"))]
    named_by = {}
    for path in files:
        for dep in imports(path, src):
            named_by.setdefault(dep, []).append(path)
    reached, waiting = set(), [os.path.join(src, "gfx", "gfx.sats")]
    while waiting:
        path = waiting.pop()
        if path not in reached:
            reached.add(path)
            waiting += named_by.get(path, [])
    names = sorted(os.path.relpath(path, src) for path in files if path.endswith(".dats"))
    return [name for name in names
            if name.startswith("gfx_cpu" + os.sep)
            or os.path.join(src, name) in reached and not name.startswith(APART)]


def main():
    src, listed = os.path.abspath(sys.argv[1]), sys.argv[2]
    now = "\n".join(units(src)) + "\n"
    before = None
    if os.path.exists(listed):
        with open(listed, encoding="utf-8") as file:
            before = file.read()
    if now == before:
        return 0
    os.makedirs(os.path.dirname(os.path.abspath(listed)), exist_ok=True)
    with open(listed, "w", encoding="utf-8") as file:
        file.write(now)
    print("the units that draw changed: run the build again")
    return 1


if __name__ == "__main__":
    sys.exit(main())
