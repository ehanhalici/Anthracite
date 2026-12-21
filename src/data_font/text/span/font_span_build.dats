#include "data_font/text/span/font_span_internal.hats"
staload "core_runtime/performance.sats"
staload "data_font/text/span/private/font_span_partition.sats"
staload "mem.sats"
staload "foundation/work_tally.sats"
#include "mem_array.hats"
staload "foundation/arith.sats"
#include "foundation/arith_strict.hats"

(* The layout of the items: its part rows are empty until the fill places them, and its order table is a zeroed word per
   part. The direction is the paragraph base level, already known to be 0 or 1. *)
fn laid_out{n:nat | 4 * n <= SZ_MAX}(
    f: !Font,
    assets: !NativeTextAssets,
    a: NativeTextAnalysis,
    contexts: !NativeTextContexts,
    items: NativeTextItemsOf(n),
    faces: arrayptr(FontSpanCandidate, n),
    options: FontSpanOptions,
    direction: FontSpanDirectionOf
):<1> FontSpanRead = let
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
            end else
                case+ font_span_order(assets, layout) of
                | ~None_vt() => FontSpanAccepted(layout)
                | ~Some_vt(error) => let
                        val () = font_span_dispose(layout)
                    in
                        FontSpanRejected(error)
                    end
        end
end

fn base_level{n:nat}(text: !ScalarTextOf(n), bidi: !BidiDocumentOf(n)):<1> BidiLevel =
    if scalar_count(text) = 0 then
        0
    else
        bidi_document_base_at(bidi, 0)

(* The paragraph base direction is read once from the first scalar: 0 or 1 builds the layout, any other level rejects. *)
fn allocated{n:nat | 4 * n <= SZ_MAX}(
    f: !Font,
    assets: !NativeTextAssets,
    a: NativeTextAnalysis,
    contexts: !NativeTextContexts,
    items: NativeTextItemsOf(n),
    faces: arrayptr(FontSpanCandidate, n),
    options: FontSpanOptions
):<1> FontSpanRead = let
    val n = native_text_items_count(items)
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val base = base_level(text, bidi)
in
    if base = 0 then
        laid_out(f, assets, a, contexts, items, faces, options, base)
    else if base = 1 then
        laid_out(f, assets, a, contexts, items, faces, options, base)
    else let
        val () = font_report(f, ReportSpanBaseDirection())
        val () = native_text_items_dispose(items)
        val () = mem_array_free(faces, i2sz(n))
        val () = native_text_analysis_dispose(a)
    in
        FontSpanRejected(SpanParagraph())
    end
end

fn itemized(
    f: !Font,
    assets: !NativeTextAssets,
    a: NativeTextAnalysis,
    contexts: !NativeTextContexts,
    options: FontSpanOptions
):<1> FontSpanRead =
    case+ font_span_items_make(f, assets, a) of
    | ~FontSpanItemsRejected(e) => let
            val () = native_text_analysis_dispose(a)
        in
            FontSpanRejected(SpanItems())
        end
    | ~FontSpanItemsAccepted(items, faces) =>
        allocated(f, assets, a, contexts, items, faces, options)

fn contextual(
    f: !Font,
    assets: !NativeTextAssets,
    a: NativeTextAnalysis,
    options: FontSpanOptions
):<1> FontSpanRead = let
    val contexts = native_text_context_make(assets, a)
    val result = itemized(f, assets, a, contexts, options)
    val () = native_text_context_dispose(contexts)
in
    result
end

fn paragraph(
    f: !Font,
    assets: !NativeTextAssets,
    a: NativeTextAnalysis,
    options: FontSpanOptions
):<1> FontSpanRead = let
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

(* One shaping call of length source bytes begins: the call and its bytes counted, and the calling
   thread's own heap_allocs returned for shape_allocs_since. *)
fn shape_begin{l:int}(f: !Font, length: int(l)):<1> [s:nat] int(s) = let
    val () = performance_note(PERF_SHAPE_CALLS, 1)
    val () = font_count_amount(f, AmountShapedBytes(), length)
in
    performance_here(PERF_HEAP_ALLOCS)
end

(* The heap allocations of one shaping call: the calling thread's own heap_allocs before and after,
   counted on f. *)
fn shape_allocs_since{s:nat}(f: !Font, start: int(s)):<1> void =
    font_count_amount(
        f,
        AmountShapeHeapAllocs(),
        arith_sub(performance_here(PERF_HEAP_ALLOCS), start)
    )

implement font_span_make(f, assets, source, length, options) = let
    val start = shape_begin(f, length)
    val r = (
        case+ native_text_analyze(assets, source, length, AutoLtr()) of
        | ~NativeAnalysisRejected(e) => FontSpanRejected(SpanAnalysis())
        | ~NativeAnalysisAccepted(a) => paragraph(f, assets, a, options)
    ): FontSpanRead
    val () = shape_allocs_since(f, start)
in
    r
end

implement font_span_from_analysis(f, assets, analysis, length, options) = let
    val start = shape_begin(f, length)
    val r = paragraph(f, assets, analysis, options)
    val () = shape_allocs_since(f, start)
in
    r
end
