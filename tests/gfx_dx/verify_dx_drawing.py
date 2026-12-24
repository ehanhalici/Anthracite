#!/usr/bin/env python3
"""Direct3D's drawing against the processor's: the same scenes (tests/gfx/draw_scenes.hats), pixel by pixel, by Wine's
Direct3D and by DXVK. The window of dx_scenes is read from the X server, the files of cpu_scenes from a directory.

usage: verify_dx_drawing.py <dx_scenes> <cpu_scenes> <generated tables> <source tables> <wine> [kept directory]

Each scene says how far a channel may be; a pixel farther than that is an error, a scene without a limit is only told.
With a kept directory that verify_cpu_drawing.py filled before, the pictures of OpenGL (<scene>.gl) are held too, and those
of Direct3D are left there (<scene>.<driver>). 77 when there is no display for tests, no Wine, or no xdotool.
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(HERE, "..", "gfx"), os.path.join(HERE, "..", "surf_dx_win32")]
from verify_cpu_drawing import TOLD, Screen, apart  # noqa: E402
from dx_wine import DRIVERS, libraries, on_a_test_display, wine_with  # noqa: E402


def read_file(path):
    with open(path, "rb") as file:
        return file.read()


def compare(driver, name, limit, theirs, ours, whose, w, h):
    """How many pixels of Direct3D's picture are farther than the scene allows from the other one."""
    counts, places = apart(theirs, ours, w, h)
    allowed = 255 if limit == "none" else int(limit)
    beyond = sum(n for far, n in counts.items() if far > allowed)
    spread = "".join(f" by_{far}={counts[far]}" for far in sorted(counts)[:4]) + f" farthest={max(counts, default=0)}"
    print(f"event=scene_compared driver={driver} with={whose} scene={name} limit={limit} beyond={beyond}{spread}")
    for far, x, y, p, q in places[:TOLD]:
        if far > allowed:
            print(f"  x={x} y={y} direct3d={p} {whose}={q}")
    return beyond


def window_found():
    for _ in range(100):
        found = subprocess.run(["xdotool", "search", "--name", "^Anthracite$"], capture_output=True, text=True).stdout.split()
        if found:
            return int(found[-1])
        time.sleep(0.1)
    raise AssertionError("the window is not on the display")


def next_picture(screen, window, w, h, last):
    """The window once it shows another picture than the last one, and that to its end: the first frame of a program of the
    card may take a while. No two scenes that follow each other look alike."""
    for _ in range(200):
        if screen.read(window, w, h) != last:
            break
        time.sleep(0.05)
    return screen.settled(window, w, h)


def scenes_of(driver, screen, exe, cpu_scenes, tables, wine, log, directory):
    """The scenes of one driver: how many there were, and how many pixels were too far."""
    shown = subprocess.Popen([wine, exe, *tables], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=log, text=True)
    beyond, scenes, theirs = 0, 0, None
    try:
        size = None
        while size is None:
            line = shown.stdout.readline()
            assert line and not line.startswith("window=none"), "no window"
            size = re.match(r"window=open w=(\d+) h=(\d+)", line)
        w, h = map(int, size.groups())
        window = window_found()
        drawn = subprocess.run([wine, cpu_scenes, str(w), str(h), directory, *tables], stdout=subprocess.PIPE, stderr=log,
                               text=True, check=True).stdout
        assert "engine=true" in drawn and "failed" not in drawn and drawn.rstrip().endswith("kept=0"), drawn
        for line in shown.stdout:
            scene = re.match(r"scene=(\w+) limit=(\d|none)", line)
            if not scene:
                assert "engine=false" not in line and "status=failed" not in line, line
                continue
            name, limit = scene[1], scene[2]
            theirs = next_picture(screen, window, w, h, theirs)
            with open(os.path.join(directory, f"{name}.{driver}"), "wb") as file:
                file.write(theirs)
            for whose, path in (("processor", name), ("opengl", name + ".gl")):
                if os.path.exists(os.path.join(directory, path)):
                    ours = read_file(os.path.join(directory, path))
                    assert len(ours) == 4 * w * h, f"{path}: {len(ours)} bytes"
                    beyond += compare(driver, name, limit, theirs, ours, whose, w, h)
            scenes += 1
            shown.stdin.write("1\n")
            shown.stdin.flush()
        assert shown.wait(timeout=60) == 0, "the program with the window failed"
    finally:
        if shown.poll() is None:
            shown.kill()
            shown.wait()
    return scenes, beyond


def main():
    dx_scenes, cpu_scenes, *tables, wine = sys.argv[1:6]
    if not on_a_test_display() or not shutil.which(wine) or not shutil.which("xdotool"):
        print("event=dx_drawing status=skipped reason=no_test_display_or_wine_or_xdotool")
        return 77
    screen = Screen(shutil.which("xdotool"))
    if not screen.dpy:
        print("event=dx_drawing status=skipped reason=no_display")
        return 77
    wrong = False
    for driver in os.environ.get("ANTHRACITE_DX_DRIVERS", " ".join(DRIVERS)).split():
        if libraries(driver) is False:
            print(f"event=dx_drawing driver={driver} status=not_run reason=no_libraries")
            continue
        with tempfile.TemporaryDirectory() as own, wine_with(driver, wine, dx_scenes, cpu_scenes) as (programs, log):
            directory = sys.argv[6] if len(sys.argv) > 6 else own
            scenes, beyond = scenes_of(driver, screen, *programs, tables, wine, log, directory)
        print(f"event=dx_drawing driver={driver} scenes={scenes} beyond={beyond}", flush=True)
        wrong = wrong or beyond > 0 or scenes == 0
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
