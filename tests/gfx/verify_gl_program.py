"""What becomes of shaders the driver refuses: the log lines, byte for byte around the driver's own words,
one write each; the program that is not made, and the window that is not drawn in without all of them.
And the window that is not there without a context of OpenGL 3.3.

usage: verify_gl_program.py <gl_program_contracts>
"""
import os
import re
import socket
import subprocess
import sys
import tempfile
from pathlib import Path

VERTEX = "#version 330 core\nout vec4 v_col;\nvoid main() {\n  gl_Position = vec4(0.0);\n  v_col = vec4(1.0);\n}\n"
FRAGMENT = "#version 330 core\nin vec4 v_col;\nout vec4 frag;\nvoid main() { frag = v_col; }\n"
BAD_VERTEX = VERTEX.replace("vec4(0.0)", "lost_corner")
BAD_FRAGMENT = FRAGMENT.replace("= v_col", "= lost_colour")
OTHER_FRAGMENT = FRAGMENT.replace("in vec4 v_col", "in vec2 v_col").replace("= v_col", "= v_col.xyxy")
WORDY_FRAGMENT = FRAGMENT.replace("frag = v_col;", " ".join(f"frag = lost_colour_{i};" for i in range(200)))
LOG_BYTES = 1024        # INFO_LOG_BYTES of gfx_gl/gl_program.dats, the NUL included
COMPILE, LINK = b"shader_compile", b"program_link"


def run(exe, *texts, **environment):
    """The runner's lines on stdout, but for those of what a Wayland compositor does not offer, and what it writes to
    its error stream, write by write."""
    ours, theirs = socket.socketpair(socket.AF_UNIX, socket.SOCK_SEQPACKET)
    with ours, theirs:
        ours.settimeout(60)
        process = subprocess.Popen([exe, *texts], stderr=theirs, stdout=subprocess.PIPE,
                                   env={**os.environ, **environment})
        theirs.close()
        parts = []
        while part := ours.recv(1 << 20):
            parts.append(part)
        out, _ = process.communicate(timeout=60)
    assert process.returncode == 0, (process.returncode, out, parts)
    return [line for line in out.decode().splitlines() if " status=missing " not in line], parts


def said(part, event):
    """The driver's words in one log line of the event."""
    match = re.fullmatch(rb'event=%s status=failed log="(.*)"\n' % event, part, re.S)
    assert match, (event, part)
    return match.group(1)


def refused(exe, vertex, fragment, *events):
    lines, parts = run(exe, vertex, fragment)
    assert lines == ["window=open", "program=refused", "kept=0"], lines
    assert len(parts) == len(events), (events, parts)
    return [said(part, event) for part, event in zip(parts, events)]


def check_programs(exe):
    lines, parts = run(exe, VERTEX, FRAGMENT)
    assert (lines, parts) == (["window=open", "program=ready", "kept=0"], []), (lines, parts)
    assert b"lost_corner" in refused(exe, BAD_VERTEX, FRAGMENT, COMPILE, LINK)[0]
    assert b"lost_colour" in refused(exe, VERTEX, BAD_FRAGMENT, COMPILE, LINK)[0]
    vertex, fragment, _ = refused(exe, BAD_VERTEX, BAD_FRAGMENT, COMPILE, COMPILE, LINK)
    assert b"lost_corner" in vertex and b"lost_colour" in fragment, (vertex, fragment)
    # both shaders compile, and do not fit each other
    assert b"v_col" in refused(exe, VERTEX, OTHER_FRAGMENT, LINK)[0]
    # more words than fit are cut
    assert len(refused(exe, VERTEX, WORDY_FRAGMENT, COMPILE, LINK)[0]) == LOG_BYTES - 1


def check_window(exe):
    """One shader of the device's own is spoilt on its way to the compiler: each program made with it says
    so, and there is no renderer. Mesa alone writes out the shaders it is given and takes others for them."""
    with tempfile.TemporaryDirectory() as given, tempfile.TemporaryDirectory() as spoilt:
        assert run(exe, MESA_SHADER_DUMP_PATH=given)[0] == ["window=open"]
        shaders = sorted(Path(given).glob("*.glsl"))
        if not shaders:
            print("device=not_checked reason=driver_writes_no_shaders")
            return
        assert [shader.name[:2] for shader in shaders] == ["FS", "FS", "FS", "VS"], shaders
        for shader in shaders:
            other = Path(spoilt) / shader.name
            other.write_text(shader.read_text().replace("void main() {", "void main() { lost_word;"))
            lines, parts = run(exe, MESA_SHADER_READ_PATH=spoilt)
            assert lines == ["window=none"], lines
            events = [COMPILE, LINK] * (3 if shader.name.startswith("VS") else 1)
            assert len(parts) == len(events), (shader.name, parts)
            words = [said(part, event) for part, event in zip(parts, events)]
            assert all(b"lost_word" in word for word in words[::2]), words
            other.unlink()


def check_context(exe):
    """A server that makes no 3.3 core context: the refusal is told once, and there is no window. Mesa alone
    can be asked for an older OpenGL."""
    lines, _ = run(exe, MESA_GL_VERSION_OVERRIDE="2.1")
    if lines == ["window=open"]:
        print("context=not_checked reason=driver_keeps_its_version")
        return
    assert lines == ["event=platform_open status=rejected reason=gl_context_create_failed", "window=none"], lines


def main():
    exe = sys.argv[1]
    if run(exe)[0] != ["window=open"]:
        print("SKIP: no display to open a window on")
        return 77
    check_programs(exe)
    check_window(exe)
    check_context(exe)
    print("event=gl_program_contracts status=ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
