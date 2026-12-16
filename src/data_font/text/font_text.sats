staload "effect/need.sats"
staload "data_font/native/text/native_text_assets.sats"
staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "core_render/render.sats"

(* Initialization shell only. On success the session allocates its own unique
   primary/fallback face IDs from the global registry (FontNativeRun contract). *)
(* The text engine from the asset files the shell read (native_text_assets_needs): an engine
   already on keeps its assets (the answers are dropped). *)
fun font_text_enable(
    f: !Font,
    location: NativeAssetLocation,
    files: Answers(nk_file, NATIVE_ASSET_FILES)
): FontTextEnable
(* A worker thread's session: the same engine with a small width-measure table (font_text_metrics_make_small). *)
fun font_text_enable_worker(
    f: !Font,
    location: NativeAssetLocation,
    files: Answers(nk_file, NATIVE_ASSET_FILES)
): FontTextEnable
(* The same, tracing every metric cache miss (event=metric_miss) when trace is true: the shell
   reads the switch ANTHRACITE_TRACE_METRIC_MISSES once and hands it here. *)
fun font_text_enable_traced(
    f: !Font,
    location: NativeAssetLocation,
    files: Answers(nk_file, NATIVE_ASSET_FILES),
    trace: bool
): FontTextEnable
fun font_text_active(f: !Font): bool
fun font_text_width(f: !Font, b: !Buf, length: int): FontTextPixels
(* Serialized paragraph base direction: value is 0 (LTR) or 1 (RTL). *)
fun font_text_direction_code(f: !Font, b: !Buf, length: int): FontTextResultOf(1)
fun font_text_draw(
    f: !Font,
    r: !Rend,
    b: !Buf,
    length: int,
    x: int,
    y: int,
    color: uint
): FontTextPixels
(* Byte-indexed flags: 1 is an EGC boundary, 3 also permits a UAX #14 break. *)
fun font_text_boundaries(f: !Font, b: !Buf, length: int): Buf
(* Refused when length is negative or above WRAP_PREFIX_MAX_SOURCE_BYTES. *)
fun font_text_wrap_metrics{k:int}(f: !Font, b: !Buf, length: int(k)): WrapMetrics(k)
(* Transfer a measured cache plan, or shape once on a miss. Caller owns it. *)
fun font_text_row_plan(f: !Font, b: !Buf, length: int): FontSpanRead
fun font_text_paragraph_analysis(f: !Font, b: !Buf, length: int): NativeAnalysisRead
fun font_text_line_plan(
    f: !Font,
    paragraph: !NativeTextAnalysis,
    start: int,
    finish: int
): FontSpanRead
(* Pixel width of a drawn or measured text (or a direction code), at most the result's bound. Inactive and failed
   results are logged and read as 0. *)
fun font_text_result_pixels(result: FontTextPixels): [n:nat | n <= SPAN_PX_MAX] int(n)
(* Text is drawn and measured only by the native engine; a Font without a
   text session here is a startup contract violation (no unshaped fallback). *)
fun font_text_inactive(): int(0)
