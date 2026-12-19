#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/text/span/private/font_span_partition.sats"

fn ot_reason_code(reason: OtErrorReason):<> int =
    case+ reason of
    | OtBounds() => 1
    | OtFormat() => 2
    | OtGlyphDomain() => 3
    | OtOrder() => 4
    | OtCoverageIndex() => 5
    | OtPadding() => 6
    | OtReference() => 7
    | OtUnsupported() => 8
    | OtCapacity() => 9

implement font_run_ready(status) =
    case+ status of
    | FontRunReady() => true
    | FontRunFace() => false
    | FontRunScale() => false
    | FontRunOverflow() => false
    | FontRunRaster() => false
    | FontRunGraph() => false

fn skip_part(item: NativeTextItem):<> FontSpanPart =
    @{
        kind = SpanSkipPart(),
        start = item.start,
        finish = item.finish,
        sourceStart = item.sourceStart,
        sourceEnd = item.sourceEnd,
        level = item.level,
        width = 0,
        x = 0
    }

fn installed{n,i:nat | i < n}(
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    item: NativeTextItem,
    run: FontNativeRun
):<1> Option_vt(FontSpanFailure) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
    val fresh = font_span_runs_put(runs, index, run)
    val extent = font_span_runs_measure(runs, index)
    (* The run's advance is parsed here, once, into a part width: negative or wider than a line may be is an
       overflow. *)
    val advance = airlock_int(extent.xAdvance)
in
    if not(fresh) then
        Some_vt(SpanItems())
    else if not(font_run_ready(extent.status)) then
        Some_vt(SpanOverflow())
    else if advance < 0 then
        Some_vt(SpanOverflow())
    else if advance > SPAN_WIDTH_MAX_VALUE then
        Some_vt(SpanOverflow())
    else let
        val row: FontSpanPart = @{
            kind = SpanTextPart(),
            start = item.start,
            finish = item.finish,
            sourceStart = item.sourceStart,
            sourceEnd = item.sourceEnd,
            level = item.level,
            width = advance,
            x = 0
        }
        val () = font_span_set_part_at(layout, index, row)
    in
        None_vt()
    end
end

fn skipped{n,i:nat | i < n}(
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    item: NativeTextItem,
    reason: FontSpanFailure
):<!wrt> Option_vt(FontSpanFailure) = let
    val () = font_span_set_part_at(layout, index, skip_part(item))
in
    Some_vt(reason)
end

fn failure_logged(item: NativeTextItem, code: int, detail: int):<1> void =
    println!(
        "event=native_span_shaping reason_code=",
        code,
        " detail=",
        detail,
        " source_start=",
        item.sourceStart,
        " source_end=",
        item.sourceEnd,
        " script=",
        item.script.code
    )

(* A shaping failure is logged with its reason code and its detail (the OpenType reason, or the text error's). *)
fn logged{n,i:nat | i < n}(
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    item: NativeTextItem,
    result: !FontNativeRead
):<1> void =
    case+ result of
    | FontNativeShaped(run) => ()
    | FontNativeNoFace() => failure_logged(item, 1, 0)
    | FontNativeCacheError(error) => failure_logged(item, 2, ot_reason_code(error.reason))
    | FontNativeUnsupported(script) => failure_logged(item, 3, 0)
    | FontNativePlanError(error) => failure_logged(item, 4, ot_reason_code(error.reason))
    | FontNativeTextError(error) => failure_logged(item, 5, error.detail)
    | FontNativeRunError(error) => failure_logged(item, 6, 0)

fn stored{n,i:nat | i < n}(
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    item: NativeTextItem,
    result: FontNativeRead
):<1> Option_vt(FontSpanFailure) = let
    val () = logged(layout, index, item, result)
in
    case+ result of
    | ~FontNativeShaped(run) => installed(layout, index, item, run)
    | ~FontNativeNoFace() => Some_vt(SpanShaping())
    | ~FontNativeCacheError(e) => Some_vt(SpanShaping())
    | ~FontNativePlanError(e) => Some_vt(SpanShaping())
    | ~FontNativeTextError(e) => Some_vt(SpanShaping())
    | ~FontNativeRunError(e) => Some_vt(SpanShaping())
    | ~FontNativeUnsupported(s) => skipped(layout, index, item, SpanUnsupported())
end

fn notdef_stored{n,i:nat | i < n}(
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    item: NativeTextItem,
    result: FontNativeRead
):<1> Option_vt(FontSpanFailure) = let
    val () = logged(layout, index, item, result)
in
    case+ result of
    | ~FontNativeShaped(run) => installed(layout, index, item, run)
    | ~FontNativeNoFace() => skipped(layout, index, item, SpanMissing())
    | ~FontNativeCacheError(e) => skipped(layout, index, item, SpanMissing())
    | ~FontNativePlanError(e) => skipped(layout, index, item, SpanMissing())
    | ~FontNativeTextError(e) => skipped(layout, index, item, SpanMissing())
    | ~FontNativeRunError(e) => skipped(layout, index, item, SpanMissing())
    | ~FontNativeUnsupported(s) => skipped(layout, index, item, SpanUnsupported())
end

fn tab{n,i:nat | i < n}(
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    item: NativeTextItem,
    result: FontNativeRead,
    pen: FontSpanAdvance
):<1> Option_vt(FontSpanFailure) =
    case+ stored(layout, index, item, result) of
    | ~Some_vt(error) => Some_vt(error)
    | ~None_vt() => font_span_tab_place(layout, index, pen)

fn line_end{n,i:nat | i < n}(
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    item: NativeTextItem,
    result: FontNativeRead
):<1> Option_vt(FontSpanFailure) =
    case+ stored(layout, index, item, result) of
    | ~Some_vt(error) => Some_vt(error)
    | ~None_vt() => let
            val () = font_span_line_end_place(layout, index)
        in
            None_vt()
        end

fn notdef_face(level: int):<> FontGlyphFace =
    if font_span_level_odd(level) then
        GlyphFallbackFace()
    else
        GlyphPrimaryFace()

fn notdef_font(level: int, options: FontSpanOptions):<> int =
    if font_span_level_odd(level) then
        options.fallback
    else
        options.primary

fn notdef{n,i:nat | i < n}(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    c: !NativeTextContexts,
    layout: !FontSpanLayoutOf(n),
    options: FontSpanOptions,
    index: int(i),
    item: NativeTextItem
):<1> Option_vt(FontSpanFailure) = let
    val masks: OtShapeMasks = @{initial = 1u, medial = 2u, final = 4u, isolated = 8u, mirror = 16u}
    val face = notdef_face(item.level)
    val id = notdef_font(item.level, options)
    val read = font_shape_native_item(
        f,
        assets,
        a,
        c,
        item,
        face,
        id,
        ShapeDefaultLanguage(),
        masks,
        options.scale
    )
in
    notdef_stored(layout, index, item, read)
end

fn placed{n,i:nat | i < n}(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    c: !NativeTextContexts,
    layout: !FontSpanLayoutOf(n),
    options: FontSpanOptions,
    index: int(i),
    item: NativeTextItem,
    face: FontSpanCandidate,
    pen: FontSpanAdvance
):<1> Option_vt(FontSpanFailure) =
    case+ face of
    | SpanTabCandidate() => tab(layout, index, item, font_span_space_shape(f, assets, options), pen)
    | SpanLineEndCandidate() =>
        line_end(layout, index, item, font_span_space_shape(f, assets, options))
    | SpanPrimaryCandidate() => stored(
            layout,
            index,
            item,
            font_span_shape_on(f, assets, a, c, item, options, GlyphPrimaryFace())
        )
    | SpanFallbackCandidate() => stored(
            layout,
            index,
            item,
            font_span_shape_on(f, assets, a, c, item, options, GlyphFallbackFace())
        )
    | SpanSymbolCandidate() => stored(
            layout,
            index,
            item,
            font_span_shape_on(f, assets, a, c, item, options, GlyphSymbolFace())
        )
    | SpanEmojiCandidate() => stored(
            layout,
            index,
            item,
            font_span_shape_on(f, assets, a, c, item, options, GlyphEmojiFace())
        )
    | SpanMissingCandidate() => let
            val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
            val () =
                if item.start < scalar_count(text) then
                    println!(
                        "event=native_span_coverage first_scalar=",
                        scalar_value_at(text, item.start)
                    )
                else
                    println!("event=native_span_coverage first_scalar=none")
        in
            notdef(f, assets, a, c, layout, options, index, item)
        end

(* What a part's failure does to the walk: a missing or unsupported face skips the part, any other failure ends
   the walk with it. *)
datatype SpanPartOutcome =
      SpanPartSkipped
    | SpanPartEnds

fn part_outcome(error: FontSpanFailure):<> SpanPartOutcome =
    case+ error of
    | SpanAnalysis() => SpanPartEnds()
    | SpanItems() => SpanPartEnds()
    | SpanContext() => SpanPartEnds()
    | SpanShaping() => SpanPartEnds()
    | SpanCapacity() => SpanPartEnds()
    | SpanOverflow() => SpanPartEnds()
    | SpanParagraph() => SpanPartEnds()
    | SpanMissing() => SpanPartSkipped()
    | SpanUnsupported() => SpanPartSkipped()

fun walk{m,n,i:nat | i + m <= n; n <= SZ_MAX} .<m>. (
    left: int(m),
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    c: !NativeTextContexts,
    layout: !FontSpanLayoutOf(n),
    faces: !arrayptr(FontSpanCandidate, n),
    options: FontSpanOptions,
    index: int(i),
    pen: FontSpanAdvance
):<1> Option_vt(FontSpanFailure) =
    if left = 0 then
        None_vt()
    else let
        val+ FontSpanLayout(analysis, items, runs, rows, order, count, width, direction) = layout
        val item = native_text_items_at(items, index)
        val face = arrayptr_get_at<FontSpanCandidate>(faces, i2sz(index))
    in
        case+ placed(f, assets, a, c, layout, options, index, item, face, pen) of
        | ~Some_vt(error) => (
                case+ part_outcome(error) of
                | SpanPartSkipped() =>
                    walk(left - 1, f, assets, a, c, layout, faces, options, index + 1, pen)
                | SpanPartEnds() => Some_vt(error)
            )
        | ~None_vt() => let
                val part = font_span_part_at(layout, index)
                (* The running total of the advances: a line wider than a width is an overflow. *)
                val next = pen + part.width
            in
                if next > SPAN_WIDTH_MAX_VALUE then
                    Some_vt(SpanOverflow())
                else
                    walk(left - 1, f, assets, a, c, layout, faces, options, index + 1, next)
            end
    end

implement font_span_fill(f, assets, a, c, layout, faces, options) = let
    val+ FontSpanLayout(analysis, items, runs, rows, order, n, width, direction) = layout
in
    walk(n, f, assets, a, c, layout, faces, options, 0, 0)
end
