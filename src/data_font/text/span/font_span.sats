staload "mem.sats"
staload "foundation/mem_bytes.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/shape/native_shape_types.sats"
staload "core_render/render.sats"

typedef FontSpanOptions = @{
    primary = FaceId,
    fallback = FaceId,
    scale = NativeShapeScale
}

(* One paragraph/line. The caller owns the source and Font. Both measurement
   and rendering consume this same immutable positioned layout. *)
fun font_span_make{l:nat}(
    f: !Font,
    assets: !NativeTextAssets,
    source: !Buf,
    length: int(l),
    options: FontSpanOptions
):<1> FontSpanRead
fun font_span_from_analysis{l:int}(
    f: !Font,
    assets: !NativeTextAssets,
    analysis: NativeTextAnalysis,
    length: int(l),
    options: FontSpanOptions
):<1> FontSpanRead
(* Total advance in 26.6 units, a width (a layout wider than SPAN_WIDTH_MAX is rejected when built). *)
fun font_span_width{n:nat}(layout: !FontSpanLayoutOf(n)):<> FontSpanWidth
(* The whole pixels covering a width in 26.6 units: 0 for 0, else ceil(units / 64). *)
fun font_span_pixels_of{w:nat}(units: int(w)):<> [p:nat | p <= w; 64 * p <= w + 63] int(p)
(* Paragraph base direction: 0 = left-to-right, 1 = right-to-left. *)
fun font_span_direction{n:nat}(layout: !FontSpanLayoutOf(n)):<> [d:int | d >= 0; d <= 1] int(d)
fun font_span_dispose{n:nat}(layout: FontSpanLayoutOf(n)):<1> void
fun font_span_check{n:nat}(f: !Font, layout: !FontSpanLayoutOf(n)):<1> FontRunChecked
(* A checked layout may be drawn as it is: only FontRunReady; the others ask for a new layout. *)
fun font_run_ready(status: FontRunChecked):<> bool
(* Byte-indexed EGC/break flags and logical prefix advances in 26.6 units.
   Interior ligature boundaries are excluded; actual rows are shaped separately. *)
fun font_span_wrap_tables{n,L:nat | L <= 536870910}(
    layout: !FontSpanLayoutOf(n),
    length: int(L)
):<1> WrapTablesOf(L)
(* Refused when length is negative or above WRAP_PREFIX_MAX_SOURCE_BYTES. *)
fun font_span_wrap_metrics{n:nat}{k:int}(
    layout: !FontSpanLayoutOf(n),
    length: int(k)
):<1> WrapMetrics(k)
(* Owned payload capacities plus a conservative allowance for allocation /
   constructor headers. Shared font/Unicode assets are not charged per view. *)
fun font_span_memory_bytes{n:nat}(layout: !FontSpanLayoutOf(n)):<1> MemBytes
