"""Deterministic performance budgets (counters, not wall time).

Usage: perf_budget.py DOCUMENT_PERFORMANCE SEARCH_PERFORMANCE

Generates the synthetic fixture, runs the read-mode wheel scenario and the
literal search benchmark, then checks work counters (shaping calls, rebuilds,
allocations, GL flushes, live memory). Counters do not depend on CPU speed or
VSync, so this can gate regressions where frame times cannot. Exit 77 (CTest
SKIP) when no X display or Xvfb is available.

Budgets are ratchets: when an optimization lowers a counter, lower its budget
here in the same change. Values were taken from Debug runs on
2026-11-17 / 2026-11-18 (see docs/performans_analizi.md) with ~10% headroom.
"""
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/performance"))
import summarize  # noqa: E402

SKIP = 77
# (label, metric, statistic, maximum)
DOCUMENT_BUDGETS = [
    # First frame shapes only the viewport band (visible-first wrap, 2026-11-18);
    # the rest is shaped in "background" frames before warm_idle.
    ("first", "counter.wrap_builds", "max", 1),
    ("first", "counter.layout_builds", "max", 1),        # full layout over placeholders
    ("first", "counter.layout_updates", "max", 2),       # 1 today: incremental after band shaping
    ("first", "counter.wrap_lines", "max", 16),          # 13 today (was all 1296 lines)
    ("first", "counter.shape_calls", "max", 48),         # 40 today (was 824)
    ("first", "counter.alloc_calls", "max", 2_600),      # 2,338 today (85,049 before in-place layout buffer writes; was 173,073)
    ("first", "counter.gl_flush_calls", "max", 85),      # 70 today, solid quads joining text batches (was 91); atlas uploads flush
    # heap_allocs: every ATS allocation through the arena hooks (boxes, arrays, buffers), not only Buf;
    # shape_heap_allocs: the part made inside shaping calls. Region/monad work (2026-11-25) lowers these.
    ("first", "counter.heap_allocs", "max", 16_000),           # 15,029 today (15,868 before per-face substitution workspace) (182,577 before in-place layout buffer writes; 992,060 before flat index results)
    ("first", "counter.shape_heap_allocs", "max", 10_500),     # 9,988 today (per-face substitution workspace; 10,890 before), 41 shape calls (was 377,449; 25,797 before in-place context arena reset)
    ("background", "counter.wrap_builds", "max", 0),     # no rebuild while draining
    ("background", "counter.layout_builds", "max", 0),   # incremental only
    ("background", "counter.layout_updates", "max", 1),
    ("warm_idle", "counter.wrap_lines", "max", 0),       # background fully drained
    ("warm_idle", "counter.shape_calls", "max", 0),
    ("warm_idle", "counter.wrap_builds", "max", 0),
    ("warm_idle", "counter.layout_builds", "max", 0),
    ("warm_idle", "counter.alloc_calls", "max", 32),     # 12 today
    ("warm_idle", "counter.heap_allocs", "max", 0),            # 0 today: an idle frame allocates nothing (was 18,687; 425 before in-place plan/text caches)
    ("warm_idle", "counter.gl_flush_calls", "max", 6),   # 2 today (29 when each task box and strike line ended the text batch)
    ("warm_scroll_wheel", "counter.wrap_builds", "max", 0),
    ("warm_scroll_wheel", "counter.layout_builds", "max", 0),
    ("warm_scroll_wheel", "counter.shape_calls", "median", 2),   # 1 today
    ("warm_scroll_wheel", "counter.shape_calls", "p95", 6),      # 4 today
    ("warm_scroll_wheel", "counter.alloc_calls", "p95", 250),    # 222 today with the shape-plan cache (was 465)
    ("warm_scroll_wheel", "counter.heap_allocs", "p95", 700),     # 641 today (per-face substitution workspace; 730 before), 644 of it shaping (was 51,108)
]
# links.md: an inline link on many single letters between embeds, so underlines alternate
# with text all down the page. Solid quads must stay in the text batch.
# The scroll limit was raised from 12 to 20 on 2026-11-29 (approved exception to the ratchet):
# embeds lost their frame and most of their indent, so their text is wider, each embed is
# shorter and more of them fit on screen. Every visible embed flushes twice (clip push and
# pop); the cost per embed did not change, and with the old text width the p95 was 12 again.
LINKS_BUDGETS = [
    ("warm_idle", "counter.gl_flush_calls", "max", 6),            # 4 today (was 40)
    ("warm_scroll_wheel", "counter.gl_flush_calls", "p95", 20),   # 16 today with the wider embeds (was 216 before the batching)
]
SEARCH_BUDGETS = [
    ("search", "counter.alloc_calls", "max", 1_200),     # 1,079 today for 50 notes
    ("search", "counter.heap_allocs", "max", 3_000),     # 2,866 today for 50 notes
    ("search", "counter.document_loads", "max", 0),
    ("search", "counter.ast_parses", "max", 0),
]


def start_xvfb(env):
    xvfb = shutil.which("Xvfb")
    if not xvfb:
        return None
    for number in range(91, 99):
        if Path(f"/tmp/.X11-unix/X{number}").exists():
            continue
        proc = subprocess.Popen([xvfb, f":{number}", "-screen", "0", "1280x800x24", "-nolisten", "tcp"],
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(50):
            if Path(f"/tmp/.X11-unix/X{number}").exists():
                env["DISPLAY"] = f":{number}"
                return proc
            if proc.poll() is not None:
                break
            time.sleep(0.1)
        proc.kill()
    return None


def run_document(binary, fixture, env, note="heavy.md"):
    return subprocess.run([binary, str(fixture / "vault"), str(fixture / note), "read", "wheel"],
                          capture_output=True, text=True, env=env, timeout=600)


def check(summary, budgets, failures):
    for label, metric, statistic, maximum in budgets:
        stats = summary.get(label, {}).get(metric)
        if stats is None:
            failures.append(f"{label} {metric}: missing")
            continue
        value = stats[statistic]
        status = "ok" if value <= maximum else "OVER"
        print(f"budget {status} {label} {metric} {statistic}={value:g} limit={maximum:g}")
        if value > maximum:
            failures.append(f"{label} {metric} {statistic}={value:g} > {maximum:g}")


def main():
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    document, search = sys.argv[1:]
    env = dict(os.environ)
    env.pop("ANTHRACITE_PERF_PROFILE", None)
    env.pop("ANTHRACITE_PERF_LOG", None)
    xvfb = None
    with tempfile.TemporaryDirectory(prefix="anthracite-perf-budget-") as root:
        fixture = Path(root)
        subprocess.run([sys.executable, str(ROOT / "tools/performance/gen_fixture.py"), str(fixture)],
                       check=True, stdout=subprocess.DEVNULL)
        try:
            result = run_document(document, fixture, env) if env.get("DISPLAY") else None
            if result is not None and result.returncode != 0:
                # A failing run on a given display is a failure to report, never a reason to
                # quietly move to another display (an empty rc=1 once hid a flaky X open).
                print(f"document_performance failed on DISPLAY={env['DISPLAY']} with rc={result.returncode}")
                print("stdout:", result.stdout[-4000:] or "<empty>", sep="\n")
                print("stderr:", result.stderr[-4000:] or "<empty>", sep="\n")
                if not result.stdout and not result.stderr:
                    print("silent exit: no output at all (platform_open rejection lines are missing)")
                return 1
            if result is None:
                xvfb = start_xvfb(env)
                if xvfb is None:
                    print("SKIP: no X display (DISPLAY unset) and no Xvfb")
                    return SKIP
                result = run_document(document, fixture, env)
            if result.returncode != 0:
                print(result.stdout[-4000:], result.stderr[-4000:], sep="\n")
                print(f"document_performance failed with {result.returncode}")
                return 1
            links_result = run_document(document, fixture, env, "links.md")
            if links_result.returncode != 0:
                print(links_result.stdout[-4000:], links_result.stderr[-4000:], sep="\n")
                print(f"document_performance on links.md failed with {links_result.returncode}")
                return 1
            # Counter budgets need the deterministic sequential search; the
            # parallel search is checked for equality in parallel_search_contracts
            # and here only for leaks.
            sequential = dict(env, ANTHRACITE_PARALLEL_SEARCH="0")
            search_result = subprocess.run([search, str(fixture / "vault"), "not", "5"],
                                           capture_output=True, text=True, env=sequential, timeout=300, check=False)
            parallel = dict(env, ANTHRACITE_PARALLEL_SEARCH="1")
            parallel_result = subprocess.run([search, str(fixture / "vault"), "not", "5"],
                                             capture_output=True, text=True, env=parallel, timeout=300, check=False)
        finally:
            if xvfb is not None:
                xvfb.terminate()
                xvfb.wait(timeout=10)
        if search_result.returncode != 0:
            print(search_result.stdout, search_result.stderr, sep="\n")
            return 1
        doc_log = fixture / "document.log"
        doc_log.write_text(result.stdout)
        search_log = fixture / "search.log"
        search_log.write_text(search_result.stdout)
        failures = []
        check(summarize.summarize(summarize.parse([doc_log])), DOCUMENT_BUDGETS, failures)
        links_log = fixture / "links.log"
        links_log.write_text(links_result.stdout)
        check(summarize.summarize(summarize.parse([links_log])), LINKS_BUDGETS, failures)
        check(summarize.summarize(summarize.parse([search_log])), SEARCH_BUDGETS, failures)
        if "live_delta=0" not in search_result.stdout:
            failures.append("search leaked live allocations: " + search_result.stdout.splitlines()[-1])
        if parallel_result.returncode != 0 or "live_delta=0" not in parallel_result.stdout:
            failures.append("parallel search leaked or failed: " + (parallel_result.stdout.splitlines() or ["no output"])[-1])
        alloc_runs = {line.split("alloc_calls=")[1].split()[0]
                      for line in search_result.stdout.splitlines() if "alloc_calls=" in line}
        if len(alloc_runs) != 1:
            failures.append(f"search allocations differ between identical runs: {sorted(alloc_runs)}")
    for failure in failures:
        print("FAIL", failure)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
