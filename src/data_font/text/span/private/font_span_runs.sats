staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/text/span/font_span_types.sats"
staload "core_render/render.sats"
fun font_span_runs_make(count: int): FontSpanRuns
fun font_span_runs_put(runs: !FontSpanRuns,index: int,run: FontNativeRun): bool
fun font_span_runs_measure(runs: !FontSpanRuns,index: int): FontRunExtent
fun font_span_runs_check(runs: !FontSpanRuns,index: int,f: !Font): FontRunStatus
fun font_span_runs_draw(runs: !FontSpanRuns,index: int,f: !Font,r: !Rend,x: double,y: double,color: uint): FontRunExtent
fun font_span_runs_dispose(runs: FontSpanRuns): void
(* Accumulate logical cluster advances, independently of visual bidi order. *)
(* One flag byte and one advance word per source offset 0..length: L+1 <= c and 4*L+4 <= d. *)
fun font_span_runs_advances{c,d,L:nat | L+1 <= c; 4*L+4 <= d}(runs: !FontSpanRuns,index: int,flags: !BufN(c),advances: !BufN(d),length: int(L)): void
