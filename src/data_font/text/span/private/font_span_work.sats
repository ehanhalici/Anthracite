staload "mem.sats"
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
): Option_vt(FontSpanFailure)
fun font_span_order{n:nat}(assets: !NativeTextAssets, layout: !FontSpanLayoutOf(n)): bool
(* Parts are read and written at a row proven below the part count. *)
fun font_span_set_part_at{n,i:nat | i < n}(
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    row: FontSpanPart
): void
(* The same read at an index from outside the layout: one check (the process stops when out of range). *)
fun font_span_part_at{n,i:nat | i < n}(layout: !FontSpanLayoutOf(n), index: int(i)): FontSpanPart
fun font_span_total{n:nat}(layout: !FontSpanLayoutOf(n)): Option_vt(int)
fun font_span_shape(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    c: !NativeTextContexts,
    item: NativeTextItem,
    options: FontSpanOptions
): FontNativeRead
(* The item is shaped on a face its caller already chose (the candidate is not selected again). *)
fun font_span_shape_on(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    c: !NativeTextContexts,
    item: NativeTextItem,
    options: FontSpanOptions,
    face: FontGlyphFace
): FontNativeRead
fun font_span_space_shape(
    f: !Font,
    assets: !NativeTextAssets,
    options: FontSpanOptions
): FontNativeRead
fun font_span_tab_place{n,i:nat | i < n}(
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    pen: llint
): Option_vt(FontSpanFailure)
fun font_span_line_end_place{n,i:nat | i < n}(layout: !FontSpanLayoutOf(n), index: int(i)): void
