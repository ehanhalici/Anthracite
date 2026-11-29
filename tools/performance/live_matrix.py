#!/usr/bin/env python3
"""CPU of the running applications under identical scripted input.

Usage:
  live_matrix.py --vault DIR --note REL --work DIR --out FILE
                 [--anth NAME=BINARY[,note=REL][,vault=DIR][,session.KEY=N][,ENV=VALUE...]]...
                 [--obsidian] [--perf PERF_BINARY --perf-dir DIR]
                 [--inputs idle,wheel,fast,drag] [--runs 5] [--seconds 20]
                 [--rate 20] [--fast-rate 50] [--period 2.0] [--size WxH] [--i3]

Every application starts isolated, on a COPY of the vault under --work (own
ANTHRACITE_CONFIG_DIR with autosave off; Obsidian with its own --user-data-dir).
Applications already running are neither touched nor counted. Only wheel and
scrollbar-drag input is sent (xt_input.py); each cell is first probed to scroll,
and the run stops if the pointer is moved. With --i3 every application gets its
own workspace and the previous one is restored. --work is deleted at the end
unless --keep is given.

A variant may take its content from another vault (vault=DIR, a modified copy)
and override numbers of the saved session (session.doc_font_px=18,
session.sidebar_open=0). With --perf every measured Anthracite run is also
sampled (all threads, DWARF chains) into DIR/NAME-INPUT-RUN.data. The display is $DISPLAY: use :5.0 except for an
explicitly agreed measurement on the real desktop.
"""
import argparse
import json
import os
import random
import secrets
import shutil
import statistics
import subprocess
import sys
import threading
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import proc_cpu  # noqa: E402

SESSION_DEFAULTS = {"viewmode": 1, "split": 0, "active": 0, "right_active": 0, "sidebar_open": 1}


def read_json(path, fallback):
    try:
        with open(path, encoding="utf-8") as handle:
            return json.load(handle)
    except (OSError, ValueError):
        return fallback


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2), encoding="utf-8")


def copy_vault(source, target):
    shutil.copytree(source, target, ignore=shutil.ignore_patterns(".git", ".trash"), symlinks=True)


def user_session(config_root, vault):
    """The user's saved view settings for this vault (fonts, sidebar), if any."""
    for entry in read_json(config_root / "vaults.json", {}).get("vaults", []):
        if Path(entry.get("path", "")) == vault:
            return read_json(config_root / entry.get("conf_dir", "") / "session.json", {})
    return {}


class App:
    """One launched application and what is needed to drive and measure it."""

    def __init__(self, name, kind):
        self.name, self.kind = name, kind
        self.process = None
        self.frames = []  # arrival time of each frame line
        self.durations = []  # the app's own wall time of that frame, ms
        self.window = None
        self.workspace = f"perf-{name}"

    def watch_frames(self):
        for line in self.process.stdout:
            if line.startswith("event=frame_present"):
                _, _, value = line.strip().partition("elapsed_ns=")
                self.durations.append(int(value) / 1e6 if value.isdigit() else 0.0)
                self.frames.append(time.monotonic())

    def stop(self):
        if self.process and self.process.poll() is None:
            self.process.terminate()
            try:
                self.process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                self.process.kill()


def prepare_anthracite(app, spec, args, work):
    source = Path(args.vault).resolve()
    vault = work / f"vault-{app.name}"
    copy_vault(Path(spec.get("vault", source)).resolve(), vault)
    config = work / f"config-{app.name}"
    user_root = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "anthracite"
    settings = read_json(user_root / "config.json", {})
    settings.update({"autosave_enabled": 0})
    write_json(config / "config.json", settings)
    write_json(config / "vaults.json", {"active_vault": str(vault),
                                        "vaults": [{"path": str(vault), "name": vault.name, "conf_dir": "v_0"}]})
    session = {**SESSION_DEFAULTS, **user_session(user_root, source)}
    note = spec.get("note", args.note)
    session.update({"tabs": [{"path": str(vault / note), "scroll": 0, "pane": 0}],
                    "tab_count": 1, "active": 0, "right_active": 0, "split": 0, "viewmode": 1})
    session["open_dirs"] = []
    session.update(spec.get("session", {}))
    write_json(config / "v_0" / "session.json", session)
    env = dict(os.environ, ANTHRACITE_CONFIG_DIR=str(config), ANTHRACITE_TRACE_FRAMES="1", **spec["env"])
    binary = str(Path(spec["binary"]).resolve())
    # stdbuf: the frame lines must arrive as they happen, not when a buffer fills.
    command = ([shutil.which("stdbuf"), "-oL"] if shutil.which("stdbuf") else []) + [binary]
    app.log = open(work / f"{app.name}.stderr", "w", encoding="utf-8")
    app.process = subprocess.Popen(command, env=env, cwd=str(HERE.parents[1]), text=True, errors="replace",
                                   stdout=subprocess.PIPE, stderr=app.log)
    threading.Thread(target=app.watch_frames, daemon=True).start()


def prepare_obsidian(app, args, work):
    vault = work / "vault-obsidian"
    copy_vault(Path(args.vault).resolve(), vault)
    data = work / "obsidian-data"
    data.mkdir(parents=True)
    user_data = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "obsidian"
    for bundle in user_data.glob("obsidian-*.asar"):  # the in-app update the user runs
        shutil.copy2(bundle, data / bundle.name)
    write_json(data / "obsidian.json", {"vaults": {secrets.token_hex(8): {
        "path": str(vault), "ts": int(time.time() * 1000), "open": True}}, "frame": "native"})
    layout = read_json(vault / ".obsidian" / "workspace.json", {})
    leaf = {"id": secrets.token_hex(8), "type": "leaf", "state": {
        "type": "markdown", "state": {"file": args.note, "mode": args.obsidian_mode, "source": False}}}
    tabs = {"id": secrets.token_hex(8), "type": "tabs", "children": [leaf]}
    layout.update({"main": {"id": secrets.token_hex(8), "type": "split", "children": [tabs],
                            "direction": "vertical"}, "active": leaf["id"]})
    for side in ("left", "right"):
        if isinstance(layout.get(side), dict):
            layout[side]["collapsed"] = side == "right" or layout[side].get("collapsed", True)
    write_json(vault / ".obsidian" / "workspace.json", layout)
    app.log = open(work / "obsidian.stderr", "w", encoding="utf-8")
    app.process = subprocess.Popen([args.obsidian_command, f"--user-data-dir={data}"],
                                   stdout=app.log, stderr=app.log)


def i3(*words):
    return subprocess.run(["i3-msg", *words], capture_output=True, text=True, check=False).stdout


def focused_workspace():
    for space in json.loads(i3("-t", "get_workspaces") or "[]"):
        if space.get("focused"):
            return space.get("name")
    return None


def app_family(app):
    return proc_cpu.group_pids([app.kind], proc_cpu.process_table(),
                               roots={app.kind: [app.process.pid]}).get(app.kind, [])


def wait_window(app, before, timeout=60):
    """The largest window of this launch that did not exist before it."""
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if app.process.poll() is not None:
            raise SystemExit(f"{app.name} exited early with {app.process.returncode}; see its stderr")
        found = []
        for window in proc_cpu.app_windows(app.kind, app_family(app)):
            box = proc_cpu.window_box(window)
            if window not in before and box and box[2] > 200 and box[3] > 200:
                found.append((box[2] * box[3], window))
        if found:
            return max(found)[1]
        time.sleep(0.5)
    raise SystemExit(f"{app.name}: no window after {timeout} s")


def known_windows():
    return set(proc_cpu.app_windows("anthracite", []))


def place(app, args, before):
    window = app.window = wait_window(app, before)
    if args.size:
        width, height = args.size.split("x")
        if args.i3:
            i3(f"[id={window}] floating enable, resize set {width} px {height} px, move position 0 px 0 px")
        else:
            proc_cpu.xdotool("windowsize", "--sync", window, width, height)
            proc_cpu.xdotool("windowmove", window, "0", "0")
    time.sleep(1.0)


def show(app, args):
    if args.i3:
        i3("workspace", app.workspace)
    else:
        # Without a window manager the target is raised over the others.
        proc_cpu.xdotool("windowraise", app.window)
    time.sleep(0.8)


def input_command(app, kind, args, probe=False):
    rate = args.fast_rate if kind == "fast" else args.rate
    command = [sys.executable, "-B", str(HERE / "xt_input.py"), "drag" if kind == "drag" else "wheel",
               "--window", app.window, "--seconds", str(args.seconds)]
    if kind == "drag":
        command += ["--period", str(args.period),
                    "--from-right", str(args.obsidian_from_right if app.kind == "obsidian" else 5)]
    else:
        command += ["--rate", str(rate), "--sweep", str(args.sweep)]
    return command + (["--probe"] if probe else [])


def checked(command):
    run = subprocess.run(command, capture_output=True, text=True, check=False)
    if run.returncode != 0:
        raise SystemExit(f"input failed ({run.returncode}): {run.stdout.strip()} {run.stderr.strip()[-300:]}")
    return json.loads(run.stdout.strip().splitlines()[-1])


def start_perf(app, kind, label, args):
    if not getattr(args, "perf", None) or app.kind != "anthracite" or label is None:
        return None
    Path(args.perf_dir).mkdir(parents=True, exist_ok=True)
    out = Path(args.perf_dir) / f"{app.name}-{kind}-{label}.data"
    # --user-callchains: with perf_event_paranoid=2 kernel chains are refused.
    return subprocess.Popen([args.perf, "record", "-e", "task-clock:u", "--call-graph=dwarf", "--user-callchains",
                             "-F", "999", "-p", str(app.process.pid), "-o", str(out),
                             "--", "sleep", str(args.seconds)],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def one_run(app, kind, args, label=None):
    show(app, args)
    roots = {"anthracite": [], "obsidian": []}
    roots[app.kind] = [app.process.pid]
    if kind != "idle":
        checked(input_command(app, kind, args, probe=True))
    sender = None
    if kind != "idle":
        sender = subprocess.Popen(input_command(app, kind, args), stdout=subprocess.PIPE, text=True)
        first = sender.stdout.readline()  # positioning is done; the timed input starts
        if '"ready"' not in first:
            raise SystemExit(f"input aborted: {first.strip()}")
    profiler = start_perf(app, kind, label, args)
    begun = time.monotonic()
    result = proc_cpu.measure([app.kind, "xorg", "compositor"], args.seconds, roots=roots)
    ended = time.monotonic()
    if profiler:
        profiler.wait(timeout=120)
    detail = {}
    if sender:
        out, _ = sender.communicate(timeout=60)
        if sender.returncode != 0:
            raise SystemExit(f"input aborted: {out.strip()}")
        detail = json.loads(out.strip().splitlines()[-1])
    group = result["groups"].get(app.kind, {})
    record = {"pct": group.get("pct", 0.0), "input": detail, "gpu": proc_cpu.gpu_state(), **result}
    if app.kind == "anthracite":
        inside = [t for t in app.frames if begun <= t <= ended]
        gaps = sorted(b - a for a, b in zip(inside, inside[1:]))
        record["frames"] = len(inside)
        record["frame_gap_p95_ms"] = round(1000 * gaps[int(0.95 * (len(gaps) - 1))], 1) if gaps else 0.0
        spent = sorted(d for t, d in zip(app.frames, app.durations) if begun <= t <= ended)
        record["frame_ms_p95"] = round(spent[int(0.95 * (len(spent) - 1))], 2) if spent else 0.0
        record["frame_ms_median"] = round(spent[len(spent) // 2], 2) if spent else 0.0
        if record["frames"]:
            record["cpu_ms_per_frame"] = round(record["pct"] / 100 * result["seconds"] * 1000 / record["frames"], 3)
    return record


def parse_spec(text):
    name, rest = text.split("=", 1)
    parts = rest.split(",")
    spec = {"name": name, "binary": parts[0], "env": {}, "session": {}}
    for part in parts[1:]:
        key, value = part.split("=", 1)
        if key in ("note", "vault"):
            spec[key] = value
        elif key.startswith("session."):
            spec["session"][key.split(".", 1)[1]] = int(value)
        else:
            spec["env"][key] = value
    return spec


def summary(cells):
    rows = []
    for (name, kind), runs in sorted(cells.items()):
        values = [r["pct"] for r in runs]
        row = {"app": name, "input": kind, "runs": len(values), "median": round(statistics.median(values), 2),
               "min": min(values), "max": max(values),
               "largest_process": statistics.median(
                   [r["groups"][r["kind"]]["largest_process_pct"] for r in runs]),
               "xorg": statistics.median([r["groups"].get("xorg", {}).get("pct", 0.0) for r in runs])}
        for key in ("frames", "cpu_ms_per_frame", "frame_gap_p95_ms", "frame_ms_median", "frame_ms_p95"):
            have = [r[key] for r in runs if key in r]
            if have:
                row[key] = round(statistics.median(have), 3)
        rows.append(row)
    return rows


def print_rows(rows):
    for row in rows:
        extra = "".join(f"  {k}={row[k]}" for k in ("frames", "cpu_ms_per_frame", "frame_gap_p95_ms",
                                                  "frame_ms_median", "frame_ms_p95") if k in row)
        print(f"{row['app']:14s} {row['input']:10s} CPU {row['median']:5.1f}% [{row['min']:.1f}-{row['max']:.1f}]"
              f"  xorg {row['xorg']:4.1f}%{extra}")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--vault", required=True)
    parser.add_argument("--note", required=True, help="path inside the vault")
    parser.add_argument("--work", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--anth", action="append", default=[], type=parse_spec)
    parser.add_argument("--obsidian", action="store_true")
    parser.add_argument("--obsidian-command", default="obsidian")
    parser.add_argument("--obsidian-mode", default="preview", choices=("preview", "source"))
    parser.add_argument("--obsidian-from-right", type=int, default=6)
    parser.add_argument("--inputs", default="idle,wheel,fast,drag")
    parser.add_argument("--runs", type=int, default=5)
    parser.add_argument("--seconds", type=float, default=20.0)
    parser.add_argument("--rate", type=float, default=20.0)
    parser.add_argument("--fast-rate", type=float, default=50.0)
    parser.add_argument("--sweep", type=int, default=40)
    parser.add_argument("--period", type=float, default=2.0)
    parser.add_argument("--size")
    parser.add_argument("--i3", action="store_true")
    parser.add_argument("--keep", action="store_true", help="keep --work (vault copies, logs)")
    parser.add_argument("--perf")
    parser.add_argument("--perf-dir")
    args = parser.parse_args()

    work = Path(args.work).resolve()
    if work.exists():
        raise SystemExit(f"{work} already exists; give a new directory (it is deleted at the end)")
    if args.perf and not args.perf_dir:
        raise SystemExit("--perf needs --perf-dir")
    if not args.anth and not args.obsidian:
        raise SystemExit("nothing to measure: give --anth and/or --obsidian")
    work.mkdir(parents=True)
    previous = focused_workspace() if args.i3 else None
    apps, cells = [], {}
    try:
        for spec in args.anth:
            app = App(spec["name"], "anthracite")
            apps.append(app)
            if args.i3:
                i3("workspace", app.workspace)
            before = known_windows()
            prepare_anthracite(app, spec, args, work)
            place(app, args, before)
        if args.obsidian:
            app = App("obsidian", "obsidian")
            apps.append(app)
            if args.i3:
                i3("workspace", app.workspace)
            before = set()  # found by the new process's own pids
            prepare_obsidian(app, args, work)
            place(app, args, before)
            print("Obsidian açıldı; bir onay penceresi varsa şimdi yanıtlayın (20 sn).", flush=True)
            time.sleep(20)
        time.sleep(5)  # startup, indexing, background wrap
        inputs = args.inputs.split(",")
        # One warm-up pass. Its first input (the drag if asked for: it crosses the whole
        # document) is reported as "<input>-cold": first-visit loading and shaping.
        for app in apps:
            moving = sorted((k for k in inputs if k != "idle"), key=lambda k: k != "drag")
            for position, kind in enumerate(moving):
                record = one_run(app, kind, args)
                if position == 0:
                    record["kind"] = app.kind
                    cells[(app.name, f"{kind}-cold")] = [record]
                    print(f"cold {app.name:14s} {kind:6s} {record['pct']:5.1f}%", flush=True)
        order = [(app, kind) for app in apps for kind in inputs]
        rng = random.Random(1)
        for run in range(args.runs):
            rng.shuffle(order)
            for app, kind in order:
                record = one_run(app, kind, args, label=str(run + 1))
                record["kind"] = app.kind
                cells.setdefault((app.name, kind), []).append(record)
                print(f"run {run + 1}/{args.runs} {app.name:14s} {kind:6s} {record['pct']:5.1f}%", flush=True)
    finally:
        for app in apps:
            app.stop()
        if previous:
            i3("workspace", previous)
        if cells:
            rows = summary(cells)
            proc_cpu.save({"args": {k: v for k, v in vars(args).items() if k != "anth"},
                           "anth": args.anth, "summary": rows,
                           "runs": {f"{n}/{k}": v for (n, k), v in cells.items()}}, args.out)
            print_rows(rows)
        if not args.keep:
            shutil.rmtree(work, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
