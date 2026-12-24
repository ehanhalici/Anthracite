"""Wine with the one or the other Direct3D 11 for the programs of the tests: its own (wined3d, over OpenGL), and DXVK (over
Vulkan), whose libraries lie beside the program. Each has a prefix of its own, which goes with it."""
import contextlib
import os
import pathlib
import shutil
import subprocess
import tempfile

DRIVERS = ("wined3d", "dxvk")
NO_RANDR = ("reg", "add", r"HKCU\Software\Wine\X11 Driver", "/v", "UseXRandR", "/t", "REG_SZ", "/d", "N", "/f")


def on_a_test_display():
    """The desktop (:0) is somebody's: the tests type and point there."""
    return os.environ.get("DISPLAY", "").split(".")[0] not in ("", ":0")


def libraries(driver):
    """Where the libraries of the driver lie, or none when Wine brings them; False when the driver is not here."""
    if driver == "wined3d":
        return None
    place = os.environ.get("ANTHRACITE_DXVK", "")
    return pathlib.Path(place) if place and (pathlib.Path(place) / "d3d11.dll").exists() else False


@contextlib.contextmanager
def wine_with(driver, wine, *programs):
    """The programs, copied to where they find the driver, and the file their log goes to."""
    server = pathlib.Path(shutil.which(wine)).with_name("wineserver")
    before = dict(os.environ)
    with tempfile.TemporaryDirectory(prefix="anthracite-dx-") as work:
        place = pathlib.Path(work)
        # a program that breaks ends at once: the debugger would keep its output open
        overrides = "winedbg.exe=d;mscoree,mshtml=;winemenubuilder.exe=d"
        if (found := libraries(driver)) is not None:
            overrides += ";d3d11,dxgi=n"
            for name in ("d3d11.dll", "dxgi.dll"):
                shutil.copy(found / name, place / name)
        os.environ.update(WINEPREFIX=work + "/prefix", HOME=work, WINEDLLOVERRIDES=overrides, LC_ALL="C.UTF-8",
                          MESA_VK_WSI_DEBUG="sw", DXVK_LOG_PATH="none", ANTHRACITE_CONFIG_DIR=work + "/config")
        os.environ.setdefault("WINEDEBUG", "-all")
        with open(place / "log", "w+") as log:
            try:
                for command in ((wine, "wineboot", "-i"), (wine, *NO_RANDR), (server, "-k"), (server, "-w")):
                    subprocess.run(command, stdout=log, stderr=log, timeout=120)
                yield [shutil.copy(program, place) for program in programs], log
            except BaseException:
                log.flush()
                log.seek(0)
                print(log.read()[-3000:])
                raise
            finally:
                subprocess.run([server, "-k"], timeout=30)
                subprocess.run([server, "-w"], timeout=30)
                os.environ.clear()
                os.environ.update(before)
