staload "effect/need.sats"
staload "data_font/native/text/native_text_assets.sats"
staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "flag.sats"

(* Initialization shell only. On success the session allocates its own unique
   primary/fallback face IDs from the global registry (FontNativeRun contract). *)
(* The text engine from the asset files the shell read (native_text_assets_needs): an engine
   already on keeps its assets (the answers are dropped). *)
fun font_text_enable(
    f: !Font,
    location: NativeAssetLocation,
    files: Answers(nk_file, NATIVE_ASSET_FILES)
):<1> FontTextEnable
(* A worker thread's session: the same engine with a small width-measure table (font_text_metrics_make_small). *)
fun font_text_enable_worker(
    f: !Font,
    location: NativeAssetLocation,
    files: Answers(nk_file, NATIVE_ASSET_FILES)
):<1> FontTextEnable
(* The same, tracing every metric cache miss (event=metric_miss) when trace is On: the shell
   reads the switch ANTHRACITE_TRACE_METRIC_MISSES once and hands it here. *)
fun font_text_enable_traced(
    f: !Font,
    location: NativeAssetLocation,
    files: Answers(nk_file, NATIVE_ASSET_FILES),
    trace: Toggle
):<1> FontTextEnable
fun font_text_active(f: !Font):<1> bool
fun font_text_width(f: !Font, b: !Buf, length: Nat):<1> FontTextPixels
(* Serialized paragraph base direction: value is 0 (LTR) or 1 (RTL). *)
fun font_text_direction_code(f: !Font, b: !Buf, length: Nat):<1> FontTextResultOf(1)
fun font_text_draw(
    f: !Font,
    r: !Rend,
    b: !Buf,
    length: Nat,
    x: DrawPlace,
    y: DrawPlace,
    color: uint
):<1> FontTextPixels
(* The break flags are indexed by byte: 1 is an EGC boundary, 3 also permits a UAX #14 break, 5 is a mandatory one.
   Refused when length is negative or above WRAP_PREFIX_MAX_SOURCE_BYTES. *)
fun font_text_wrap_metrics{k:int}(f: !Font, b: !Buf, length: int(k)):<1> WrapMetrics(k)
(* Transfer a measured cache plan, or shape once on a miss. Caller owns it. *)
fun font_text_row_plan{l:nat}(f: !Font, b: !Buf, length: int(l)):<1> FontSpanRead
fun font_text_paragraph_analysis{l:nat}(f: !Font, b: !Buf, length: int(l)):<1> NativeAnalysisRead
(* The layout of the row [start, finish) of the paragraph; a range that is no window of it is refused. *)
fun font_text_line_plan(
    f: !Font,
    paragraph: !NativeTextAnalysis,
    start: ParagraphOffset,
    finish: ParagraphOffset
):<1> FontSpanRead
(* Pixel width of a drawn or measured text (or a direction code), at most the result's bound. Inactive and failed
   results are reported (font_report) and read as 0. *)
fun font_text_result_pixels(f: !Font, result: FontTextPixels):<1> [n:nat | n <= SPAN_PX_MAX] int(n)
(* Text is drawn and measured only by the native engine; a Font without a
   text session here is a startup contract violation (no unshaped fallback). *)
fun font_text_inactive(f: !Font):<!wrt> int(0)
