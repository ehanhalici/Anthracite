#include "data_font/text/span/font_span_internal.hats"
staload "core_runtime/performance.sats"
staload "data_font/text/span/private/font_span_partition.sats"
staload "mem.sats"
#include "mem_array.hats"
staload "foundation/arith.sats"

(* The layout of the items: its part rows are empty until the fill places them, and its order table is a zeroed word per
   part. The direction is the paragraph base level, already known to be 0 or 1. *)
fun laid_out{n:nat | 4 * n <= SZ_MAX}(
    f: !Font,
    assets: !NativeTextAssets,
    a: NativeTextAnalysis,
    contexts: !NativeTextContexts,
    items: NativeTextItemsOf(n),
    faces: arrayptr(FontSpanCandidate, n),
    options: FontSpanOptions,
    direction: FontSpanDirectionOf
): FontSpanRead = let
    val n = native_text_items_count(items)
    val empty: FontSpanPart = @{
        kind = SpanTextPart(),
        start = 0,
        finish = 0,
        sourceStart = 0,
        sourceEnd = 0,
        level = 0,
        width = 0,
        x = 0
    }
    val layout = FontSpanLayout(
        a,
        items,
        font_span_runs_make(n),
        mem_array_make_elt<FontSpanPart>(i2sz(n), empty),
        font_span_word_table(n),
        n,
        0,
        direction
    )
    val+ FontSpanLayout(analysis, parts, runs, rows, order, count, width, base) = layout
in
    case+ font_span_fill(f, assets, analysis, contexts, layout, faces, options) of
    | ~Some_vt(error) => let
            val () = mem_array_free(faces, i2sz(n))
            val () = font_span_dispose(layout)
        in
            FontSpanRejected(error)
        end
    | ~None_vt() => let
            val () = mem_array_free(faces, i2sz(n))
        in
            if not(font_span_total_fits(layout)) then let
                val () = font_span_dispose(layout)
            in
                FontSpanRejected(SpanOverflow())
            end else if font_span_order(assets, layout) then
                FontSpanAccepted(layout)
            else let
                val () = font_span_dispose(layout)
            in
                FontSpanRejected(SpanItems())
            end
        end
end

fun base_level{n:nat}(text: !ScalarTextOf(n), bidi: !BidiDocumentOf(n)): BidiLevel =
    if scalar_count(text) = 0 then
        0
    else
        bidi_document_base_at(bidi, 0)

(* The paragraph base direction is read once from the first scalar: 0 or 1 builds the layout, any other level rejects. *)
fun allocated{n:nat | 4 * n <= SZ_MAX}(
    f: !Font,
    assets: !NativeTextAssets,
    a: NativeTextAnalysis,
    contexts: !NativeTextContexts,
    items: NativeTextItemsOf(n),
    faces: arrayptr(FontSpanCandidate, n),
    options: FontSpanOptions
): FontSpanRead = let
    val n = native_text_items_count(items)
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val base = base_level(text, bidi)
in
    if base = 0 then
        laid_out(f, assets, a, contexts, items, faces, options, base)
    else if base = 1 then
        laid_out(f, assets, a, contexts, items, faces, options, base)
    else let
        val () = println!("event=font_span_make status=rejected reason=base_direction_not_0_or_1")
        val () = native_text_items_dispose(items)
        val () = mem_array_free(faces, i2sz(n))
        val () = native_text_analysis_dispose(a)
    in
        FontSpanRejected(SpanParagraph())
    end
end

fun itemized(
    f: !Font,
    assets: !NativeTextAssets,
    a: NativeTextAnalysis,
    contexts: !NativeTextContexts,
    options: FontSpanOptions
): FontSpanRead =
    case+ font_span_items_make(f, assets, a) of
    | ~FontSpanItemsRejected(e) => let
            val () = native_text_analysis_dispose(a)
        in
            FontSpanRejected(SpanItems())
        end
    | ~FontSpanItemsAccepted(items, faces) =>
        allocated(f, assets, a, contexts, items, faces, options)

fun contextual(
    f: !Font,
    assets: !NativeTextAssets,
    a: NativeTextAnalysis,
    options: FontSpanOptions
): FontSpanRead =
    case+ native_text_context_make(assets, a) of
    | ~NativeContextRejected(e) => let
            val () = native_text_analysis_dispose(a)
        in
            FontSpanRejected(SpanContext())
        end
    | ~NativeContextAccepted(contexts) => let
            val result = itemized(f, assets, a, contexts, options)
            val () = native_text_context_dispose(contexts)
        in
            result
        end

fun paragraph(
    f: !Font,
    assets: !NativeTextAssets,
    a: NativeTextAnalysis,
    options: FontSpanOptions
): FontSpanRead = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val n = scalar_count(text)
    val single =
        if n = 0 then
            true
        else
            ieq(bidi_document_paragraph_end_at(bidi, 0), n)
in
    if single then
        contextual(f, assets, a, options)
    else let
        val () = native_text_analysis_dispose(a)
    in
        FontSpanRejected(SpanParagraph())
    end
end

(* The heap allocations of one shaping call: the calling thread's own heap_allocs before and after. *)
fun shape_allocs_since(start: int): void =
    performance_note(PERF_SHAPE_HEAP_ALLOCS, performance_here(PERF_HEAP_ALLOCS) - start)

implement font_span_make(f, assets, source, length, options) = let
    val () = performance_note(PERF_SHAPE_CALLS, 1)
    val () = performance_note(PERF_SHAPED_BYTES, length)
    val start = performance_here(PERF_HEAP_ALLOCS)
    val r = (
        case+ native_text_analyze(assets, source, length, AutoLtr()) of
        | ~NativeAnalysisRejected(e) => FontSpanRejected(SpanAnalysis())
        | ~NativeAnalysisAccepted(a) => paragraph(f, assets, a, options)
    ): FontSpanRead
    val () = shape_allocs_since(start)
in
    r
end

implement font_span_from_analysis(f, assets, analysis, length, options) = let
    val () = performance_note(PERF_SHAPE_CALLS, 1)
    val () = performance_note(PERF_SHAPED_BYTES, length)
    val start = performance_here(PERF_HEAP_ALLOCS)
    val r = paragraph(f, assets, analysis, options)
    val () = shape_allocs_since(start)
in
    r
end
