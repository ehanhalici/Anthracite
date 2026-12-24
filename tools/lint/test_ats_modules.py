#!/usr/bin/env python3
"""Rule tests for ats_modules.py on small fixture trees."""
import os
import subprocess
import sys
import tempfile

TOOL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ats_modules.py")


def run(tree):
    with tempfile.TemporaryDirectory() as root:
        for path, text in tree.items():
            full = os.path.join(root, path)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, "w") as f:
                f.write(text)
        out = subprocess.run([sys.executable, TOOL, "--root", root], capture_output=True, text=True)
        return out.returncode, out.stdout


CASES = [
    ("raw face outside ingress is closed", {
        "src/os/files.sats": "fun file_size(p: string): int\n",
        "src/data/d.dats": 'staload "os/files.sats"\n'}, 1, "M005"),
    ("raw face inside ingress is open", {
        "src/os/files.sats": "fun file_size(p: string): int\n",
        "src/ingress/i.dats": 'staload "os/files.sats"\n'}, 0, ""),
    ("raw face importer listed in ingress.toml is tolerated", {
        "src/os/files.sats": "fun file_size(p: string): int\n",
        "tools/lint/ingress.toml": '[raw_face_importers]\n"src/data/d.dats" = ["src/os/files.sats"]\n',
        "src/data/d.dats": 'staload "os/files.sats"\n'}, 0, ""),
    ("stale ingress.toml row must be lowered", {
        "src/os/files.sats": "fun file_size(p: string): int\n",
        "tools/lint/ingress.toml": '[raw_face_importers]\n"src/data/d.dats" = ["src/os/files.sats"]\n',
        "src/data/d.dats": "\n"}, 1, "M005"),
    ("raw event reads outside ingress are closed", {
        "src/win/win_events.sats": "fun plat_next(p: !Plat): RawEvent\n",
        "src/core_runtime/loop.dats": 'staload "win/win_events.sats"\n'}, 1, "M005"),
    ("raw event reads inside ingress are open", {
        "src/win/win_events.sats": "fun plat_next(p: !Plat): RawEvent\n",
        "src/ingress/ingress_event.dats": 'staload "win/win_events.sats"\n'}, 0, ""),
    ("the platform face without the raw event reads is open", {
        "src/win/win.sats": "fun plat_stop(p: !Plat): void\n",
        "src/core_runtime/loop.dats": 'staload "win/win.sats"\n'}, 0, ""),
    ("ingress capability outside the shell is closed", {
        "src/ingress/ingress.sats": "absview Ingress\n",
        "src/data/d.dats": 'staload "ingress/ingress.sats"\n'}, 1, "M006"),
    ("ingress capability in the shell is open", {
        "src/ingress/ingress.sats": "absview Ingress\n",
        "src/core_runtime/loop.dats": 'staload "ingress/ingress.sats"\n'}, 0, ""),
    ("public face is open", {
        "src/a/a.sats": "fun f(): int\n",
        "src/a/a.dats": 'staload "a/a.sats"\nimplement f() = 1\n',
        "src/b/b.dats": 'staload "a/a.sats"\n'}, 0, ""),
    ("sibling private is closed", {
        "src/a/private/x.sats": "fun g(): int\n",
        "src/b/b.dats": 'staload "a/private/x.sats"\n'}, 1, "M001"),
    ("package private is open to sub-modules", {
        "src/p/private/x.sats": "fun g(): int\n",
        "src/p/q/q.dats": 'staload "p/private/x.sats"\n'}, 0, ""),
    ("internal header is private", {
        "src/a/a_internal.hats": "\n",
        "src/b/b.dats": '#include "a/a_internal.hats"\n'}, 1, "M001"),
    ("including another module's dats is closed", {
        "src/a/a.dats": "\n",
        "src/b/b.dats": '#include "a/a.dats"\n'}, 1, "M001"),
    ("foundation headers are shared", {
        "src/foundation/u.hats": "\n",
        "src/b/b.dats": '#include "foundation/u.hats"\n'}, 0, ""),
    ("implementing a sibling's interface is closed", {
        "src/a/a.sats": "fun f(): int\n",
        "src/b/b.dats": "implement f() = 1\n"}, 1, "M002"),
    ("a sub-module may implement its package's interface", {
        "src/a/a.sats": "fun f(): int\n",
        "src/a/k/k.dats": "implement f() = 1\n"}, 0, ""),
    ("src root is not a package", {
        "src/m.sats": "fun f(): int\n",
        "src/os/o.dats": "implement f() = 1\n"}, 1, "M002"),
    ("extern of another module's function is closed", {
        "src/a/a.dats": "implement f() = 1\n",
        "src/b/b.dats": "extern fun f(): int\n"}, 1, "M003"),
    ("extern inside the implementing module is open", {
        "src/a/a.dats": "implement f() = 1\n",
        "src/a/private/x.hats": "extern fun f(): int\n"}, 0, ""),
    ("an area test may look inside its own module", {
        "src/data_font/private/x.sats": "\n",
        "tests/font/t.dats": 'staload "data_font/private/x.sats"\n'}, 0, ""),
    ("a test may not look inside another module", {
        "src/search/private/x.hats": "\n",
        "tests/workspace/t.dats": '#include "search/private/x.hats"\n'}, 1, "M004"),
    ("effect face in a pure module is closed", {
        "src/os/diag.sats": "fun log_warn(s: string): void\n",
        "src/data/d.dats": 'staload "os/diag.sats"\n'}, 1, "M007"),
    ("effect face in the shell and the owners is open", {
        "src/os/diag.sats": "fun log_warn(s: string): void\n",
        "src/gfx_gl/gl.sats": "fun glFlush(): void\n",
        "src/core_runtime/kernel/k.dats": 'staload "os/diag.sats"\n',
        "src/gfx_gl/r.dats": 'staload "gfx_gl/gl.sats"\n',
        "src/ingress/i.dats": 'staload "os/diag.sats"\n'}, 0, ""),
    ("a backend implements the face it answers", {
        "src/gfx/gfx.sats": 'fun rend_open(): int\n',
        "src/gfx_gpu/render.dats": "implement rend_open() = 1\n"}, 0, ""),
    ("a backend does not implement another module's face", {
        "src/data/d.sats": "fun f(): int\n",
        "src/gfx_gpu/render.dats": "implement f() = 1\n"}, 1, "M002"),
    ("a backend of the operating system has no ingress capability", {
        "src/ingress/ingress.sats": "absview Ingress\n",
        "src/os_linux/f.dats": 'staload "ingress/ingress.sats"\n'}, 1, "M006"),
    ("a backend's files are closed to the program", {
        "src/gfx_gpu/gfx_state.sats": "\n",
        "src/ui/u.dats": 'staload "gfx_gpu/gfx_state.sats"\n'}, 1, "M009"),
    ("a backend's files are closed to another backend", {
        "src/gfx_gl/gl.sats": "\n",
        "src/gfx_gpu/render.dats": 'staload "gfx_gl/gl.sats"\n'}, 1, "M009"),
    ("the shared face takes a backend's state through its door", {
        "src/gfx_gpu/gfx_state.sats": "\n",
        "src/gfx/gfx.sats": 'staload "gfx_gpu/gfx_state.sats"\n'}, 0, ""),
    ("frozen effect importers pass at the frozen count", {
        "src/os/diag.sats": "fun log_warn(s: string): void\n",
        "tools/lint/ingress.toml": '[effect_face_importers]\n"src/data" = 1\n'
                                   '[shell_face_importers]\n"src/data/d.dats" = ["src/os/diag.sats"]\n',
        "src/data/d.dats": 'staload "os/diag.sats"\n'}, 0, ""),
    ("a fallen effect count must lower the table", {
        "src/os/diag.sats": "fun log_warn(s: string): void\n",
        "tools/lint/ingress.toml": '[effect_face_importers]\n"src/data" = 2\n',
        "src/data/d.dats": 'staload "os/diag.sats"\n'}, 1, "lower"),
    ("an effect row that reached 0 is deleted (stop at 0)", {
        "src/os/diag.sats": "fun log_warn(s: string): void\n",
        "tools/lint/ingress.toml": '[effect_face_importers]\n"src/data" = 1\n"src/other" = 0\n',
        "src/data/d.dats": 'staload "os/diag.sats"\n'}, 1, "row holds 0"),
    ("shell face in an application file is closed", {
        "src/os/diag.sats": "fun log_warn(s: string): void\n",
        "src/ui_workspace/application/state.dats": 'staload "os/diag.sats"\n'}, 1, "M008"),
    ("self-test fixture in a pure module is closed", {
        "src/os/selftest_fixture.sats": "fun selftest_fixture_open(): bool\n",
        "src/data/d.dats": 'staload "os/selftest_fixture.sats"\n'}, 1, "M008"),
    ("shell faces in a worker module are closed", {
        "src/os/diag.sats": "fun log_warn(s: string): void\n",
        "src/ui_workspace/workers/w.dats": 'staload "os/diag.sats"\n'}, 1, "M008"),
    ("shell faces in the shell, the owners and the named effect files are open", {
        "src/os/diag.sats": "fun log_warn(s: string): void\n",
        "src/os/selftest_fixture.sats": "fun selftest_fixture_open(): bool\n",
        "src/main.dats": 'staload "os/diag.sats"\n',
        "src/core_runtime/selftest.dats": 'staload "os/diag.sats"\nstaload "os/selftest_fixture.sats"\n',
        "src/ingress/i.dats": 'staload "os/diag.sats"\n',
        "src/ui_workspace/application/render_effects.dats": 'staload "os/diag.sats"\n',
        "src/ui_workspace/application/tree_effects.dats": 'staload "os/diag.sats"\n'}, 0, ""),
    ("a listed shell face importer is tolerated", {
        "src/os/diag.sats": "fun log_warn(s: string): void\n",
        "tools/lint/ingress.toml": '[shell_face_importers]\n"src/ui_workspace/application/ui.dats" = '
                                   '["src/os/diag.sats"]\n',
        "src/ui_workspace/application/ui.dats": 'staload "os/diag.sats"\n'}, 0, ""),
    ("a listed file may not import a second shell face", {
        "src/os/diag.sats": "fun log_warn(s: string): void\n",
        "src/os/selftest_fixture.sats": "fun selftest_fixture_open(): bool\n",
        "tools/lint/ingress.toml": '[shell_face_importers]\n"src/ui_workspace/application/ui.dats" = '
                                   '["src/os/diag.sats"]\n',
        "src/ui_workspace/application/ui.dats": 'staload "os/diag.sats"\nstaload "os/selftest_fixture.sats"\n'},
     1, "selftest_fixture.sats: return data"),
    ("a shell face row no longer imported must be lowered", {
        "src/os/diag.sats": "fun log_warn(s: string): void\n",
        "tools/lint/ingress.toml": '[shell_face_importers]\n"src/ui_workspace/application/ui.dats" = '
                                   '["src/os/diag.sats"]\n',
        "src/ui_workspace/application/ui.dats": "\n"}, 1, "lower [shell_face_importers]"),
    ("an empty shell face row is deleted", {
        "tools/lint/ingress.toml": '[shell_face_importers]\n"src/data/d.dats" = []\n',
        "src/data/d.dats": "\n"}, 1, "lists no face"),
    ("a new src/os face must be classified", {
        "src/os/socket.sats": "fun sock_open(): int\n"}, 1, "unclassified"),
    ("the C string reads of src/os are open", {
        "src/os/cstr.sats": "fun cstr_byte(s: string): int\n",
        "src/data/d.dats": 'staload "os/cstr.sats"\n'}, 0, ""),
    ("comments are ignored", {
        "src/a/private/x.sats": "\n",
        "src/b/b.dats": '(* staload "a/private/x.sats" *)\n'}, 0, ""),
]


def run_staged(blobs):
    """ats_modules.py --staged on a throw-away copy of the real index with blobs staged."""
    root = os.path.abspath(os.path.join(os.path.dirname(TOOL), "..", ".."))
    with tempfile.TemporaryDirectory() as tmp:
        index = os.path.join(tmp, "index")
        real = subprocess.check_output(["git", "rev-parse", "--git-path", "index"], cwd=root, text=True).strip()
        with open(os.path.join(root, real), "rb") as f, open(index, "wb") as g:
            g.write(f.read())
        env = dict(os.environ, GIT_INDEX_FILE=index)
        # The gate tables of the work tree (this change may freeze new ones) ride along.
        with open(os.path.join(root, "tools/lint/ingress.toml")) as f:
            blobs = {"tools/lint/ingress.toml": f.read(), **blobs}
        for path, text in blobs.items():
            sha = subprocess.run(["git", "hash-object", "-w", "--stdin"], cwd=root, env=env, input=text,
                                 capture_output=True, text=True, check=True).stdout.strip()
            subprocess.run(["git", "update-index", "--add", "--cacheinfo", f"100644,{sha},{path}"],
                           cwd=root, env=env, check=True)
        out = subprocess.run([sys.executable, TOOL, "--staged"], cwd=root, env=env, capture_output=True, text=True)
        return out.returncode, out.stdout


# --staged reads the index, not the work tree: a violation that exists only in the index fails,
# and the same tree without it passes.
STAGED_CASES = [
    ("staged private import is closed", {
        "src/data_text/zz_staged_probe.dats": 'staload "data_font/private/zz_none.sats"\n',
        "src/data_font/private/zz_none.sats": "\n"}, 1, "M001"),
    ("staged shell face import is closed", {
        "src/data_text/zz_staged_probe.dats": 'staload "os/selftest_fixture.sats"\n'}, 1, "M008"),
    ("staged clean file passes", {
        "src/data_text/zz_staged_probe.dats": "\n"}, 0, ""),
]


def main():
    failed = 0
    for name, blobs, code, needle in STAGED_CASES:
        got, out = run_staged(blobs)
        if got != code or (needle and needle not in out):
            failed += 1
            print(f"FAIL {name}: exit {got}, output {out!r}")
    for name, tree, code, needle in CASES:
        got, out = run(tree)
        if got != code or (needle and needle not in out):
            failed += 1
            print(f"FAIL {name}: exit {got}, output {out!r}")
    print(f"ats_modules rule cases={len(CASES) + len(STAGED_CASES)} failed={failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
