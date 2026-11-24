#!/usr/bin/env python3
"""A/B wall-time comparison of two document_performance binaries.

Usage: ab_compare.py BASE_BIN NEW_BIN FIXTURE_DIR [RUNS=31] [ROUNDS=2]

FIXTURE_DIR comes from tools/performance/gen_fixture.py. Each round runs both
binaries RUNS times, alternating the order every run, and prints, per phase,
the median and the minimum of the first frame's total (the first
`event=perf_phase ... calls>0` line). Run it when the load average is low
(below 2): phases include parallel wrap jobs. A failed run is retried twice.
"""
import os
import re
import statistics
import subprocess
import sys

TEST_DISPLAY = ":5.0"

PHASES = ("font_glyph", "visual_prepare", "visual_paint", "doc_layout", "rend_flush")
LINE = re.compile(r"name=(\w+) calls=([1-9]\d*) total_ns=(\d+)")


def first_frame(binary, fixture, env):
    for _ in range(3):
        run = subprocess.run([binary, f"{fixture}/vault", f"{fixture}/heavy.md", "read", "wheel"],
                             capture_output=True, text=True, env=env, check=False)
        if run.returncode == 0:
            break
    values, seen = {}, set()
    for match in LINE.finditer(run.stdout):
        if match[1] not in seen:
            seen.add(match[1])
            values[match[1]] = int(match[3]) / 1e6
    return values


def main():
    if len(sys.argv) < 4:
        print(__doc__, file=sys.stderr)
        return 2
    base, new, fixture = sys.argv[1:4]
    runs = int(sys.argv[4]) if len(sys.argv) > 4 else 31
    rounds = int(sys.argv[5]) if len(sys.argv) > 5 else 2
    env = dict(os.environ)
    # Always the nested Xephyr test display, never the inherited one (the user's desktop is :0).
    env["DISPLAY"] = TEST_DISPLAY
    for index in range(rounds):
        samples = ({}, {})
        for run in range(runs):
            order = ((0, base), (1, new)) if run % 2 == 0 else ((1, new), (0, base))
            for side, binary in order:
                for phase, value in first_frame(binary, fixture, env).items():
                    samples[side].setdefault(phase, []).append(value)
        with open("/proc/loadavg") as handle:
            load = handle.read().split()[0]
        print(f"round {index + 1}  load={load}")
        for phase in PHASES:
            a, b = samples[0].get(phase), samples[1].get(phase)
            if not a or not b:
                continue
            ma, mb, la, lb = statistics.median(a), statistics.median(b), min(a), min(b)
            print(f"  {phase:15s} median {ma:7.3f} -> {mb:7.3f} ({100 * (mb - ma) / ma:+5.1f}%)"
                  f"  min {la:7.3f} -> {lb:7.3f} ({100 * (lb - la) / la:+5.1f}%)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
