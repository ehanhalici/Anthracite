# ATS Memory Buffer Invariant: Addressing & Structure Definition

## 1. 32-bit Word Addressing
When using 32-bit word operations on `Buf` in Anthracite:
- `buf_get32(b, i)` and `buf_set32(b, i, v)` accept **word indices** ($i$ maps to byte offset $4 \times i$), NOT byte offsets.
- Byte-level operations (`buf_get`, `buf_set`, `buf_len`, `buf_ensure`, `buf_set_len`) use byte counts.
- For structures with $K$ 32-bit words per element (e.g., $K=4$ words = 16 bytes):
  - Element $N$ starts at word index `imul(N, K)`.
  - Field $F$ ($0 \le F < K$) is accessed at word index `iadd(imul(N, K), F)`.
  - Never pass `imul(N, 16)` or `iadd(len, 4)` to `buf_get32`/`buf_set32`.

## 2. No Magic Numbers for Buffer-Backed Records
- NEVER hardcode byte sizes (such as `16`), word strides (such as `4`), or raw field indices directly in procedural code.
- Declare named constants using `macdef` for dynamic expressions. Representation
  constants also needed in static constraints may use `#define`, as in
  `src/foundation/units.hats`:
  - `macdef BYTES_PER_WORD = 4`
  - `macdef SIZEOF_<STRUCT> = <bytes>`
  - `macdef <STRUCT>_WORDS = <word_count>`
  - `macdef <STRUCT>_FLD_<NAME> = <offset>`
- Provide self-descriptive helper functions (`*_is_empty`, `*_count`, `*_base_word`) rather than repeating ad-hoc offset calculations.
- Derive record byte sizes from word counts. Keep imported constants and code
  generation bindings synchronized when moving a storage module.

## 3. Temporary boxed results without GC
- Every executable is built with `ATS_MEMALLOC_USER`: all ATS allocations go
  through the ATS2 arena in `src/core_runtime/kernel/arena.dats` (`ANTHRACITE_ARENA=0` falls
  back to libc). The kernel reads no environment: `src/main.dats` reads `ANTHRACITE_ARENA`,
  `_ARENA_MAX` and `_ARENA_NO_PREFAULT` through Ingress (`core_runtime/arena_config.sats`) and
  hands them to `arena_configure` right after `ingress_open`, before the first ATS allocation;
  nothing may allocate before that call (the arena would open with its defaults and the
  configuration is refused, logged `reason=already_started`). Executables that do not run
  `main.dats` (tests, tools) open the arena with its defaults. The aim is to cut trips to the operating system and fragmentation
  (per-thread arena, 2 MiB segments, size classes); the arena raises memory use and
  that cost is accepted (CPU first, rule 9 in `threading_and_memory_layout.md`). Payload-bearing nonlinear `datatype`/`Option` constructors
  can allocate boxes without automatic release.
- Never free ATS-allocated memory with libc `free`, and never let ATS free
  memory from libc `malloc`: object libraries must use the same allocator flag
  as the executables (`cmake/ATSGenerated.cmake` rewrites it for both).
- Prefer flat temporary records or consumed `Option_vt` results; borrow indexed
  `!option_vt(T,b)` when a result is inspected repeatedly, then dispose it once.
- `mem_live` tracks buffer payload and typed arrays, not every ATS constructor or GPU
  allocation. It is the calling thread's own live bytes: a Buf or a typed array is
  charged to the thread that allocated it, whichever thread frees it (arena owner tag),
  so worker caches never appear as main-thread leaks.
- Typed arrays (`arrayptr`) are made, grown and released only through the `mem` face:
  `mem_array_make_elt`, `mem_array_make_range`, `mem_array_make_list_vt`,
  `mem_array_ptr_alloc`, `mem_array_grow`, `mem_array_free`, `mem_array_ptr_free`
  (`src/mem.sats`; include `src/mem_array.hats` in the unit that uses them). Never call
  the prelude's `arrayptr_make_*`, `arrayptr_free`, `array_ptr_alloc` or `array_ptr_free`
  directly: those bytes would be missing from `mem_live`. A release takes the count at
  the array's own static size, so an owner record keeps that count (`int(n)` beside the
  `arrayptr(T, l, n)`).
- Every Buf capacity and length is a size (`Sz`, at most `SZ_MAX` = 2^30 - 1); the
  results of `buf_cap`, `buf_len`, `bufn_capacity`, `bufn_len` and `bufn_reserve` state
  it. A request past `SZ_MAX` (Buf or typed array) is refused in one place in
  `src/mem.dats` (`event=mem_capacity status=failed`, then the process stops like an
  out-of-memory arena); do not add a second size check for it.
  Keep LeakSanitizer findings distinct from balanced tracked-buffer tests (BUG-032).

## 4. Boundary Airlock & Recursion Fuel Discipline
- There is no recursion fuel: every recursion carries a real decreasing metric.
  Size caps and hostile-input work budgets are named constants with a stated reason
  (e.g. `GLYPH_WORK_BUDGET`, `DRAIN_BLOCK_LIMIT`) and their exhaustion is an explicit
  rejection. Natural loop counts and per-frame batch caps (such as
  `EVENT_DRAIN_BATCH_LIMIT`) terminate normally on `left = 0`.
- The aborting airlocks left are `airlock_pos` and `airlock_i32`; guard their
  preconditions before crossing. `airlock_nat` and the run-time index checks
  (`airlock_below`, `airlock_word`, `airlock_span`) are gone and the gate rejects
  their names (ATS016, ATS018): carry the index in the type, or parse an outside
  value once with an `Option`-returning parser (`nat_ix`, `text_ix`).
- Recoverable layout/text-shaping rejections (`FontSpanRejected`,
  `NativeAnalysisRejected`) must never call `anth_die_*`; dispose linear inputs
  and degrade safely.
