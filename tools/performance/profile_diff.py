#!/usr/bin/env python3
"""Function-level CPU profile difference of two binaries (gperftools).

Usage: profile_diff.py LIBPROFILER BASE_BIN NEW_BIN FIXTURE_DIR [RUNS=20] [MODE=self|incl]

Runs each binary RUNS times under LD_PRELOAD=LIBPROFILER (libprofiler.so from
gperftools; no pprof is needed), reads the binary CPUPROFILE files directly,
symbolizes the program counters with `nm`, and prints the functions whose
sample count changed most. Symbol names are normalized (build directory and
LLVM suffixes removed) so the same function matches across builds. MODE self
counts the sampled function only; incl counts every function on the stack.
"""
import bisect
import collections
import glob
import os
import re
import struct
import subprocess
import sys

TEST_DISPLAY = ":5.0"
import tempfile


def load(path):
    data = open(path, "rb").read()
    offset = 0

    def word():
        nonlocal offset
        value = struct.unpack_from("<Q", data, offset)[0]
        offset += 8
        return value

    for _ in range(5):
        word()
    samples = []
    while True:
        count, depth = word(), word()
        pcs = [word() for _ in range(depth)]
        if count == 0 and depth == 1 and pcs == [0]:
            break
        samples.append((count, pcs))
    return samples, data[offset:].decode(errors="replace")


def symbols(binary):
    out = subprocess.check_output(["nm", "-n", "--defined-only", binary], text=True)
    addresses, names = [], []
    for line in out.splitlines():
        parts = line.split()
        if len(parts) >= 3 and parts[1] in "tTwW":
            addresses.append(int(parts[0], 16))
            names.append(parts[2])
    return addresses, names


def normal(name):
    name = re.sub(r"^.*?_057_src_057_", "", name)
    name = re.sub(r"\.llvm\.\d+$", "", name)
    return re.sub(r"_\d+$", "", name)


def aggregate(files, binary, mode):
    addresses, names = symbols(binary)
    counts, total = collections.Counter(), 0
    for path in files:
        samples, maps = load(path)
        segments = []
        for line in maps.splitlines():
            if line.endswith(binary):
                parts = line.split()
                low, high = (int(x, 16) for x in parts[0].split("-"))
                segments.append((low, high, int(parts[2], 16)))
        for count, pcs in samples:
            total += count
            seen = set()
            for pc in (pcs if mode == "incl" else pcs[:1]):
                for low, high, offset in segments:
                    if low <= pc < high:
                        index = bisect.bisect_right(addresses, pc - low + offset) - 1
                        if index >= 0:
                            name = normal(names[index])
                            if name not in seen:
                                seen.add(name)
                                counts[name] += count
                        break
    return counts, total


def main():
    if len(sys.argv) < 5:
        print(__doc__, file=sys.stderr)
        return 2
    profiler, base, new, fixture = sys.argv[1:5]
    runs = int(sys.argv[5]) if len(sys.argv) > 5 else 20
    mode = sys.argv[6] if len(sys.argv) > 6 else "self"
    env = dict(os.environ)
    # Always the nested Xephyr test display, never the inherited one (the user's desktop is :0).
    env["DISPLAY"] = TEST_DISPLAY
    with tempfile.TemporaryDirectory(prefix="anthracite-profile-") as work:
        for run in range(runs):
            for tag, binary in (("a", base), ("b", new)):
                profile_env = dict(env, LD_PRELOAD=profiler, CPUPROFILE=f"{work}/{tag}{run}.prof",
                                   CPUPROFILE_FREQUENCY="4000")
                subprocess.run([binary, f"{fixture}/vault", f"{fixture}/heavy.md", "read", "wheel"],
                               env=profile_env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        a, ta = aggregate(sorted(glob.glob(f"{work}/a*.prof")), base, mode)
        b, tb = aggregate(sorted(glob.glob(f"{work}/b*.prof")), new, mode)
    print(f"samples base={ta} new={tb} mode={mode}")
    rows = sorted(set(a) | set(b), key=lambda k: -(b[k] - a[k]))
    for name in rows[:20] + ["..."] + rows[-10:]:
        if name == "...":
            print("...")
            continue
        print(f"{b[name] - a[name]:+7d}  {a[name]:7d} {b[name]:7d}  {name[-110:]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
