# Performance tooling

| File | Purpose |
|---|---|
| `gen_fixture.py` | Deterministic synthetic note (`heavy.md`, ~87 KB / ~1300 lines) and 50-note vault. |
| `run_matrix.sh` | read/edit × jump/wheel/page × N fresh processes, plus search; writes JSON summaries. |
| `summarize.py` | Median / nearest-rank p95 / max per frame label for wall time, `cpu_ms`, sub-phases and counters. `--json`, `--compare BASE.json`. |
| `map_c_to_ats.py` | Maps `ANTHRACITE_PERF_PROFILE` samples to C symbols and ATS2 sources. `--tag first|scroll|...` keeps one benchmark phase. |
| `tests/performance/perf_budget.py` | CTest `performance_budgets`: counter budgets (no wall time), Xvfb fallback, skip code 77. |

## Benchmarks

```
document_performance VAULT FILE [read|edit] [jump|wheel|page]
search_performance VAULT QUERY [REPEAT]
```

Scroll scenarios:

- `jump`: 30 positions spread over the whole document, pre-visited once (scrollbar drag).
  Each frame shows an entirely new viewport, so the 128-slot `VisualPlans` cache misses
  by construction.
- `wheel`: the app's 48 px wheel step, 60 frames down then 60 up from mid-document.
  This is what normal reading looks like.
- `page`: one viewport per frame from the top (PageDown).

Frame labels: `first` (one frame, viewport band only), `background` (frames that
drain deferred wrapping at 6 ms CPU each, before the idle frames), `warm_idle`,
`warm_scroll_<scenario>`. Profile tags: `first`, `background`, `idle`, `scroll`, `prewarm`.

Frame lines carry `elapsed_ns` (wall), `cpu_ns` (draw + `rend_flush` submission),
`gpu_wait_ns` (`glFinish`) and `swap_ns`. With VSync on (NVIDIA, the default),
`glFinish` absorbs the VBlank wait, so `elapsed` sits at ~16.6 ms whatever the CPU cost.
Compare `cpu_ms`, or run with `__GL_SYNC_TO_VBLANK=0` / `vblank_mode=0`.

## Profiling

```
ANTHRACITE_PERF_PROFILE=prof.txt build/document_performance VAULT FILE read wheel
python3 tools/performance/map_c_to_ats.py --tag scroll build/document_performance prof.txt
```

The sampler uses a main-thread CPU-time timer (1 kHz, `CLOCK_THREAD_CPUTIME_ID`), so
driver worker threads add no samples. Stacks go up to 64 frames deep and are tagged with
the benchmark phase. Profile a Release build with frame pointers: Debug `-Og` puts
call overhead into ATS prelude wrappers (`atspre_g0int_add_int`, `buf_get`) that the
shipped binary inlines.

```
echo 'add_compile_options(-g -fno-omit-frame-pointer)' > /tmp/fp.cmake
cmake -S . -B /tmp/anth-rel -DCMAKE_BUILD_TYPE=Release -DANTHRACITE_PROFILER=ON -DCMAKE_PROJECT_INCLUDE=/tmp/fp.cmake
cmake --build /tmp/anth-rel --target document_performance search_performance
```

## Threads, arena and caches

| Variable | Effect |
|---|---|
| `ANTHRACITE_WORKERS=n` | Worker count (default: physical cores in the affinity mask and cgroup quota, minus the main thread's). `0` disables the pool. |
| `ANTHRACITE_PARALLEL_WRAP=0` | Background line shaping on the main thread (6 ms budget per frame). |
| `ANTHRACITE_PARALLEL_SEARCH=0` | Sequential vault search. |
| `ANTHRACITE_ARENA=0` | libc allocator instead of the arena. `ANTHRACITE_ARENA_MAX=bytes` caps the reservation. |
| `ANTHRACITE_TAB_CACHE=0` | Do not keep documents of closed tabs. |
| `ANTHRACITE_THREAD_JITTER=1` | Random worker delays (tests). |
| `ANTHRACITE_WORKER_COUNTERS=1` | Per-worker hardware counters (cycles, instructions, cache misses). |

Checks: `ctest -L perf` (`performance_budgets`, `arena_scaling_contracts`,
`pool_scaling_contracts`; the scaling checks skip themselves when the machine is
busy) and, in a `-DANTHRACITE_TSAN=ON` build directory, `ctest -L tsan`.

## A/B and profile comparison

- `ab_compare.py BASE_BIN NEW_BIN FIXTURE_DIR [RUNS] [ROUNDS]`: first-frame phase
  times of two `document_performance` builds, alternating order, median and min
  per round. Build the base separately (`git worktree add --detach … <commit>`,
  copy `fonts/`); run at load average < 2. Both tools always run on the nested
  Xephyr display `:5.0` and ignore the inherited `DISPLAY`.
- `profile_diff.py LIBPROFILER BASE_BIN NEW_BIN FIXTURE_DIR [RUNS] [self|incl]`:
  function-level CPU sample difference using gperftools' `libprofiler.so` (`$ANTHRACITE_LIBPROFILER` in `nix-shell`)
  (no `pprof` needed).
- Counters: `heap_allocs` counts every ATS allocation through the arena hooks
  (`alloc_calls` counts `Buf` only); `shape_heap_allocs` is the part made
  inside shaping calls. Both are budgeted in `tests/performance/perf_budget.py`.
