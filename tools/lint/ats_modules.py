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
        an outside module's interface). A backend directory also implements the
        faces it answers (BACKENDS).
  M003  a file may not `extern fun` a function implemented by a module that
        does not contain it (that bypasses the public face). Exempt: a template
        hook (`name$hook`) declared in src/foundation/, which every user implements
        locally for its own instance (e.g. bsearch_rows$order); that is how a
        closure-free shared template takes its parameter, not a bypassed face.
  M004  a test under tests/<area>/ may import private files only of the module
        that area tests (TEST_OWNERS); other test areas see public faces only.
  M005  raw outside-world faces (RAW_FACES: file system, window events, environment,
        arguments, clock, working directory, instance lock, fontconfig) are imported
        only by src/ingress/ and by their owners (RAW_FACE_OWNERS: src/os/, src/win/ and
        the backends of both). Every other importer must be listed, with the faces
        it imports, in tools/lint/ingress.toml [raw_face_importers]; the table
        only shrinks (`--freeze-ingress` prints the current one).
  M006  the ingress face (src/ingress/*.sats, the Ingress capability) is imported
        only by the shell (SHELL_MODULES); tests are harnesses and exempt. The proven core
        never holds the capability, so it cannot reach outside input itself.
  M007  effect faces (EFFECT_FACES: diagnostics log, performance counters, GL) imported
        outside the effect region (the shell and the capability owners, see
        in_effect_region). Counted per module and frozen in tools/lint/ingress.toml
        [effect_face_importers]: a count above the table fails, a count below it fails
        too until the table is lowered (`--freeze-effects` prints the current one).
  M008  shell faces (SHELL_FACES: the diagnostics log, the self-test fixture) imported outside
        their owners, the process shell (SHELL_FACE_MODULES) and the named effect files
        (EFFECT_FILES). Unlike M007 it also looks inside src/ui_workspace/application, whose
        files are mostly event and state logic. Every other importer is listed by file, with
        its faces, in tools/lint/ingress.toml [shell_face_importers]; the table only shrinks
        (`--freeze-shell-faces` prints the current one). Every .sats of src/os must also be
        classified (RAW_FACES, SHELL_FACES or PLAIN_OS_FACES), so a new one cannot stay unseen.
  M009  a file of a backend directory (BACKENDS: one of several implementations of the same
        face, chosen when the program is built) is imported only inside that directory and
        through its named doors (BACKEND_DOORS). The rest of the program therefore compiles
        against the shared face alone and cannot come to depend on one backend.

Shared headers are open to everyone: every file under src/foundation/ and the
.hats files directly in src/ (common.hats).

  ats_modules.py              check the working tree
  ats_modules.py --staged     check the index snapshot (pre-commit hook)
  ats_modules.py --root DIR   check the tree under DIR (rule tests)
  --graph / --freeze-ingress / --freeze-effects / --freeze-shell-faces

Exit status 1 when a violation is found.
"""
import os
import posixpath
import re
import subprocess
import sys
from collections import defaultdict

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

IMPORT_RE = re.compile(r'(#[ \t]*include|staload)[^\n"]*"([^"]+\.(?:sats|hats|dats|cats))"')
COMMENT_RE = re.compile(r'\(\*.*?\*\)|//[^\n]*', re.S)
EXTERN_RE = re.compile(r'^[ \t]*extern[ \t]+(?:fun|fn)[ \t]*(?:\{[^}]*\}[ \t]*)*([A-Za-z_][A-Za-z0-9_$]*)', re.M)
# White-box tests: tests/<area> may look inside exactly this module (and its sub-modules).
TEST_OWNERS = {
    "folds": "src/data_ast/folding",
    "font": "src/data_font",
    "text": "src/data_text",
}
# Faces through which data from outside the process enters (or leaves) the program.
# win/win_events.sats holds
# the raw event reads of a Plat (plat_next, plat_reply, plat_read) and the wait for its events
# (plat_wait, plat_pending): the shell waits through ingress_wait / ingress_pending.
RAW_FACES = (
    "src/os/files.sats",
    "src/os/tree_removal.sats",
    "src/os/process.sats",
    "src/os/desktop.sats",
    "src/os/instance_lock.sats",
    "src/os/change_watch.sats",
    "src/os/file_stamp.sats",
    "src/os/vault_path.sats",
    "src/os/stop_signal.sats",
    "src/win/win_events.sats",
)
# Backend directories and the modules whose faces each one implements. Only the chosen ones are
# compiled (cmake/Backend.cmake).
BACKENDS = {
    "src/os_posix": ("src/os",),
    "src/os_linux": ("src/os",),
    "src/os_desktop": ("src/os", "src/os_linux"),
    "src/os_android": ("src/os", "src/os_linux"),
    "src/win_x11": ("src/win",),
    "src/win_wl": ("src/win",),
    "src/gfx_gpu": ("src/gfx",),
    "src/gfx_gl": ("src/gfx_gpu",),
    "src/gfx_cpu": ("src/gfx",),
    "src/surf_gl_x11": ("src/gfx", "src/win_x11"),
    "src/surf_cpu_x11": ("src/gfx", "src/win_x11"),
    "src/surf_gl_wl": ("src/gfx", "src/win_wl"),
    "src/surf_cpu_wl": ("src/gfx", "src/win_wl"),
    "src/win_android": ("src/win",),
    "src/surf_gl_android": ("src/gfx", "src/win_android"),
    "src/os_win": ("src/os",),
    "src/win_win32": ("src/win",),
    "src/gfx_dx": ("src/gfx_gpu",),
    "src/surf_dx_win32": ("src/gfx", "src/win_win32"),
    "src/surf_cpu_win32": ("src/gfx", "src/win_win32"),
}
# Those that speak to Windows: their headers are there in its build alone, and those of the others are not.
WINDOWS_BACKENDS = ("src/os_win", "src/win_win32", "src/gfx_dx", "src/surf_dx_win32", "src/surf_cpu_win32")
# Those that speak to Android: likewise.
ANDROID_BACKENDS = ("src/os_android", "src/win_android", "src/surf_gl_android")
# Files of a backend directory that others may import, and which files or modules may: the state
# type a shared face is made of, and what two layers of one backend tell each other.
BACKEND_DOORS = {
    "src/os_posix/wake_state.sats": ("src/os/wake.sats",),
    "src/os_posix/lock_state.sats": ("src/os/instance_lock.sats",),
    "src/os_posix/descriptor.sats": ("src/os_linux", "src/win_x11", "src/win_wl", "src/surf_gl_wl", "src/surf_cpu_wl",
                                      "src/win_android", "src/os_android"),
    "src/os_posix/wait.sats": ("src/win_x11", "src/win_wl", "src/win_android"),
    "src/os_linux/watch_state.sats": ("src/os/change_watch.sats",),
    "src/os_linux/files_place.sats": ("src/os_desktop", "src/os_android"),
    "src/os_android/java_side.sats": ("src/win_android",),
    "src/win_x11/win_state.sats": ("src/win/win.sats", "src/win/win_events.sats"),
    "src/win_x11/x11_surface.sats": ("src/surf_gl_x11", "src/surf_cpu_x11"),
    "src/win_x11/x11_picture.sats": ("src/surf_cpu_x11",),
    "src/win_wl/win_state.sats": ("src/win/win.sats", "src/win/win_events.sats", "src/surf_gl_wl", "src/surf_cpu_wl"),
    "src/win_wl/wl_surface.sats": ("src/surf_gl_wl", "src/surf_cpu_wl"),
    "src/win_android/win_state.sats": ("src/win/win.sats", "src/win/win_events.sats", "src/surf_gl_android"),
    "src/win_android/native_window.sats": ("src/surf_gl_android",),
    "src/win_android/android_link.sats": ("src/surf_gl_android",),
    "src/win_android/android_surface.sats": ("src/surf_gl_android",),
    "src/surf_gl_android/surf_state.sats": ("src/win_android",),
    "src/surf_gl_x11/surf_state.sats": ("src/win_x11",),
    "src/surf_cpu_x11/surf_state.sats": ("src/win_x11",),
    "src/surf_gl_wl/surf_state.sats": ("src/win_wl",),
    "src/surf_cpu_wl/surf_state.sats": ("src/win_wl",),
    "src/gfx_gpu/gfx_state.sats": ("src/gfx/gfx.sats",),
    "src/gfx_gpu/gpu_dev.sats": ("src/gfx_gl", "src/gfx_dx"),
    "src/gfx_gpu/vertex_layout.hats": ("src/gfx_gl", "src/gfx_dx"),
    "src/gfx_gpu/render_open.sats": ("src/surf_gl_x11", "src/surf_gl_wl", "src/surf_dx_win32", "src/surf_gl_android"),
    "src/gfx_gl/gpu_state.sats": ("src/gfx_gpu/gpu_dev.sats",),
    "src/gfx_gl/gl_device.sats": ("src/surf_gl_x11", "src/surf_gl_wl", "src/surf_gl_android"),
    "src/gfx_cpu/gfx_state.sats": ("src/gfx/gfx.sats",),
    "src/gfx_cpu/frame_out.sats": ("src/surf_cpu_x11", "src/surf_cpu_wl", "src/surf_cpu_win32"),
    "src/os_win/wake_state.sats": ("src/os/wake.sats",),
    "src/os_win/lock_state.sats": ("src/os/instance_lock.sats",),
    "src/os_win/watch_state.sats": ("src/os/change_watch.sats",),
    "src/os_win/handle.sats": ("src/win_win32",),
    "src/os_win/wait.sats": ("src/win_win32",),
    "src/os_win/wide.sats": ("src/win_win32",),
    "src/win_win32/win_state.sats": ("src/win/win.sats", "src/win/win_events.sats"),
    "src/win_win32/w32_surface.sats": ("src/surf_dx_win32", "src/surf_cpu_win32"),
    "src/surf_dx_win32/surf_state.sats": ("src/win_win32",),
    "src/surf_cpu_win32/surf_state.sats": ("src/win_win32",),
    "src/gfx_dx/gpu_state.sats": ("src/gfx_gpu/gpu_dev.sats",),
    "src/gfx_dx/dx_device.sats": ("src/surf_dx_win32",),
}
# Owners of the raw faces: the operating system, the window, their backends, and the ingress
# layer itself.
RAW_FACE_OWNERS = ("src/os", "src/os_posix", "src/os_linux", "src/os_desktop", "src/os_android", "src/win", "src/win_x11", "src/win_wl", "src/surf_gl_x11",
                   "src/surf_cpu_x11", "src/surf_gl_wl", "src/surf_cpu_wl", "src/os_win", "src/win_win32",
                   "src/surf_dx_win32", "src/surf_cpu_win32", "src/win_android", "src/surf_gl_android", "src/ingress")
# The imperative shell: the only modules that hold the Ingress capability.
SHELL_MODULES = ("src", "src/core_runtime", "src/ui_workspace/application", "src/ui_workspace/workers")
# Faces whose calls are effects (a log line, a counter, a GL call): M007 / ATS024.
EFFECT_FACES = (
    "src/os/diag.sats",
    "src/core_runtime/performance.sats",
    "src/gfx_gl/gl.sats",
)
# A drawing backend owns its graphics context, so it belongs to the effect region with the raw owners.
EFFECT_OWNERS = RAW_FACE_OWNERS + ("src/gfx_gpu", "src/gfx_gl", "src/gfx_dx", "src/gfx_cpu")
# Faces of the shell alone (M008): what they do shows outside the program (a log line on stderr,
# a directory made for a self-test), or they are the runtime kernel's own: the machine's processors
# and counters, memory straight from the system, threads.
SHELL_FACES = (
    "src/os/diag.sats",
    "src/os/log_out.sats",
    "src/os/machine.sats",
    "src/os/counters.sats",
    "src/os/memory.sats",
    "src/os/threads.sats",
    "src/os/selftest_fixture.sats",
)
# src/os/cstr.sats reads C strings already in memory, src/os/wake.sats and src/os/changes.sats are types,
# src/os/answers.sats tests numbers, src/os/path_words.sats has the words a system calls its folders by,
# src/os/beside_names.sats the names of the files a save makes: no input,
# no output.
PLAIN_OS_FACES = ("src/os/cstr.sats", "src/os/wake.sats", "src/os/changes.sats", "src/os/answers.sats",
                  "src/os/path_words.sats", "src/os/beside_names.sats")
SHELL_FACE_MODULES = ("src", "src/core_runtime", "src/os", "src/os_posix", "src/os_linux", "src/os_desktop", "src/os_android", "src/os_win", "src/ingress")
# The files of src/ui_workspace/application that carry out the effects the pure modules ask for.
EFFECT_FILES = (
    "src/ui_workspace/application/render_effects.dats",
    "src/ui_workspace/application/tree_effects.dats",
)
IMPL_RE = re.compile(r'^[ \t]*implement[ \t]*(?:\{[^}]*\}[ \t]*)*([A-Za-z_][A-Za-z0-9_$]*)', re.M)
DECL_RE = re.compile(r'^[ \t]*(?:fun|fn|prfun|castfn)[ \t]*(?:\{[^}]*\}[ \t]*)*([A-Za-z_][A-Za-z0-9_$]*)', re.M)
ATS_SRC = (".sats", ".dats", ".hats", ".dats.in")
ATS_TEST = (".sats", ".dats", ".hats")
KNOWN = (".sats", ".hats", ".dats", ".cats", ".dats.in")
INGRESS_TOML = "tools/lint/ingress.toml"



def template_hook(path: str, name: str) -> bool:
    """A `$` hook of a shared template declared in foundation (see M003)."""
    return "$" in name and path.startswith("src/foundation/")

def module_of(rel):
    """The module directory of a repository-relative path, cut at a private/ segment."""
    parts = rel.split("/")[:-1]
    if "private" in parts:
        parts = parts[:parts.index("private")]
    return "/".join(parts)


def within(mod, owner):
    """mod is owner or nested under it (src itself encloses nothing)."""
    if owner == "src":
        return mod == owner
    return mod == owner or mod.startswith(owner + "/")


def backend_of(rel):
    """The backend directory a file lies in, or None."""
    return next((b for b in BACKENDS if rel.startswith(b + "/")), None)


# Written by cmake/Backend.cmake: the backend directories a build directory compiles, one a line.
BUILT_LIST = "backend_dirs.txt"


def built_backends(build):
    """The backend directories (src/...) of a build, or None where a build does not say: then all count."""
    listed = os.path.join(str(build), BUILT_LIST)
    if not os.path.isfile(listed):
        return None
    with open(listed, encoding="utf-8") as f:
        return {"src/" + line.strip() for line in f if line.strip()}


def has_headers(rel, built, other_target=False):
    """Whether the C headers a file asks for are there in a build of these backends: a file outside the backends, and
    one of a backend that calls no library, needs none of one system. The tests of a backend lie in tests/ under its
    name. other_target: the build is not for this machine, whose libraries it cannot count on."""
    backend = backend_of(re.sub(r"^tests/", "src/", rel))
    if backend is None or backend in ("src/gfx_cpu", "src/gfx_gpu"):
        return True
    if other_target and "src/os_win" not in (built or ()):
        return backend in (built or ())
    if backend in ANDROID_BACKENDS:
        return backend in (built or ())
    return (backend in WINDOWS_BACKENDS) == ("src/os_win" in (built or ()))


def is_built(rel, built):
    """A build with these backend directories compiles the file or directory."""
    home = backend_of(rel.rstrip("/") + "/")
    return built is None or home is None or home in built


def door_open(importer, target):
    """importer may import target, a file of another directory's backend (BACKEND_DOORS)."""
    return any(importer == d or within(module_of(importer), d) for d in BACKEND_DOORS.get(target, ()))


def in_effect_region(mod):
    """The shell (and its sub-modules) and the capability owners. Everything else is the
    pure core: it returns data and never logs, counts or draws itself."""
    return any(within(mod, m) for m in SHELL_MODULES + EFFECT_OWNERS)


def is_private(rel):
    if rel.startswith("src/foundation/") or (rel.count("/") == 1 and rel.endswith(".hats")):
        return False
    name = posixpath.basename(rel)
    if "/private/" in "/" + rel:
        return True
    if re.search(r'_internal\.(sats|hats)$', name):
        return True
    return name.endswith(".dats") or name.endswith(".hats")


def strip_comments(text):
    return COMMENT_RE.sub(" ", text)


# --------------------------------------------------------------------------
# Trees: the working tree (or a fixture root) and the index snapshot
# --------------------------------------------------------------------------

class Tree:
    """Repository-relative files of src/ and tests/ plus tools/lint/ingress.toml."""

    def __init__(self, texts, toml):
        self.texts = texts          # rel -> text (every KNOWN file under src/ and tests/)
        self.toml = toml            # ingress.toml text or None

    def exists(self, rel):
        return rel in self.texts

    def src_files(self):
        return sorted(r for r in self.texts if r.startswith("src/") and r.endswith(ATS_SRC))

    def test_files(self):
        return sorted(r for r in self.texts if r.startswith("tests/") and r.endswith(ATS_TEST))


def disk_tree(root):
    texts = {}
    for top in ("src", "tests"):
        base = os.path.join(root, top)
        for d, _, fs in os.walk(base):
            rd = os.path.relpath(d, root).replace(os.sep, "/")
            if "/.claude" in "/" + rd:
                continue
            for f in fs:
                if f.endswith(KNOWN):
                    with open(os.path.join(d, f), encoding="utf-8", errors="replace") as h:
                        texts[f"{rd}/{f}"] = h.read()
    toml_path = os.path.join(root, INGRESS_TOML)
    toml = open(toml_path, encoding="utf-8").read() if os.path.exists(toml_path) else None
    return Tree(texts, toml)


def index_tree(root):
    """The index snapshot (what the commit will contain), read in one cat-file batch."""
    listing = subprocess.check_output(["git", "ls-files", "-s", "-z"], cwd=root).decode()
    blobs = {}
    for e in listing.split("\0"):
        if not e:
            continue
        meta, path = e.split("\t", 1)
        if (path.startswith(("src/", "tests/")) and path.endswith(KNOWN)) or path == INGRESS_TOML:
            blobs[path] = meta.split()[1]
    proc = subprocess.run(["git", "cat-file", "--batch"], cwd=root, check=True, capture_output=True,
                          input="".join(f"{sha}\n" for sha in blobs.values()).encode())
    data, pos, texts = proc.stdout, 0, {}
    for path in blobs:
        nl = data.index(b"\n", pos)
        size = int(data[pos:nl].split()[2])
        texts[path] = data[nl + 1:nl + 1 + size].decode(errors="replace")
        pos = nl + 1 + size + 1
    toml = texts.pop(INGRESS_TOML, None)
    return Tree(texts, toml)


def resolve(tree, importer, target):
    for base in (posixpath.dirname(importer), "src"):
        p = posixpath.normpath(posixpath.join(base, target))
        if tree.exists(p):
            return p
    return None


def load_tables(tree):
    if tree.toml is None:
        return {}
    import tomllib
    return tomllib.loads(tree.toml)


# --------------------------------------------------------------------------
# Rules
# --------------------------------------------------------------------------

def ingress_rules(tree, texts, errors, notes):
    """M005 / M006 over src/; returns {file: [raw faces]} for --freeze-ingress."""
    table = load_tables(tree).get("raw_face_importers", {})
    current = {}
    # Tests are harnesses (they set up their own world), so only src/ is held to the wall.
    for r in tree.src_files():
        mod = module_of(r)
        faces = set()
        for _, target in IMPORT_RE.findall(texts[r]):
            t = resolve(tree, r, target)
            if t is None:
                continue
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


def effect_face_counts(tree, texts=None):
    """M007: per pure module, how many imports of an effect face it holds."""
    counts = defaultdict(int)
    for r in tree.src_files():
        mod = module_of(r)
        if in_effect_region(mod):
            continue
        text = texts[r] if texts is not None else strip_comments(tree.texts[r])
        for _, target in IMPORT_RE.findall(text):
            if resolve(tree, r, target) in EFFECT_FACES:
                counts[mod] += 1
    return dict(counts)


def effect_rules(tree, texts, errors):
    table = load_tables(tree).get("effect_face_importers", {})
    current = effect_face_counts(tree, texts)
    for mod in sorted(set(current) | set(table)):
        n, frozen = current.get(mod, 0), table.get(mod, 0)
        if n > frozen:
            errors.append(f"{mod}: M007 {n} imports of an effect face ({', '.join(EFFECT_FACES)}) "
                          f"> frozen {frozen}: the pure core returns data, the shell logs/counts/draws")
        elif n < frozen:
            errors.append(f"{mod}: M007 {n} imports of an effect face < frozen {frozen}: "
                          f"{'delete the row' if n == 0 else 'lower'} [effect_face_importers] in tools/lint/ingress.toml")
        elif mod in table and frozen == 0:
            # Stop at 0: a module that reached 0 leaves the table (and ATS035 keeps it out).
            errors.append(f"{mod}: M007 [effect_face_importers] row holds 0: delete it from tools/lint/ingress.toml")
    return current


def shell_face_importers(tree, texts=None):
    """M008: {file: [shell faces]} of the importers outside the owners, the shell and EFFECT_FILES."""
    current = {}
    for r in tree.src_files():
        mod = module_of(r)
        if r in EFFECT_FILES or any(within(mod, m) for m in SHELL_FACE_MODULES):
            continue
        text = texts[r] if texts is not None else strip_comments(tree.texts[r])
        faces = {resolve(tree, r, target) for _, target in IMPORT_RE.findall(text)} & set(SHELL_FACES)
        if faces:
            current[r] = sorted(faces)
    return current


def shell_face_rules(tree, texts, errors):
    table = load_tables(tree).get("shell_face_importers", {})
    current = shell_face_importers(tree, texts)
    for r in sorted(set(current) | set(table)):
        faces, listed = set(current.get(r, [])), set(table.get(r, []))
        for t in sorted(faces - listed):
            errors.append(f"{r}: M008 imports shell face {t}: return data and let the shell or a named "
                          f"effect file ({', '.join(EFFECT_FILES)}) log it")
        if listed - faces or (r in table and not listed):
            errors.append(f"{r}: M008 table lists {', '.join(sorted(listed - faces)) or 'no face'}, not imported: "
                          f"lower [shell_face_importers] in tools/lint/ingress.toml")
    for r in tree.src_files():
        if r.startswith("src/os/") and r.endswith(".sats") and r not in RAW_FACES + SHELL_FACES + PLAIN_OS_FACES:
            errors.append(f"{r}: M008 unclassified src/os face: add it to RAW_FACES, SHELL_FACES or "
                          f"PLAIN_OS_FACES in tools/lint/ats_modules.py")
    return current


def check(tree, graph=False):
    errors = []
    deps = defaultdict(set)
    decls = defaultdict(set)          # function name -> modules declaring it in a .sats
    impls = []                        # (file, name)
    src = tree.src_files()
    texts = {r: strip_comments(tree.texts[r]) for r in src}
    for r in src:
        text = texts[r]
        mod = module_of(r)
        for _, target in IMPORT_RE.findall(text):
            p = resolve(tree, r, target)
            if p is None or not p.startswith("src/"):
                continue
            tmod = module_of(p)
            if tmod != mod:
                deps[mod].add(tmod)
            back = backend_of(p)
            if back is not None and backend_of(r) != back:
                if door_open(r, p):
                    continue
                errors.append(f"{r}: M009 imports {p} of the backend {back}: use the shared face of "
                              f"{', '.join(BACKENDS[back])}")
            if is_private(p) and not within(mod, tmod):
                errors.append(f"{r}: M001 imports private {p} of module {tmod}")
        if r.endswith(".sats"):
            for name in DECL_RE.findall(text):
                decls[name].add(mod)
        for name in IMPL_RE.findall(text):
            impls.append((r, name))
    externs = [(r, name) for r in src for name in EXTERN_RE.findall(texts[r])]
    implemented = defaultdict(set)
    for r, name in impls:
        implemented[name].add(module_of(r))
    for r, name in externs:
        owners = implemented.get(name)
        mod = module_of(r)
        if template_hook(r, name):
            continue
        if owners and not any(within(mod, o) for o in owners):
            errors.append(f"{r}: M003 extern {name} implemented by {', '.join(sorted(owners))}")
    for r in tree.test_files():
        area = r.split("/")[1] if r.count("/") >= 2 else "."
        owner = TEST_OWNERS.get(area)
        for _, target in IMPORT_RE.findall(strip_comments(tree.texts[r])):
            p = resolve(tree, r, target)
            if p is None or not p.startswith("src/") or p.endswith(".dats") or not is_private(p):
                continue
            if owner is None or not within(module_of(p), owner):
                errors.append(f"{r}: M004 test imports private {p} of module {module_of(p)}")
    for r, name in impls:
        owners = decls.get(name)
        mod = module_of(r)
        if owners and not any(within(mod, o) or o in BACKENDS.get(backend_of(r), ()) for o in owners):
            errors.append(f"{r}: M002 implements {name} declared by {', '.join(sorted(owners))}")
    notes = []
    current = ingress_rules(tree, texts, errors, notes)
    effects = effect_rules(tree, texts, errors)
    shell_faces = shell_face_rules(tree, texts, errors)
    errors.extend(notes)
    return errors, deps, current, effects, shell_faces


def main(argv):
    root = ROOT
    if "--root" in argv:
        root = os.path.abspath(argv[argv.index("--root") + 1])
    tree = index_tree(root) if "--staged" in argv else disk_tree(root)
    errors, deps, current, effects, shell_faces = check(tree)
    if "--freeze-ingress" in argv:
        print("[raw_face_importers]")
        for r, faces in sorted(current.items()):
            print(f'"{r}" = [' + ", ".join(f'"{x}"' for x in faces) + "]")
        return 0
    if "--freeze-effects" in argv:
        print("[effect_face_importers]")
        for mod, n in sorted(effects.items()):
            print(f'"{mod}" = {n}')
        return 0
    if "--freeze-shell-faces" in argv:
        print("[shell_face_importers]")
        for r, faces in sorted(shell_faces.items()):
            print(f'"{r}" = [' + ", ".join(f'"{x}"' for x in faces) + "]")
        return 0
    if "--graph" in argv:
        for m in sorted(deps):
            print(m, "->", " ".join(sorted(deps[m])))
    for e in errors:
        print(e)
    modules = {module_of(r) for r in tree.src_files()}
    print(f"modules={len(modules)} violations={len(errors)}", file=sys.stderr)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
