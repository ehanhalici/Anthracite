"""Worker pool scaling and contention check (CTest label perf).

Usage: pool_scaling_driver.py PARALLEL_WRAP_CONTRACTS [--cpu N]

Runs parallel line shaping of the synthetic fixture with 1, 2, 4 and all
workers, with per-worker hardware counters (ANTHRACITE_WORKER_COUNTERS=1):

- total instructions within 10% of the single-worker run (work does not grow),
- total cycles at most 1.25x (cores do not stall each other: no shared hot
  cache lines, no lock convoys),
- cache misses below 0.5 per 1000 instructions for every worker count (each
  worker warms its own font copy; false sharing would multiply this),
- wall-time speedup at least 1.6x with 2 workers and 2.5x with 4.

A process's wall is the median of its runs 1..5 (run 0 also opens every
worker's font).

Method. The pool pins each worker to both logical CPUs of one physical core,
so another program on a worker core's SMT sibling slows that worker by up to
~1.5x without ever taking its CPU away (no run-queue delay; more cycles for
the same instructions). A load average does not see that. Therefore:

1. Placement: /proc/stat is sampled for PRESAMPLE_S. A core is quiet when each
   of its logical CPUs was busy at most CORE_BUSY_MAX of the sample. The L3
   domain with the most quiet cores (then the least busy in all) is chosen, or
   the domain of CPU N with --cpu N. Every worker count runs under an affinity
   of the domain's quiet cores (both siblings each): the same cores for the
   single-worker reference and for the others. "All workers" is one per quiet
   core but the main thread's, measured when that is more than 4. Fewer than
   MIN_CORES quiet cores (4 workers + the main thread's core): skip.
2. Disturbance: each attempt is one process. Its foreign CPU time is the busy
   time of the chosen CPUs over the process's lifetime (/proc/stat) minus the
   process's own CPU time (rusage). An idle desktop leaves about 0.1-0.3 of
   one CPU of short bursts spread over a domain; one sibling kept busy adds
   its duty cycle. An attempt whose foreign time exceeds FOREIGN_MAX of its
   elapsed time is discarded (reason "hog" when one chosen CPU was busy for
   most of the attempt, else "spread"). Only these system signals decide;
   nothing the test measures does, and the decision precedes the checks.
3. Attempts go round-robin over the worker counts until each has WANT
   undisturbed attempts, at most TRIES per count. The fastest undisturbed
   attempt of each count is kept (noise only slows a run down); the checks use
   the kept attempts. A count with fewer than MIN_GOOD undisturbed attempts
   (the rest of its attempts were disturbed, so the machine stayed busy and
   one attempt just under FOREIGN_MAX may be slowed too): skip.

Exit 77 (skip) without a display, without hardware counters, when the machine
is busy (load average above a quarter of the CPUs, too few quiet cores, or too
few undisturbed attempts for a worker count).
"""
import os
import re
import resource
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SKIP = 77
REPEAT = "6"
PRESAMPLE_S = 0.5
PRESAMPLES = 3  # samples tried before giving up on quiet cores
CORE_BUSY_MAX = 0.25  # per logical CPU, fraction of the pre-sample
MIN_CORES = 5
FOREIGN_MAX = 0.35  # foreign CPU time per attempt, fraction of the attempt's elapsed time
HOG_SHARE = 0.9  # a chosen CPU busy this fraction of an attempt marks a "hog"
WANT = 5
MIN_GOOD = 3
TRIES = 12
TICK_S = 1.0 / os.sysconf("SC_CLK_TCK")


def busy():
    return os.getloadavg()[0] > os.cpu_count() / 4


def cpu_list(text):
    out = set()
    for part in text.strip().split(","):
        if part:
            a, _, b = part.partition("-")
            out.update(range(int(a), int(b or a) + 1))
    return out


def sysfs_list(cpu, name):
    try:
        return cpu_list(Path(f"/sys/devices/system/cpu/cpu{cpu}/{name}").read_text())
    except OSError:
        return {cpu}


def topology(allowed):
    """L3 domains of the allowed CPUs, each a list of cores (sorted tuples of allowed CPUs)."""
    domains = {}
    for c in sorted(allowed):
        l3 = tuple(sorted(sysfs_list(c, "cache/index3/shared_cpu_list") & allowed))
        core = tuple(sorted(sysfs_list(c, "topology/thread_siblings_list") & allowed))
        cores = domains.setdefault(l3, [])
        if core not in cores:
            cores.append(core)
    return domains


def stat_busy():
    """Per-CPU busy and total seconds from /proc/stat (busy excludes idle and iowait)."""
    busy_s, total_s = {}, {}
    with open("/proc/stat") as f:
        for line in f:
            if line.startswith("cpu") and line[3].isdigit():
                v = [int(x) for x in line.split()[1:9]]
                c = int(line.split()[0][3:])
                busy_s[c] = (sum(v) - v[3] - v[4]) * TICK_S
                total_s[c] = sum(v) * TICK_S
    return busy_s, total_s


def choose_cores(allowed, force_cpu):
    domains = topology(allowed)
    if force_cpu is not None:
        domains = {d: cores for d, cores in domains.items() if force_cpu in d}
        if not domains:
            raise SystemExit(f"--cpu {force_cpu} is not in the affinity mask")
    last = None
    for _ in range(PRESAMPLES):
        b0, t0 = stat_busy()
        time.sleep(PRESAMPLE_S)
        b1, t1 = stat_busy()
        load = {c: (b1[c] - b0[c]) / max(t1[c] - t0[c], TICK_S) for c in allowed}
        best = None
        for d, cores in domains.items():
            ranked = sorted(cores, key=lambda core: sum(load[c] for c in core))
            quiet = [core for core in ranked if max(load[c] for c in core) <= CORE_BUSY_MAX]
            key = (-len(quiet), sum(load[c] for c in d))
            if best is None or key < best[0]:
                best = (key, d, ranked, quiet)
        last = (best, load)
        if len(best[3]) >= MIN_CORES:
            break
    (_, d, ranked, quiet), load = last
    print("event=pool_scaling_cores domain=" + ",".join(map(str, d)) + " ranked="
          + " ".join("/".join(map(str, core)) + ":" + "/".join(f"{load[c]:.2f}" for c in core) for core in ranked)
          + " chosen=" + ",".join("/".join(map(str, core)) for core in quiet) + f" limit={CORE_BUSY_MAX}")
    if len(quiet) < MIN_CORES:
        return None
    return sorted(c for core in quiet for c in core), len(quiet)


def run(binary, heavy, workers, cpus):
    env = dict(os.environ, ANTHRACITE_WORKERS=str(workers), ANTHRACITE_WORKER_COUNTERS="1")
    own0 = resource.getrusage(resource.RUSAGE_CHILDREN)
    b0, _ = stat_busy()
    t0 = time.monotonic()
    result = subprocess.run([binary, heavy, REPEAT], env=env, capture_output=True, text=True, timeout=600,
                            preexec_fn=lambda: os.sched_setaffinity(0, cpus))
    elapsed = time.monotonic() - t0
    b1, _ = stat_busy()
    own1 = resource.getrusage(resource.RUSAGE_CHILDREN)
    if result.returncode == SKIP:
        return None
    if result.returncode != 0:
        raise SystemExit(f"workers={workers} failed rc={result.returncode}\n{result.stdout[-2000:]}")
    own = (own1.ru_utime - own0.ru_utime) + (own1.ru_stime - own0.ru_stime)
    used = {c: b1[c] - b0[c] for c in cpus}
    foreign = sum(used.values()) - own
    top = max(cpus, key=lambda c: used[c])
    disturbed = foreign > FOREIGN_MAX * elapsed
    reason = ("hog" if used[top] >= HOG_SHARE * elapsed else "spread") if disturbed else ""
    runs = [int(m.group(2)) for m in re.finditer(r"run=(\d+) errors=0 elapsed_ns=(\d+)", result.stdout)
            if m.group(1) != "0"]  # run 0 also opens every worker's font
    pool = dict(re.findall(r"(\w+)=(\d+)", next(l for l in result.stdout.splitlines() if l.startswith("event=parallel_wrap_pool"))))
    return {"wall": statistics.median(runs), **{k: int(v) for k, v in pool.items()},
            "elapsed": elapsed, "own": own, "foreign": foreign, "top": top, "top_busy": used[top],
            "disturbed": disturbed, "reason": reason}


def main():
    args = sys.argv[1:]
    force_cpu = None
    if "--cpu" in args:
        i = args.index("--cpu")
        force_cpu = int(args[i + 1])
        del args[i:i + 2]
    binary = args[0]
    if busy():
        print("SKIP: machine busy")
        return SKIP
    chosen = choose_cores(set(os.sched_getaffinity(0)), force_cpu)
    if chosen is None:
        print(f"SKIP: machine busy (fewer than {MIN_CORES} quiet cores in the domain)")
        return SKIP
    cpus, ncores = chosen
    counts = [1, 2, 4]
    all_workers = ncores - 1
    if all_workers > 4:
        counts.append(all_workers)
    attempts = {n: [] for n in counts}
    with tempfile.TemporaryDirectory(prefix="anthracite-pool-scaling-") as root:
        subprocess.run([sys.executable, str(ROOT / "tools/performance/gen_fixture.py"), root], check=True, stdout=subprocess.DEVNULL)
        heavy = str(Path(root) / "heavy.md")
        pending = list(counts)
        while pending:
            for n in list(pending):
                r = run(binary, heavy, n, cpus)
                if r is None:
                    print("SKIP: no X display")
                    return SKIP
                attempts[n].append(r)
                print(f"event=pool_scaling_attempt workers={n} try={len(attempts[n])} wall_ms={r['wall'] / 1e6:.1f} "
                      f"elapsed_ms={r['elapsed'] * 1e3:.0f} own_ms={r['own'] * 1e3:.0f} foreign_ms={r['foreign'] * 1e3:.0f} "
                      f"foreign_frac={r['foreign'] / r['elapsed']:.3f} top_cpu={r['top']} top_busy_frac={r['top_busy'] / r['elapsed']:.2f} "
                      + (f"discarded={r['reason']}" if r["disturbed"] else "undisturbed"))
                good = sum(1 for a in attempts[n] if not a["disturbed"])
                if good >= WANT or len(attempts[n]) >= TRIES:
                    pending.remove(n)
    results = {}
    for n in counts:
        good = [a for a in attempts[n] if not a["disturbed"]]
        bad = [a for a in attempts[n] if a["disturbed"]]
        reasons = {}
        for a in bad:
            reasons[a["reason"]] = reasons.get(a["reason"], 0) + 1
        why = ",".join(f"{k}:{v}" for k, v in sorted(reasons.items())) or "none"
        if len(good) < MIN_GOOD:
            print(f"event=pool_scaling_kept workers={n} undisturbed={len(good)} discarded={len(bad)} reasons={why}")
            print(f"SKIP: machine busy during measurement (workers={n}: {len(bad)} attempts disturbed, {why}; "
                  f"{len(good)} undisturbed, {MIN_GOOD} needed)")
            return SKIP
        kept = min(good, key=lambda a: a["wall"])
        print(f"event=pool_scaling_kept workers={n} attempt={attempts[n].index(kept) + 1} wall_ms={kept['wall'] / 1e6:.1f} "
              f"undisturbed={len(good)} discarded={len(bad)} reasons={why}")
        results[n] = kept
    base = results[1]
    if base["cycles"] == 0:
        print("SKIP: hardware counters unavailable")
        return SKIP
    failures = []
    for n, r in results.items():
        speedup = base["wall"] / r["wall"]
        inst = r["instructions"] / base["instructions"]
        cyc = r["cycles"] / base["cycles"]
        mpki = 1000.0 * r["cache_misses"] / max(1, r["instructions"])
        print(f"event=pool_scaling workers={n} wall_ms={r['wall'] / 1e6:.1f} speedup={speedup:.2f} "
              f"instructions_ratio={inst:.3f} cycles_ratio={cyc:.3f} misses_per_kinst={mpki:.3f} steals={r['steals']}")
        if not 0.9 <= inst <= 1.1:
            failures.append(f"workers={n}: instructions ratio {inst:.3f}")
        if cyc > 1.25:
            failures.append(f"workers={n}: cycles ratio {cyc:.3f} (contention)")
        if mpki > 0.5:
            failures.append(f"workers={n}: {mpki:.3f} cache misses per 1000 instructions")
        if n == 2 and speedup < 1.6:
            failures.append(f"workers=2: speedup {speedup:.2f}")
        if n == 4 and speedup < 2.5:
            failures.append(f"workers=4: speedup {speedup:.2f}")
    for f in failures:
        print("FAIL", f)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
