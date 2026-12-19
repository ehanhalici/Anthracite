staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/span/font_span.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_context_types.sats"
staload "data_font/native/text/native_text_items_types.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/text/span/private/font_span_partition.sats"

fun font_span_fill{n:nat}(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    layout: !FontSpanLayoutOf(n),
    faces: !arrayptr(FontSpanCandidate, n),
    options: FontSpanOptions
):<1> Option_vt(FontSpanFailure)
(* The visual order of the parts and the total advance; a line the bidi document rejects, or an order that does not
   cover the parts, is a broken itemization (SpanItems). *)
fun font_span_order{n:nat}(
    assets: !NativeTextAssets,
    layout: !FontSpanLayoutOf(n)
):<1> Option_vt(FontSpanFailure)
(* A zeroed table of 4*n bytes (one spare byte when n is 0): one 32-bit word per entry. Its capacity is a size. *)
fun font_span_word_table{n:nat | 4 * n <= SZ_MAX}(
    n: int(n)
):<1> [c:nat | 4 * n <= c; c <= SZ_MAX] BufN(c)
(* Parts are read and written at a row proven below the part count. *)
fun font_span_set_part_at{n,i:nat | i < n}(
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    row: FontSpanPart
):<!wrt> void
(* The same read at an index from outside the layout: one check (the process stops when out of range). *)
fun font_span_part_at{n,i:nat | i < n}(layout: !FontSpanLayoutOf(n), index: int(i)):<> FontSpanPart
(* False when a running sum of the part widths (26.6 units) goes above a width (SPAN_WIDTH_MAX). *)
fun font_span_total_fits{n:nat}(layout: !FontSpanLayoutOf(n)):<> bool
fun font_span_shape(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    c: !NativeTextContexts,
    item: NativeTextItem,
    options: FontSpanOptions
):<1> FontNativeRead
(* The item is shaped on a face its caller already chose (the candidate is not selected again). *)
fun font_span_shape_on(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    c: !NativeTextContexts,
    item: NativeTextItem,
    options: FontSpanOptions,
    face: FontGlyphFace
):<1> FontNativeRead
fun font_span_space_shape(
    f: !Font,
    assets: !NativeTextAssets,
    options: FontSpanOptions
):<1> FontNativeRead
fun font_span_tab_place{n,i:nat | i < n}(
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    pen: FontSpanAdvance
):<!wrt> Option_vt(FontSpanFailure)
fun font_span_line_end_place{n,i:nat | i < n}(
    layout: !FontSpanLayoutOf(n),
    index: int(i)
):<!wrt> void
(* A bidi level is odd (right-to-left) when its low bit is set: the same for every int, negative ones included. *)
fun font_span_level_odd(level: int):<> bool
