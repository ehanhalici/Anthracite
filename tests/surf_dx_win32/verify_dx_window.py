#!/usr/bin/env python3
"""The window of Windows drawn in by Direct3D 11 (src/gfx_dx, src/surf_dx_win32), looked at from outside as that of the
processor is (tests/win_win32/verify_w32_window.py): its frames pixel by pixel, sizes, an edge that is dragged, rest;
and what it leaves behind, frames that are not shown, and no device (dx_life_contracts.dats).

usage: verify_dx_window.py <w32_window_contracts> <dx_life_contracts> <wine>

77 when there is no display for tests, no Wine, or no xdotool. Without DXVK (ANTHRACITE_DXVK) Wine's Direct3D alone is held.
"""
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "win_win32"))
from verify_w32_window import Screen, Test  # noqa: E402
from dx_wine import DRIVERS, libraries, on_a_test_display, wine_with  # noqa: E402

FRAME_MS = 16               # frames nobody sees are this far apart
HANDLES_KEPT = 64           # places in the table of handles, four apart
KIB_KEPT = 24576            # Wine's Direct3D takes 10 to 15 MiB more once, in one round or another; the textures of a
                            # round alone are 32 MiB, and the buffers of its sizes many times that


def ran(wine, exe, how, log):
    done = subprocess.run([wine, exe, how], stdout=subprocess.PIPE, stderr=log, text=True, timeout=400)
    return done.returncode, done.stdout


def numbers(line):
    return {name: int(value) for name, value in re.findall(r"(\w+)=(-?\d+)", line)}


def life(wine, exe, log):
    """Two rounds of a thousand frames, two hundred sizes and five hundred textures. The objects of the device and the
    handles are as many all the time; the memory at the end of the second round is held against that at the end of the
    first, in which the drivers fill stores of their own."""
    code, told = ran(wine, exe, "life", log)
    print(told.rstrip())
    moments = [(m[1], numbers(m[0])) for m in re.finditer(r"when=(\w+) .*", told)]
    last = numbers(told.splitlines()[-1])
    assert code == 0 and last == {"left": 0, "live": 0}, f"what is left at the end: {code} {last}"
    assert [name for name, _ in moments] == ["before"] + 2 * ["frames", "sizes", "textures"], moments
    first = moments[0][1]
    for name, now in moments:
        assert now["references"] == first["references"] > 1, f"{name}: objects of the device: {now} after {first}"
        assert now["handle"] <= first["handle"] + HANDLES_KEPT, f"{name}: handles: {now} after {first}"
    one, two = moments[3][1], moments[6][1]
    assert two["kib"] <= one["kib"] + KIB_KEPT, f"memory after the second round: {two}, after the first: {one}"


def unseen(wine, exe, log):
    """Sixty frames that Present did not show: each waits a frame's time, and the log has one line for all of them. One
    whose device is gone is the last of that device: the window goes on with another, whose textures have new names."""
    wanted = {"occluded": [],
              "failed": ["event=dx_call status=failed call=Present reason=invalid_call answer=-2005270527"],
              "lost": ["event=dx_device status=lost reason=device_removed cause=none fallback=another_device",
                       "event=dx_device status=renewed"]}
    for how, lines in wanted.items():
        code, told = ran(wine, exe, how, log)
        said = [line for line in told.splitlines() if line.startswith("event=")]
        assert code == 0 and told.rstrip().endswith("live=0"), f"{how}: {code} {told}"
        assert said == lines, f"{how}: {said}"
        ms = numbers(re.search("frames=60 .*", told)[0])["ms"]
        if how == "lost":
            names = numbers(re.search("before=.*", told)[0])
            assert told.count("presented=anew") == 1 and names["after"] > names["before"] > 0, f"{how}: {told}"
        else:
            assert ms >= 60 * FRAME_MS * 0.9, f"{how}: 60 frames in {ms} ms"
        print(f"event=unseen how={how} status=ok ms={ms}")


def no_device(wine, exe, log):
    """Neither a graphics card nor the processor in its place, as Wine's own Direct3D says it when told to. (DXVK without
    a driver of Vulkan ends the program itself when it is asked for the processor.)"""
    subprocess.run([wine, "reg", "add", r"HKCU\Software\Wine\Direct3D", "/v", "renderer", "/t", "REG_SZ", "/d", "no3d", "/f"],
                   stdout=log, stderr=log, check=True, timeout=60)
    code, told = ran(wine, exe, "life", log)
    said = [re.sub(r" reason=(?!no_)\S+ answer=-\d+", "", line) for line in told.splitlines()]
    assert code == 3 and said == ["event=dx_device status=failed",
                                  "event=dx_device status=degraded reason=no_graphics_card fallback=warp",
                                  "event=dx_device status=failed", "window=none"], f"no device: {code} {told}"
    print("event=no_device status=ok")


def dragged_edge(test, driver):
    """DXVK shows a frame in a thread of its own, after Present has said that all is well; when the window of the X server
    gets its new size only then, the frame is lost, and nobody is told. Each such time is told here, and one of five has to
    show the frame up to the new edge. Wine's own Direct3D has one try."""
    for left in reversed(range(5 if driver == "dxvk" else 1)):
        try:
            return test.dragged_edge()
        except AssertionError as missed:
            if left == 0 or not str(missed).startswith("the last frame, stretched"):
                raise
            print(f"event=dragged_edge driver={driver} status=lost_by_driver tries_left={left}", flush=True)
            subprocess.run(["xdotool", "mouseup", "1"], check=True)
            test.runner.told()
            test.runner.events()


def held(driver, window, lives, wine, screen):
    with wine_with(driver, wine, window, lives) as ((window, lives), log):
        test = Test(window, wine, screen, log)
        for name, part in (("frames", test.frames), ("sizes", test.sizes),
                           ("dragged_edge", lambda: dragged_edge(test, driver)), ("rest", test.rest),
                           ("session", test.session)):
            part()
            print(f"event={name} driver={driver} status=ok", flush=True)
        life(wine, lives, log)
        unseen(wine, lives, log)
        if driver == "wined3d":
            no_device(wine, lives, log)
        return test.done


def main():
    window, lives, wine = sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else ""
    if not on_a_test_display() or not shutil.which(wine) or not shutil.which("xdotool"):
        print("event=dx_window status=skipped reason=no_test_display_or_wine_or_xdotool")
        return 77
    screen = Screen(shutil.which("xdotool"), os.environ["DISPLAY"])
    if not screen.dpy:
        print("event=dx_window status=skipped reason=no_display")
        return 77
    for driver in os.environ.get("ANTHRACITE_DX_DRIVERS", " ".join(DRIVERS)).split():
        if libraries(driver) is False:
            print(f"event=dx_window driver={driver} status=not_run reason=no_libraries")
            continue
        print(f"event=dx_window driver={driver} status=ok checks={held(driver, window, lives, wine, screen)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
