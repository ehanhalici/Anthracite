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
        "src/os/fs.sats": "fun fs_size(p: string): int\n",
        "src/data/d.dats": 'staload "os/fs.sats"\n'}, 1, "M005"),
    ("raw face inside ingress is open", {
        "src/os/fs.sats": "fun fs_size(p: string): int\n",
        "src/ingress/i.dats": 'staload "os/fs.sats"\n'}, 0, ""),
    ("raw face importer listed in ingress.toml is tolerated", {
        "src/os/fs.sats": "fun fs_size(p: string): int\n",
        "tools/lint/ingress.toml": '[raw_face_importers]\n"src/data/d.dats" = ["src/os/fs.sats"]\n',
        "src/data/d.dats": 'staload "os/fs.sats"\n'}, 0, ""),
    ("stale ingress.toml row must be lowered", {
        "src/os/fs.sats": "fun fs_size(p: string): int\n",
        "tools/lint/ingress.toml": '[raw_face_importers]\n"src/data/d.dats" = ["src/os/fs.sats"]\n',
        "src/data/d.dats": "\n"}, 1, "M005"),
    ("raw X11 event reads outside ingress are closed", {
        "src/core_platform/x11_events.sats": "fun plat_next(p: !Plat, ev: &event? >> event): void\n",
        "src/core_runtime/loop.dats": 'staload "core_platform/x11_events.sats"\n'}, 1, "M005"),
    ("raw X11 event reads inside ingress are open", {
        "src/core_platform/x11_events.sats": "fun plat_next(p: !Plat, ev: &event? >> event): void\n",
        "src/ingress/ingress_event.dats": 'staload "core_platform/x11_events.sats"\n'}, 0, ""),
    ("the platform face without the raw event reads is open", {
        "src/core_platform/platform.sats": "fun plat_swap(p: !Plat): void\n",
        "src/core_runtime/loop.dats": 'staload "core_platform/platform.sats"\n'}, 0, ""),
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
    ("comments are ignored", {
        "src/a/private/x.sats": "\n",
        "src/b/b.dats": '(* staload "a/private/x.sats" *)\n'}, 0, ""),
]


def main():
    failed = 0
    for name, tree, code, needle in CASES:
        got, out = run(tree)
        if got != code or (needle and needle not in out):
            failed += 1
            print(f"FAIL {name}: exit {got}, output {out!r}")
    print(f"ats_modules rule cases={len(CASES)} failed={failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
