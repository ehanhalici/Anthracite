#!/usr/bin/env python3
"""One program built for a backend and a window, used from the outside as a person does: it opens a vault of its own,
gets Turkish and Arabic typed, copies and pastes, sees a note change on disk, does not write over what another program
wrote meanwhile, lets no second copy of itself in, ends in order and opens again as it was left. Then it makes notes of
the texts a save left that was cut off, and saves a note with the longest name there is. What counts is what is in the
files and in the log; the pictures are for looking at.

usage: end_to_end.py <build directory> <run directory, new> <X11 display :5.0, :6.0 or :7.0> [<weston>]

The run directory must be one that no run had before: the text that is left unsaved is kept outside it, by the path of
the note, and would come back.

With Weston the program is a Wayland one: in a Weston on the display, or, for one that draws with the graphics card,
in one without a screen, where nothing can be typed and those steps are left out (told as skipped).
XDOTOOL and IMPORT name the programs, and XKB the directory of the keyboard layouts (share/X11/xkb).

A program for Windows (anthracite.exe) runs with Wine, in the shell of windows.nix, over a Windows of its own in the run
directory. DXVK=1 has its Direct3D 11 done by the libraries of ANTHRACITE_DXVK in place of Wine's own.

A program that is one static file runs as on a machine that has nothing for it: no library, no font, no program, no
table of a window system, only the file itself, the directories of the run and those the kernel fills.
"""
import contextlib
import json
import os
import pathlib
import shutil
import subprocess
import sys
import time

for place in ("tests/win_wl", "tests/support"):
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / place))
import in_weston  # noqa: E402
import xlib  # noqa: E402

W, H = 1100, 720
TURKISH, ARABIC = "Şığ öçü ĞÜİ", "مرحبا"
# On X11 xdotool puts what a layout lacks on spare keys. Weston hears nothing of that: it gets a layout of its own,
# Turkish with the Arabic letters on the digits with Shift, and the keys by their numbers.
LAYOUT = """default partial alphanumeric_keys
xkb_symbols "basic" {
    include "tr(basic)"
    key <AE01> { [ 1, Arabic_meem ] };
    key <AE02> { [ 2, Arabic_ra ] };
    key <AE03> { [ 3, Arabic_hah ] };
    key <AE04> { [ 4, Arabic_beh ] };
    key <AE05> { [ 5, Arabic_alef ] };
};
"""
KEYS = {TURKISH: "shift+47 31 34 65 59 60 35 65 shift+34 shift+35 shift+48",
        ARABIC: "shift+10 shift+11 shift+12 shift+13 shift+14"}
FIRST = "ilk not\n"
LONGEST = "ş" * 126 + ".md"     # 255 bytes, the most a name can have
# The root of a machine with nothing on it: $1 is an empty directory, $2 the program, the rest its arguments. The
# process stays the one that was started, so a signal and the end of it are the program's own.
BARE = """root=$1 exe=$2; shift 2
for place in dev proc sys tmp; do mkdir -p "$root/$place"; mount --rbind "/$place" "$root/$place"; done
touch "$root/program"; mount --bind "$exe" "$root/program"
mkdir -p "$root$PWD"; mountpoint -q "$root$PWD" || mount --bind "$PWD" "$root$PWD"
exec chroot "$root" /program "$@"
"""


def beside(note, use, number=0):
    """The file a save puts beside the note for that use (src/os/beside_names.sats)."""
    name, value = note.name.encode(), 14695981039346656037
    for byte in name:
        value = (value ^ byte) * 1099511628211 % 2**64
    cut = name[:200].decode(errors="ignore")
    return note.parent / f".anthracite-{use}-{value:016x}-{number:03}-{cut}.tmp"


def windows(directory, exe, environment):
    """A new Windows in the directory, with the program in it: what starts the program there."""
    place = directory / "windows"
    place.mkdir(parents=True)
    environment |= {"WINEPREFIX": str(place / "prefix"), "WINEDEBUG": "-all", "WINEDLLOVERRIDES": "mscoree,mshtml="}
    wine = os.environ["ANTHRACITE_WINE"]
    # one screen of the size X tells: Xephyr's list of modes has none, and DXVK divides by the rate of the first
    for step in (["wineboot", "-i"], ["reg", "add", r"HKCU\Software\Wine\X11 Driver", "/v", "UseXRandR", "/t", "REG_SZ",
                                      "/d", "N", "/f"]):
        subprocess.run([wine, *step], env=environment, check=True, capture_output=True, timeout=120)
    server = os.path.join(os.path.dirname(wine), "wineserver")
    subprocess.run([server, "-w"], env=environment, check=True, timeout=60)
    shutil.copy(exe, place)
    if os.environ.get("DXVK"):
        for library in ("d3d11.dll", "dxgi.dll"):
            shutil.copyfile(os.path.join(os.environ["ANTHRACITE_DXVK"], library), place / library)
        environment |= {"WINEDLLOVERRIDES": "mscoree,mshtml=;d3d11,dxgi=n", "MESA_VK_WSI_DEBUG": "sw"}
    return [wine, str(place / exe.name)]


class Run:
    def __init__(self, build, directory, display, weston):
        self.run, self.display = directory, display
        self.wine = (build / "anthracite.exe").is_file()
        self.exe = build / ("anthracite.exe" if self.wine else "anthracite")
        self.weston, self.typing = weston, True
        self.command = [str(self.exe)]
        if not self.wine and not xlib.libraries(self.exe):
            (directory / "root").mkdir(parents=True)
            self.command = ["unshare", "--user", "--map-root-user", "--mount", "sh", "-ec", BARE, "sh", str(directory / "root"),
                            str(self.exe)]
            print("step=bare_machine status=ok")
        self.vault, self.config = directory / "vault", directory / "config"
        for made in (self.vault, self.config / "v_0", directory / "home"):
            made.mkdir(parents=True)
        self.note = self.vault / "not.md"
        self.note.write_text(FIRST)
        (self.vault / "öteki.md").write_text("öteki not\n")
        write = lambda path, value: (self.config / path).write_text(json.dumps(value))
        write("config.json", {"autosave_enabled": 0})
        write("vaults.json", {"active_vault": self.told(self.vault), "vaults": [
            {"path": self.told(self.vault), "name": "vault", "conf_dir": "v_0"}]})
        self.opens(self.note)
        self.x11 = {**os.environ, "DISPLAY": display}
        home = str(directory / "home")
        self.environment = {**os.environ, "HOME": home, "XDG_CONFIG_HOME": home, "XDG_STATE_HOME": home,
                            "XDG_CACHE_HOME": home, "XDG_DATA_HOME": home, "LANG": "C.UTF-8",
                            "ANTHRACITE_CONFIG_DIR": self.told(self.config), "DISPLAY": display}
        self.environment.pop("WAYLAND_DISPLAY", None)
        if self.wine:
            self.command = windows(directory, self.exe, self.environment)
        self.pictures, self.starts = 0, 0

    def told(self, path):
        """The path as the program is told it: Wine has the root of this machine as drive Z."""
        return f"Z:{path}" if self.wine else str(path)

    def opens(self, note):
        """The next start has that note open."""
        (self.config / "v_0/session.json").write_text(json.dumps({
            "viewmode": 0, "split": 0, "active": 0, "right_active": 0, "sidebar_open": 1, "tab_count": 1,
            "open_dirs": [], "tabs": [{"path": self.told(note), "scroll": 0, "pane": 0}]}, ensure_ascii=False))

    # ---- What a person does ----

    def xdo(self, *what):
        return subprocess.run([os.environ["XDOTOOL"], *what], env=self.x11, capture_output=True, text=True).stdout

    def key(self, *keys):
        self.xdo("key", "--delay", "60", *keys)
        time.sleep(0.4)

    def types(self, text):
        if self.weston and text in KEYS:
            self.xdo("key", "--delay", "60", *KEYS[text].split())
        else:
            self.xdo("type", "--delay", "60", text)
        time.sleep(0.5)

    def picture(self, name):
        self.pictures += 1
        path = self.run / f"{self.pictures:02d}_{name}.png"
        time.sleep(1)
        if self.typing:
            subprocess.run([os.environ["IMPORT"], "-window", "root", "-crop", f"{W}x{H}+0+0", "+repage", str(path)],
                           env=self.x11, check=True)
        else:
            shooter = os.path.join(os.path.dirname(self.weston), "weston-screenshooter")
            subprocess.run([shooter], cwd=self.run, env=self.environment, check=True, capture_output=True)
            next(self.run.glob("wayland-screenshot-*.png")).rename(path)

    def window(self, by, kind):
        """The window that is found by that comes to the corner and gets the keys."""
        end = time.monotonic() + 20
        while not (found := self.xdo("search", "--onlyvisible", by, kind).split()):
            assert time.monotonic() < end, f"no window {kind}"
            time.sleep(0.1)
        assert len(found) == 1, f"other windows {kind} are on the display: {found}"
        self.xdo("windowsize", "--sync", found[-1], str(W), str(H))
        self.xdo("windowmove", found[-1], "0", "0")
        self.xdo("windowfocus", found[-1])

    # ---- The program ----

    @contextlib.contextmanager
    def place(self):
        """Where the window is shown. Weston is a new one each time: 15.0.1 may crash when a second window comes
        after one that is gone (kiosk_shell_output_set_active_surface_tree)."""
        if not self.weston:
            yield
            return
        with in_weston.running(self.weston, W, H, display=self.display if self.typing else in_weston.CARD) as (_, at):
            self.environment |= {"XDG_RUNTIME_DIR": at, "WAYLAND_DISPLAY": in_weston.SOCKET}
            if self.typing:
                self.window("--class", "^Weston Compositor$")
            yield

    def start(self):
        self.starts += 1
        self.log = self.run / f"log_{self.starts}"
        with open(self.log, "wb") as log:
            process = subprocess.Popen([*self.command, self.told(self.vault)], env=self.environment, cwd=self.run,
                                       stdout=log, stderr=log)
        if not self.weston:
            self.window("--name", "^Anthracite$")
        time.sleep(2)
        assert process.poll() is None, ("it ended", self.said())
        return process

    def end(self, program):
        """Asked to end in order: by the system, or, with Wine, by the keys that close a
        window: the button takes a window manager, and the display has none. Its answer."""
        if self.wine:
            self.key("alt+F4")
        else:
            program.terminate()
        try:
            return program.wait(15)
        except subprocess.TimeoutExpired:
            program.kill()
            raise

    def said(self):
        return self.log.read_text(errors="replace")

    def until(self, holds, what, seconds=10):
        end = time.monotonic() + seconds
        while not holds():
            assert time.monotonic() < end, (what, {p.name: p.read_text() for p in self.vault.glob("*.md")}, self.said()[-600:])
            time.sleep(0.05)
        print(f"step={what} status=ok", flush=True)

    def has(self, *lines):
        return lambda: self.note.read_text().rstrip("\n").split("\n") == [*lines]

    def replace(self, text):
        """As another program saves: a new file takes the place of the note."""
        beside = self.vault / ".baska-program"
        beside.write_text(text)
        beside.replace(self.note)

    def session(self):
        program = self.start()
        try:
            self.picture("open")
            if self.typing:
                self.used()
            else:
                print("step=typing status=skipped reason=no_screen")
            self.replace("dışarıdan yazıldı\nikinci satır\n")
            time.sleep(1)
            self.picture("changed_outside")
            if self.typing:
                self.key("ctrl+End")
                self.types("son")
                self.key("ctrl+s")
                self.until(self.has("dışarıdan yazıldı", "ikinci satır", "son"), "change_outside_is_taken")
                self.contested()
            self.second_copy()
        finally:
            code = self.end(program)
        assert code == 0, (code, self.said()[-600:])
        print("step=ends status=ok")

    def again(self):
        program, before = self.start(), self.note.read_text()
        self.picture("opened_again")
        assert self.end(program) == 0, self.said()[-600:]
        assert self.note.read_text() == before, self.note.read_text()
        print("step=opens_again status=ok")

    def left_by_a_save(self):
        """A program killed while it saved left texts under names no one sees: they are notes once the vault is
        open. The save that follows is of the note with the longest name."""
        deep, longest = self.vault / "klasör" / "derin.md", self.vault / LONGEST
        deep.parent.mkdir()
        deep.write_text("bugünkü\n")
        longest.write_text("uzun adlı\n")
        texts = {beside(deep, "staged"): "onların metni\n", beside(self.vault / "alınmış.md", "old"): "notun kendisi\n",
                 beside(longest, "staged"): "uzun adlının öteki metni\n"}
        for place, text in texts.items():
            place.write_text(text)
        beside(deep, "new").write_text("yar")
        self.opens(longest)
        program = self.start()
        try:
            notes = {deep: "bugünkü\n", self.vault / "klasör" / "derin (kurtarılan).md": "onların metni\n",
                     self.vault / "alınmış.md": "notun kendisi\n", longest: "uzun adlı\n",
                     self.vault / ("ş" * 119 + " (kurtarılan).md"): "uzun adlının öteki metni\n"}
            wrong = {path.name: path.is_file() and path.read_text() for path, text in notes.items()
                     if not path.is_file() or path.read_text() != text}
            assert not wrong, (wrong, self.said()[-600:])
            hidden = [str(path) for path in self.vault.rglob(".anthracite*")]
            assert not hidden, hidden
            assert self.said().count("event=note_recovered") == 3, self.said()[-600:]
            print("step=what_a_killed_save_left_is_a_note status=ok")
            self.picture("recovered")
            if self.typing:
                self.xdo("mousemove", "700", "300")
                self.xdo("click", "1")
                self.key("ctrl+Home")
                self.types("son")
                self.key("ctrl+s")
                self.until(lambda: longest.read_text() == "sonuzun adlı\n", "longest_name_is_saved")
                assert not [*self.vault.rglob(".anthracite*")]
                self.picture("longest_name")
            else:
                print("step=longest_name_is_saved status=skipped reason=no_screen")
        finally:
            code = self.end(program)
        assert code == 0, (code, self.said()[-600:])
        assert "note_unsaved_copy" not in self.said(), self.said()[-600:]

    def used(self):
        self.xdo("mousemove", "700", "300")
        self.xdo("click", "1")
        self.key("ctrl+Home")
        self.types(TURKISH)
        self.key("space")
        self.types(ARABIC)
        self.key("Return")
        self.key("ctrl+s")
        self.until(self.has(f"{TURKISH} {ARABIC}", "ilk not"), "typed_text_is_saved")
        self.picture("typed")
        self.key("ctrl+Home", "shift+End", "ctrl+c", "ctrl+End", "ctrl+v", "ctrl+s")
        self.until(lambda: self.note.read_text().count(f"{TURKISH} {ARABIC}") == 2, "copied_and_pasted")

    def contested(self):
        """The note has text that is not saved, and another program writes it: neither is lost."""
        self.key("ctrl+Home")
        self.types("bana")
        theirs = "onların metni\n"
        self.replace(theirs)
        self.key("ctrl+s")
        time.sleep(1.5)
        assert self.note.read_text() == theirs, self.note.read_text()
        print("step=their_text_is_kept status=ok")
        self.picture("contested")

    def second_copy(self):
        done = subprocess.run([*self.command, self.told(self.vault)], env=self.environment, cwd=self.run,
                              capture_output=True, text=True, timeout=15)
        assert "event=single_instance status=blocked" in done.stdout, (done.returncode, done.stdout[-400:])
        print("step=second_copy_is_refused status=ok")


def layouts(directory):
    """The directory of the layouts with ours in the place of the one the display has."""
    whole = pathlib.Path(os.environ["XKB"])
    (directory / "symbols").mkdir(parents=True)
    for part in (*whole.iterdir(), *(whole / "symbols").iterdir()):
        name = part.relative_to(whole)
        if str(name) not in ("symbols", "symbols/us"):
            (directory / name).symlink_to(part)
    (directory / "symbols/us").write_text(LAYOUT)
    return str(directory)


def main():
    build, directory = (pathlib.Path(p).resolve() for p in sys.argv[1:3])
    display, weston = sys.argv[3], (sys.argv[4:] or [None])[0]
    assert display in (":5.0", ":6.0", ":7.0"), display
    run = Run(build, directory, display, weston)
    run.typing = not (weston and "libEGL" in xlib.libraries(run.exe))
    if weston and run.typing:
        os.environ["XKB_CONFIG_ROOT"] = layouts(directory / "xkb")
    with run.place():
        run.session()
    with run.place():
        run.again()
    with run.place():
        run.left_by_a_save()
    print("event=end_to_end status=passed")


if __name__ == "__main__":
    sys.exit(main())
