#!/usr/bin/env python3
"""Module boundary check for src/.

A module is a directory under src/. Its public face is the set of .sats files
directly in that directory (not under private/, not named *_internal.*). Its
private parts are:
  - every file under a `private/` path segment of the module directory,
  - every file named *_internal.sats / *_internal.hats,
  - every .dats / .hats file (implementation and include groups).

Modules nest: a private part of module D is open to every file under D
(D's own files and its sub-modules), never to a sibling or an outside module.
src/ itself is not a package: files directly in src/ are each their own module.

Rules:
  M001  a file may #include / staload a private part only of a module that
        contains it (its own module or an enclosing package).
  M002  a file may `implement` only functions declared in the .sats of a
        module that contains it (a module does not implement a sibling's or
        an outside module's interface).
  M003  a file may not `extern fun` a function implemented by a module that
        does not contain it (that bypasses the public face).
  M004  a test under tests/<area>/ may import private files only of the module
        that area tests (TEST_OWNERS); other test areas see public faces only.
  M005  raw outside-world faces (RAW_FACES: file system, X11 events, environment,
        arguments, clock, working directory, instance lock, fontconfig) are imported
        only by src/ingress/ and by their owners (src/os/,
        src/core_platform/). Every other importer must be listed, with the faces
        it imports, in tools/lint/ingress.toml [raw_face_importers]; the table
        only shrinks (`--freeze-ingress` prints the current one).
  M006  the ingress face (src/ingress/*.sats, the Ingress capability) is imported
        only by the shell (SHELL_MODULES); tests are harnesses and exempt. The proven core
        never holds the capability, so it cannot reach outside input itself.

Shared headers are open to everyone: every file under src/foundation/ and the
.hats files directly in src/ (common.hats).
Exit status 1 when a violation is found. `--graph` prints module dependencies.
"""
import os
import re
import sys
from collections import defaultdict

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
if "--root" in sys.argv:
    ROOT = os.path.abspath(sys.argv[sys.argv.index("--root") + 1])
SRC = os.path.join(ROOT, "src")

IMPORT_RE = re.compile(r'(#[ \t]*include|staload)[^\n"]*"([^"]+\.(?:sats|hats|dats|cats))"')
COMMENT_RE = re.compile(r'\(\*.*?\*\)|//[^\n]*', re.S)
EXTERN_RE = re.compile(r'^[ \t]*extern[ \t]+(?:fun|fn)[ \t]*(?:\{[^}]*\}[ \t]*)*([A-Za-z_][A-Za-z0-9_$]*)', re.M)
# White-box tests: tests/<area> may look inside exactly this module (and its sub-modules).
TEST_OWNERS = {
    "folds": "src/data_ast/folding",
    "font": "src/data_font",
    "image": "src/data_image",
    "search": "src/search",
    "text": "src/data_text",
}
# Faces through which data from outside the process enters (or leaves) the program.
# os/fs.sats also holds the process reads (mono_ns, rss_kb, c_getenv, c_getenv_opt, c_argc,
# c_argv, c_cwd, fs_instance_lock/unlock, c_fc_font, c_fc_arabic_font); os/fs_buf.sats their
# Buf forms (c_cwd_buf, c_fc_font_buf, c_fc_arabic_font_buf). core_platform/x11_events.sats
# holds the raw event reads of a Plat (plat_next, plat_reply, plat_read).
RAW_FACES = (
    "src/os/fs.sats",
    "src/os/fs_buf.sats",
    "src/os/file_stamp.sats",
    "src/os/vault_path.sats",
    "src/core_platform/x11.sats",
    "src/core_platform/x11_events.sats",
)
# Owners of the raw faces and the ingress layer itself.
RAW_FACE_OWNERS = ("src/os", "src/core_platform", "src/ingress")
# The imperative shell: the only modules that hold the Ingress capability.
SHELL_MODULES = ("src", "src/core_runtime", "src/ui_workspace/application", "src/ui_workspace/workers")
INGRESS_TOML = os.path.join(ROOT, "tools", "lint", "ingress.toml")
IMPL_RE = re.compile(r'^[ \t]*implement[ \t]*(?:\{[^}]*\}[ \t]*)*([A-Za-z_][A-Za-z0-9_$]*)', re.M)
DECL_RE = re.compile(r'^[ \t]*(?:fun|fn|prfun|castfn)[ \t]*(?:\{[^}]*\}[ \t]*)*([A-Za-z_][A-Za-z0-9_$]*)', re.M)


def rel(p):
    return os.path.relpath(p, ROOT)


def module_of(path):
    """The module directory of a file: its directory, cut at a private/ segment."""
    parts = rel(path).split(os.sep)[:-1]
    if "private" in parts:
        parts = parts[:parts.index("private")]
    return "/".join(parts)


def within(mod, owner):
    """mod is owner or nested under it (src itself encloses nothing)."""
    if owner == "src":
        return mod == owner
    return mod == owner or mod.startswith(owner + "/")


def is_private(path):
    r = rel(path)
    if r.startswith("src/foundation/") or (r.count("/") == 1 and r.endswith(".hats")):
        return False
    name = os.path.basename(r)
    if "/private/" in "/" + r:
        return True
    if re.search(r'_internal\.(sats|hats)$', name):
        return True
    return name.endswith(".dats") or name.endswith(".hats")


def resolve(importer, target):
    for base in (os.path.dirname(importer), SRC):
        p = os.path.normpath(os.path.join(base, target))
        if os.path.exists(p):
            return p
    return None


def strip_comments(text):
    return COMMENT_RE.sub(" ", text)


def files():
    for d, _, fs in os.walk(SRC):
        if "/.claude" in "/" + rel(d):
            continue
        for f in fs:
            # .dats.in templates are configured into real sources at build time: scan them too.
            if f.endswith((".sats", ".dats", ".hats", ".dats.in")):
                yield os.path.join(d, f)


def load_ingress_table():
    if not os.path.exists(INGRESS_TOML):
        return {}
    import tomllib
    with open(INGRESS_TOML, "rb") as f:
        return tomllib.load(f).get("raw_face_importers", {})


def ingress_rules(all_files, errors, notes):
    """M005 / M006 over src/ and tests/; returns {file: [raw faces]} for --freeze-ingress."""
    table = load_ingress_table()
    current = {}
    # Tests are harnesses (they set up their own world), so only src/ is held to the wall.
    for f in all_files:
        r = rel(f)
        text = strip_comments(open(f, encoding="utf-8", errors="replace").read())
        mod = module_of(f)
        faces = set()
        for _, target in IMPORT_RE.findall(text):
            p = resolve(f, target)
            if p is None:
                continue
            t = rel(p)
            if t in RAW_FACES and not any(within(mod, o) for o in RAW_FACE_OWNERS):
                faces.add(t)
            if t.startswith("src/ingress/") and t.endswith(".sats") and not r.startswith("src/ingress/"):
                if mod not in SHELL_MODULES:
                    errors.append(f"{r}: M006 imports the ingress capability {t} outside the shell "
                                  f"({', '.join(SHELL_MODULES)})")
        if faces:
            current[r] = sorted(faces)
            allowed = set(table.get(r, []))
            for t in sorted(faces - allowed):
                errors.append(f"{r}: M005 imports raw outside-world face {t}: go through src/ingress "
                              f"(or list it in tools/lint/ingress.toml while it is being moved)")
    for r, listed in sorted(table.items()):
        gone = set(listed) - set(current.get(r, []))
        if gone:
            notes.append(f"{r}: M005 table lists {', '.join(sorted(gone))} no longer imported: lower the table")
    return current


def main():
    graph = "--graph" in sys.argv
    errors = []
    deps = defaultdict(set)
    decls = defaultdict(set)          # function name -> modules declaring it in a .sats
    impls = []                        # (file, name)
    all_files = list(files())
    for f in all_files:
        text = strip_comments(open(f, encoding="utf-8", errors="replace").read())
        mod = module_of(f)
        for _, target in IMPORT_RE.findall(text):
            p = resolve(f, target)
            if p is None or not p.startswith(SRC):
                continue
            tmod = module_of(p)
            if tmod != mod:
                deps[mod].add(tmod)
            if is_private(p) and not within(mod, tmod):
                errors.append(f"{rel(f)}: M001 imports private {rel(p)} of module {tmod}")
        if f.endswith(".sats"):
            for name in DECL_RE.findall(text):
                decls[name].add(mod)
        for name in IMPL_RE.findall(text):
            impls.append((f, name))
    externs = []
    for f in all_files:
        text = strip_comments(open(f, encoding="utf-8", errors="replace").read())
        for name in EXTERN_RE.findall(text):
            externs.append((f, name))
    implemented = defaultdict(set)
    for f, name in impls:
        implemented[name].add(module_of(f))
    for f, name in externs:
        owners = implemented.get(name)
        mod = module_of(f)
        if owners and not any(within(mod, o) for o in owners):
            errors.append(f"{rel(f)}: M003 extern {name} implemented by {', '.join(sorted(owners))}")
    tests = os.path.join(ROOT, "tests")
    for d, _, fs in os.walk(tests):
        area = os.path.relpath(d, tests).split(os.sep)[0]
        owner = TEST_OWNERS.get(area)
        for x in fs:
            if not x.endswith((".sats", ".dats", ".hats")):
                continue
            f = os.path.join(d, x)
            text = strip_comments(open(f, encoding="utf-8", errors="replace").read())
            for _, target in IMPORT_RE.findall(text):
                p = resolve(f, target)
                if p is None or not p.startswith(SRC) or p.endswith(".dats") or not is_private(p):
                    continue
                if owner is None or not within(module_of(p), owner):
                    errors.append(f"{rel(f)}: M004 test imports private {rel(p)} of module {module_of(p)}")
    for f, name in impls:
        owners = decls.get(name)
        mod = module_of(f)
        if owners and not any(within(mod, o) for o in owners):
            errors.append(f"{rel(f)}: M002 implements {name} declared by {', '.join(sorted(owners))}")
    notes = []
    current = ingress_rules(all_files, errors, notes)
    if "--freeze-ingress" in sys.argv:
        print("[raw_face_importers]")
        for r, faces in sorted(current.items()):
            print(f'"{r}" = [' + ", ".join(f'"{x}"' for x in faces) + "]")
        return 0
    for n in notes:
        errors.append(n)
    if graph:
        for m in sorted(deps):
            print(m, "->", " ".join(sorted(deps[m])))
    for e in errors:
        print(e)
    print(f"modules={len({module_of(f) for f in all_files})} violations={len(errors)}", file=sys.stderr)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
