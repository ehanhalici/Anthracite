# Performance tooling

| File | Purpose |
|---|---|
| `gen_fixture.py` | Deterministic synthetic note (`heavy.md`, ~87 KB / ~1300 lines) and 50-note vault. |
| `run_matrix.sh` | read/edit × jump/wheel/page × N fresh processes, plus search; writes JSON summaries. |
| `summarize.py` | Median / nearest-rank p95 / max per frame label for wall time, `cpu_ms`, sub-phases and counters. `--json`, `--compare BASE.json`. |
| `map_c_to_ats.py` | Maps `ANTHRACITE_PERF_PROFILE` samples to C symbols and ATS2 sources. `--tag first|scroll|...` keeps one benchmark phase. |
| `proc_cpu.py` | CPU of running apps per process and thread, read from `/proc` only (Electron process tree, Xorg, compositor). `--free` records while the user scrolls by hand and splits the result by focused app and wheel/drag; `--self-test` checks it against a known load. |
| `xt_input.py` | Paced wheel and scrollbar-thumb drag through XTEST (never keys); stops when the mouse is moved or another window is under it. |
| `live_matrix.py` | Same input on isolated Anthracite builds and Obsidian, on copies of a vault; medians, ranges, frames and CPU ms per frame. |
| `tests/performance/perf_budget.py` | CTest `performance_budgets`: counter budgets (no wall time), Xvfb fallback, skip code 77. `--drawing` (a program that draws with the processor): instructions and bytes held per frame, no display. |

## Benchmarks

```
document_performance VAULT FILE [read|edit] [jump|wheel|page|type|caret]
search_performance VAULT QUERY [REPEAT]
```

Scroll scenarios:

- `jump`: 30 positions spread over the whole document, pre-visited once (scrollbar drag).
  Each frame shows an entirely new viewport; the rows of the note fit the 4096 slots of
  `VisualPlans`, so after the first visit their plans are kept.
- `wheel`: the app's 48 px wheel step, 60 frames down then 60 up from mid-document.
  This is what normal reading looks like.
- `page`: one viewport per frame from the top (PageDown).
- `type`, `caret` (edit view): one inserted character, or one caret move down, per frame in the
  middle of the document; frames `type_edit` / `caret_move`, then `type_drain` and `type_idle`.

Frame labels: `first` (one frame, viewport band only), `background` (frames that
drain deferred wrapping, each given the default work quota, before the idle frames), `warm_idle`,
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

## Live measurement (real applications)

Headless counters and samples do not show what the user sees: the GPU driver's own
threads, the sidebar and chrome, the real window size and the real frame rate.
Order of work:

1. `proc_cpu.py --free --out build/perf-live/hand.json` while the user scrolls
   both applications by hand. Nothing is injected. This is the reference.
2. `live_matrix.py` with the same window size, note and notch rate. It must come
   within about 3 CPU points of step 1 before its results are used.
3. A/B variants as extra `--anth NAME=BINARY,ENV=VALUE` entries; judge a change by
   the CPU difference, never by sampler shares. Run one variant twice (A/A) to get
   the noise floor.

```
python3 tools/performance/live_matrix.py --vault VAULT --note 'dir/note.md' \
  --work /some/new/dir --out build/perf-live/base.json \
  --anth now=build/anthracite --obsidian --size 2560x1400 --i3
```

For a profile of every thread (driver threads included) use `perf` (nixpkgs
`perf`). With `kernel.perf_event_paranoid=2` call chains need `--user-callchains`,
else `perf_event_open` fails with EACCES; kernel time is then visible only as the
user/system split of `proc_cpu.py`. Use `dwarf` chains where libraries lack frame
pointers.

```
perf record -e task-clock:u --call-graph=dwarf --user-callchains -F 999 -p PID -o out.data -- sleep 20
perf report -i out.data --no-children --sort comm,dso -g none
```

Rules: 100% is one core. A change that lowers CPU by drawing fewer frames is not a
gain (compare `frames` and `frame_gap_p95_ms`). Xephyr renders with llvmpipe, so
its CPU numbers say nothing about the GPU driver; use `:5.0` only to check the
harness. A run on the real display needs the user's agreement for that run.

## Threads, arena and caches

| Variable | Effect |
|---|---|
| `ANTHRACITE_WORKERS=n` | Worker count (default: physical cores in the affinity mask and cgroup quota, minus the main thread's, at most 4). `0` disables the pool. |
| `ANTHRACITE_PARALLEL_WRAP=0` | Background line shaping on the main thread (6 ms budget per frame). |
| `ANTHRACITE_PARALLEL_SEARCH=1` | Vault search on the workers. The default is sequential, unless `search_threads` in the settings is above 1; `0` keeps it sequential. |
| `ANTHRACITE_ARENA=0` | libc allocator instead of the arena. `ANTHRACITE_ARENA_MAX=bytes` caps the reservation (100 MiB to 64 GiB); `ANTHRACITE_ARENA_NO_PREFAULT=1` skips the background prefault. Read by the app's `main` only (rejected values are logged); test drivers use the defaults. |
| `ANTHRACITE_TAB_CACHE=0` | Do not keep documents of closed tabs. |
| `ANTHRACITE_THREAD_JITTER=1` | Random worker delays (tests). |
| `ANTHRACITE_WORKER_COUNTERS=1` | Per-worker hardware counters (cycles, instructions, cache misses). |

Checks: `ctest -L perf` (`performance_budgets`, `arena_scaling_contracts`,
`pool_scaling_contracts`; the scaling checks skip themselves when the machine is
busy) and, in a `-DANTHRACITE_TSAN=ON` build directory, `ctest -L tsan`.

## A/B and profile comparison

- `ab_compare.py BASE_BIN NEW_BIN FIXTURE_DIR [RUNS] [ROUNDS]`: first-frame phase
  times of two `document_performance` builds, alternating order, median and min
  per round. Build the base separately (`git worktree add --detach … <commit>`;
  a base older than the vendored IBM Plex Mono faces needs `fonts/` copied); run at load average < 2. Both tools always run on the nested
  Xephyr display `:5.0` and ignore the inherited `DISPLAY`. `first_frame_cpu` (the
  harness's own first-frame time) and `rend_flush` are compared in every build; the pure
  core's phases (`font_glyph`, `visual_prepare`, `visual_paint`, `doc_layout`,
  `ast_reparse`) only in Debug builds configured with `-DANTHRACITE_PHASE_PROBE=ON`
  (elsewhere they print `calls=0` and are skipped).
- `profile_diff.py LIBPROFILER BASE_BIN NEW_BIN FIXTURE_DIR [RUNS] [self|incl]`:
  function-level CPU sample difference using gperftools' `libprofiler.so` (`$ANTHRACITE_LIBPROFILER` in `nix-shell`)
  (no `pprof` needed).
- Counters: `heap_allocs` counts every ATS allocation through the arena hooks
  (`alloc_calls` counts `Buf` only). Both are budgeted in `tests/performance/perf_budget.py`.
  `shape_heap_allocs`, the part made inside shaping calls, is counted only in Debug builds
  configured with `-DANTHRACITE_PHASE_PROBE=ON`; elsewhere it prints 0 and has no budget.
