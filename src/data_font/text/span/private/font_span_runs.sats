staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/text/span/font_span_types.sats"
staload "core_render/render.sats"

fun font_span_runs_make{n:nat | n <= SZ_MAX}(count: int(n)): FontSpanRunsOf(n)
fun font_span_runs_put{n,i:nat | i < n}(
    runs: !FontSpanRunsOf(n),
    index: int(i),
    run: FontNativeRun
): bool
fun font_span_runs_measure{n,i:nat | i < n}(runs: !FontSpanRunsOf(n), index: int(i)): FontRunExtent
fun font_span_runs_check{n,i:nat | i < n}(
    runs: !FontSpanRunsOf(n),
    index: int(i),
    f: !Font
): FontRunStatus
fun font_span_runs_draw{n,i:nat | i < n}(
    runs: !FontSpanRunsOf(n),
    index: int(i),
    f: !Font,
    r: !Rend,
    x: double,
    y: double,
    color: uint
): FontRunExtent
fun font_span_runs_dispose{n:nat}(runs: FontSpanRunsOf(n)): void
(* Accumulate logical cluster advances, independently of visual bidi order. *)
(* One flag byte and one advance word per source offset 0..length: L+1 <= c (a size) and 4*L+4 <= d. *)
fun font_span_runs_advances{n,i,c,d,L:nat | i < n; L + 1 <= c; c <= SZ_MAX; 4 * L + 4 <= d}(
    runs: !FontSpanRunsOf(n),
    index: int(i),
    flags: !BufN(c),
    advances: !BufN(d),
    length: int(L)
): void
