#!/usr/bin/env python3
"""CPU time of running applications, read from /proc only (nothing is injected).

Usage:
  proc_cpu.py [--seconds 20] [--out FILE] [--group NAME]...
  proc_cpu.py --free --out FILE          scroll by hand, press Enter when done
  proc_cpu.py --self-test

Groups: anthracite, obsidian, xorg, compositor (default: all that are running).
A group is its matching processes plus every descendant (Electron apps are many
processes). 100% = one core, the same scale as the process row of top/htop.

Per thread the on-CPU time comes from schedstat (nanoseconds); the user/system
split and the last core come from stat. Window geometry (xdotool, if present)
and GPU state (nvidia-smi, if present) are recorded per run; window titles and
file names are not.

--free needs no prompts to be watched: every second it notes which application
has the focus and whether the left button is held, and reports the CPU of the
focused application separately for "wheel or other" and "drag" seconds. No keys
and no pointer positions are recorded.
"""
import argparse
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time

SAMPLE_SECONDS = 0.25
TICK_HZ = os.sysconf("SC_CLK_TCK")
GROUPS = ("anthracite", "obsidian", "xorg", "compositor")


def read(path):
    try:
        with open(path, "rb") as handle:
            return handle.read()
    except OSError:
        return b""


def process_table():
    """pid -> (ppid, argv, exe basename) for every readable process."""
    table = {}
    for name in os.listdir("/proc"):
        if not name.isdigit():
            continue
        stat = read(f"/proc/{name}/stat")
        if not stat:
            continue
        fields = stat[stat.rindex(b")") + 2:].split()
        argv = [a.decode(errors="replace") for a in read(f"/proc/{name}/cmdline").split(b"\0") if a]
        try:
            exe = os.path.basename(os.readlink(f"/proc/{name}/exe")).replace(" (deleted)", "")
        except OSError:
            exe = ""
        table[int(name)] = (int(fields[1]), argv, exe)
    return table


def matches(group, argv, exe):
    first = os.path.basename(argv[0]) if argv else ""
    if group == "anthracite":
        return exe == "anthracite" or first == "anthracite"
    if group == "obsidian":
        # Electron started on Obsidian's app bundle, or a launcher that is Obsidian itself.
        bundle = any("obsidian" in a and a.endswith(".asar") for a in argv)
        return bundle or exe in ("obsidian", "Obsidian") or first in ("obsidian", "Obsidian")
    if group == "xorg":
        return exe in ("X", "Xorg") or first in ("X", "Xorg")
    return exe in ("picom", "compton") or first in ("picom", "compton")


def own_family(table):
    """This process and its ancestors: their command lines mention the apps."""
    pids, pid = set(), os.getpid()
    while pid in table:
        pids.add(pid)
        pid = table[pid][0]
    return pids


def group_pids(groups, table, roots=None):
    """group -> sorted pids (matching processes and their descendants).

    roots: optional group -> [pid] that replaces the name match (isolated runs).
    """
    children = {}
    for pid, (ppid, _, _) in table.items():
        children.setdefault(ppid, []).append(pid)
    skip = own_family(table)
    result = {}
    for group in groups:
        if roots and group in roots:
            queue = [p for p in roots[group] if p in table]
        else:
            queue = [p for p, (_, argv, exe) in table.items() if p not in skip and matches(group, argv, exe)]
        found = set()
        while queue:
            pid = queue.pop()
            if pid not in found:
                found.add(pid)
                queue.extend(children.get(pid, []))
        if found:
            result[group] = sorted(found)
    return result


def role_of(argv):
    # Chromium rewrites its command line into one string, so search inside it.
    found = re.search(r"--type=([\w-]+)", " ".join(argv))
    return found[1] if found else "main"


def thread_sample(pid, tid):
    base = f"/proc/{pid}/task/{tid}"
    stat = read(f"{base}/stat")
    sched = read(f"{base}/schedstat")
    if not stat or not sched:
        return None
    name = stat[stat.index(b"(") + 1:stat.rindex(b")")].decode(errors="replace")
    fields = stat[stat.rindex(b")") + 2:].split()
    return {
        "name": name,
        "run_ns": int(sched.split()[0]),
        "user": int(fields[11]),
        "system": int(fields[12]),
        "core": int(fields[36]),
    }


def core_mhz(core):
    text = read(f"/sys/devices/system/cpu/cpu{core}/cpufreq/scaling_cur_freq")
    return int(text) / 1000 if text.strip().isdigit() else 0.0


def measure(groups, seconds, roots=None, on_second=None, tick=None):
    """Samples every thread of every group for `seconds`; returns the summary."""
    threads = {}  # (group, pid, tid) -> {first, last, role, name}
    timeline = {g: [] for g in groups}
    mhz = {g: [0.0, 0.0] for g in groups}  # sum(mhz * ns), sum(ns)
    seen_pids = set()
    start = time.monotonic()
    first_pass = True
    next_second, bucket = 1, {g: 0 for g in groups}
    while True:
        table = process_table()
        members = group_pids(groups, table, roots)
        for group, pids in members.items():
            for pid in pids:
                seen_pids.add(pid)
                try:
                    tids = os.listdir(f"/proc/{pid}/task")
                except OSError:
                    continue
                for tid in tids:
                    sample = thread_sample(pid, int(tid))
                    if not sample:
                        continue
                    key = (group, pid, int(tid))
                    entry = threads.get(key)
                    if entry is None:
                        # A thread born inside the window counts from zero.
                        zero = sample if first_pass else {"run_ns": 0, "user": 0, "system": 0}
                        entry = threads[key] = {"first": zero, "last": zero, "role": role_of(table[pid][1])}
                    delta = sample["run_ns"] - entry["last"]["run_ns"]
                    if delta > 0:
                        bucket[group] += delta
                        mhz[group][0] += core_mhz(sample["core"]) * delta
                        mhz[group][1] += delta
                    entry["last"] = sample
                    entry["name"] = sample["name"]
        elapsed = time.monotonic() - start
        first_pass = False
        if tick and tick():
            seconds = min(seconds, elapsed)  # the caller asked to stop
        if elapsed >= next_second or elapsed >= seconds:
            span = elapsed - (next_second - 1)
            if span > 0.05:
                for group in groups:
                    timeline[group].append(round(bucket[group] / span / 1e7, 1))
                if on_second:
                    on_second(int(elapsed), {g: timeline[g][-1] for g in groups})
            bucket = {g: 0 for g in groups}
            next_second += 1
        if elapsed >= seconds:
            break
        time.sleep(min(SAMPLE_SECONDS, max(0.0, seconds - elapsed)))
    return summarize(groups, threads, timeline, mhz, elapsed)


def summarize(groups, threads, timeline, mhz, elapsed):
    result = {"seconds": round(elapsed, 3), "loadavg": os.getloadavg()[0], "groups": {}}
    for group in groups:
        processes = {}
        user = system = total = 0.0
        for (g, pid, tid), entry in threads.items():
            if g != group:
                continue
            first, last = entry["first"], entry["last"]
            pct = (last["run_ns"] - first["run_ns"]) / elapsed / 1e7
            user += (last["user"] - first["user"]) / TICK_HZ / elapsed * 100
            system += (last["system"] - first["system"]) / TICK_HZ / elapsed * 100
            total += pct
            process = processes.setdefault(pid, {"pid": pid, "role": entry["role"], "pct": 0.0, "threads": []})
            process["pct"] += pct
            if pct >= 0.05:
                process["threads"].append({"tid": tid, "name": entry.get("name", "?"), "pct": round(pct, 2)})
        if not processes:
            continue
        rows = sorted(processes.values(), key=lambda p: -p["pct"])
        for row in rows:
            row["pct"] = round(row["pct"], 2)
            row["threads"].sort(key=lambda t: -t["pct"])
        result["groups"][group] = {
            "pct": round(total, 2),
            "user_pct": round(user, 1),
            "system_pct": round(system, 1),
            "largest_process_pct": rows[0]["pct"],
            "avg_core_mhz": round(mhz[group][0] / mhz[group][1]) if mhz[group][1] else 0,
            "per_second_pct": timeline[group],
            "processes": [r for r in rows if r["pct"] >= 0.05] or rows[:1],
        }
    return result


def xdotool_path():
    found = shutil.which("xdotool")
    if found:
        return found
    candidates = sorted(glob.glob("/nix/store/*-xdotool-*/bin/xdotool"))
    return candidates[-1] if candidates else None


def xdotool(*args):
    tool = xdotool_path()
    if not tool or not os.environ.get("DISPLAY"):
        return ""
    return subprocess.run([tool, *args], capture_output=True, text=True, check=False).stdout


def app_windows(group, pids):
    """Window ids of an application. Anthracite sets WM_CLASS but no _NET_WM_PID."""
    if group == "anthracite":
        return xdotool("search", "--class", "^Anthracite$").split()
    return [w for pid in pids for w in xdotool("search", "--pid", str(pid)).split()]


def window_box(window):
    """(x, y, width, height) or None."""
    shell = dict(line.split("=", 1) for line in
                 xdotool("getwindowgeometry", "--shell", window).splitlines() if "=" in line)
    if "WIDTH" not in shell:
        return None
    return int(shell["X"]), int(shell["Y"]), int(shell["WIDTH"]), int(shell["HEIGHT"])


def window_sizes(group, pids):
    """Sizes of the application's real (not helper) windows; no titles."""
    boxes = [window_box(w) for w in app_windows(group, pids)]
    return [[b[2], b[3]] for b in boxes if b and b[2] > 200 and b[3] > 200]


def gpu_state():
    if not shutil.which("nvidia-smi"):
        return None
    query = "pstate,utilization.gpu,clocks.gr,power.draw"
    run = subprocess.run(["nvidia-smi", f"--query-gpu={query}", "--format=csv,noheader"],
                         capture_output=True, text=True, check=False)
    return run.stdout.strip() if run.returncode == 0 else None


def describe(groups):
    """Static facts about the running apps: window sizes and the binary in use."""
    table = process_table()
    facts = {}
    for group, pids in group_pids(groups, table).items():
        if group not in ("anthracite", "obsidian"):
            continue
        info = {"processes": len(pids), "windows": window_sizes(group, pids)}
        if group == "anthracite":
            paths = set()
            for pid in pids:
                try:
                    paths.add(os.readlink(f"/proc/{pid}/exe"))
                except OSError:
                    pass
            info["exe"] = sorted(paths)
        facts[group] = info
    return facts


def table_line(label, result):
    parts = []
    for name, group in result["groups"].items():
        parts.append(f"{name} {group['pct']:5.1f}% (en büyük süreç {group['largest_process_pct']:.1f})")
    return f"{label:28s} " + "  ".join(parts)


ACTIVE_PERCENT = 3.0  # below this the focused application was not being used
MAX_FREE_SECONDS = 900


def left_button_probe():
    """A function that says whether the left button is down, or None."""
    try:
        import xt_input
        server = xt_input.Server()
    except (ImportError, SystemExit, OSError):
        return None
    return server.left_held


def free_summary(rows):
    """(app, action) -> CPU of the focused application over its active seconds."""
    cells = {}
    for row in rows:
        app = row["focus"]
        if app is None or row.get(app, 0.0) < ACTIVE_PERCENT:
            continue
        action = "drag" if row["drag"] >= 0.5 else "wheel_or_other"
        cells.setdefault((app, action), []).append(row)
    table = []
    for (app, action), found in sorted(cells.items()):
        values = sorted(r[app] for r in found)
        xorg = sorted(r.get("xorg", 0.0) for r in found)
        table.append({"app": app, "action": action, "seconds": len(values),
                      "median": values[len(values) // 2], "p90": values[int(0.9 * (len(values) - 1))],
                      "max": values[-1], "xorg_median": xorg[len(xorg) // 2]})
    return table


def free(groups, out):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    facts = describe(groups)
    missing = [g for g in ("anthracite", "obsidian") if g not in facts]
    if missing:
        print("Çalışmıyor: " + ", ".join(missing))
        print("İkisinde de 'kısa hedef virdi' notunu açıp komutu yeniden çalıştırın.")
        return 1
    windows = {}
    table = process_table()
    for group, pids in group_pids(["anthracite", "obsidian"], table).items():
        windows.update({w: group for w in app_windows(group, pids)})
    held = left_button_probe()
    print("Kayıt başladı. Sırayla, her biri en az 20 saniye:")
    print("  1) Anthracite: tekerlekle sürekli aşağı-yukarı")
    print("  2) Anthracite: kaydırma çubuğunu sürükleyerek")
    print("  3) Obsidian: tekerlekle")
    print("  4) Obsidian: çubuğu sürükleyerek")
    print("Bitince bu terminale dönüp Enter'a basın.", flush=True)
    done = threading.Event()
    threading.Thread(target=lambda: (sys.stdin.readline(), done.set()), daemon=True).start()
    rows, current = [], {"samples": 0, "held": 0, "focus": []}

    def tick():
        current["samples"] += 1
        current["held"] += bool(held and held())
        current["focus"].append(windows.get(xdotool("getactivewindow").strip()))
        return done.is_set()

    def second(index, values):
        focus = max(set(current["focus"]), key=current["focus"].count) if current["focus"] else None
        rows.append({"t": index, "focus": focus,
                     "drag": round(current["held"] / max(1, current["samples"]), 2), **values})
        current.update({"samples": 0, "held": 0, "focus": []})

    result = measure(groups, MAX_FREE_SECONDS, on_second=second, tick=tick)
    report = {"mode": "free", "facts": facts, "facts_end": describe(groups), "gpu": gpu_state(),
              "button_probe": held is not None, "summary": free_summary(rows), "timeline": rows,
              "totals": result}
    save(report, out)
    print("\nÖzet (100% = bir çekirdek; yalnız kullanılan saniyeler):")
    for row in report["summary"]:
        print(f"  {row['app']:11s} {row['action']:15s} {row['seconds']:3d} sn  medyan {row['median']:5.1f}%"
              f"  p90 {row['p90']:5.1f}%  xorg {row['xorg_median']:4.1f}%")
    print(f"Kaydedildi: {out}")
    return 0


def save(report, out):
    if not out:
        return
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    with open(out, "w", encoding="utf-8") as handle:
        json.dump(report, handle, indent=1)


def self_test():
    """A child with a known duty cycle must be measured within a few points."""
    code = ("import time\n"
            "while True:\n"
            "    end = time.process_time() + 0.006\n"
            "    while time.process_time() < end: pass\n"
            "    time.sleep(0.014)\n")
    child = subprocess.Popen([sys.executable, "-c", code])
    try:
        time.sleep(0.3)
        before = time.monotonic(), sum(float(x) for x in cpu_seconds(child.pid))
        result = measure(["anthracite"], 3.0, roots={"anthracite": [child.pid]})
        after = time.monotonic(), sum(float(x) for x in cpu_seconds(child.pid))
    finally:
        child.kill()
        child.wait()
    measured = result["groups"]["anthracite"]["pct"]
    expected = (after[1] - before[1]) / (after[0] - before[0]) * 100
    ok = abs(measured - expected) <= 3.0 and 10.0 < measured < 45.0
    print(f"self-test measured={measured:.1f}% stat_ticks={expected:.1f}% {'ok' if ok else 'FAILED'}")
    return 0 if ok else 1


def cpu_seconds(pid):
    stat = read(f"/proc/{pid}/stat")
    fields = stat[stat.rindex(b")") + 2:].split()
    return int(fields[11]) / TICK_HZ, int(fields[12]) / TICK_HZ


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--seconds", type=float, default=20.0)
    parser.add_argument("--out")
    parser.add_argument("--group", action="append", choices=GROUPS)
    parser.add_argument("--free", action="store_true")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        return self_test()
    groups = args.group or list(GROUPS)
    if args.free:
        return free(groups, args.out)
    report = {"mode": "window", "facts": describe(groups), **measure(groups, args.seconds)}
    save(report, args.out)
    print(table_line(f"{args.seconds:g} sn", report))
    return 0


if __name__ == "__main__":
    sys.exit(main())
