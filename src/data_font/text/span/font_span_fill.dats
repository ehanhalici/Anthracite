#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/text/span/private/font_span_partition.sats"
staload "foundation/work_tally.sats"

fn ot_reason_code(reason: OtErrorReason):<> [k:pos | k <= 9] int(k) =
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

(* The run's advance (an int) becomes a part width here, once: negative or wider than a line may be is
   an overflow. *)
fn placed{n,i:nat | i < n}{a:int}(
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    item: NativeTextItem,
    advance: int(a)
):<!wrt> Option_vt(FontSpanFailure) =
    if advance < 0 then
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

fn installed{n,i:nat | i < n}(
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    item: NativeTextItem,
    run: FontNativeRun
):<1> Option_vt(FontSpanFailure) = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
    val fresh = font_span_runs_put(runs, index, run)
    val extent = font_span_runs_measure(runs, index)
in
    if not(fresh) then
        Some_vt(SpanItems())
    else
        case+ extent.status of
        | FontRunReady() => placed(layout, index, item, extent.xAdvance)
        | FontRunOverflow() => Some_vt(SpanOverflow())
        | FontRunGraph() => Some_vt(SpanOverflow())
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

(* The stage a run was refused at: no face, the cache, an unsupported script, the plan, the text or the run. *)
typedef ShapingFailureCode = [k:pos | k <= 6] int(k)

fn failure_logged(
    f: !Font,
    item: NativeTextItem,
    code: ShapingFailureCode,
    detail: Nat
):<!wrt> void =
    font_report(
        f,
        ReportSpanShaping(code, detail, item.sourceStart, item.sourceEnd, item.script.code)
    )

fn substitution_fault(status: GlyphPassStatus):<> Option_vt(TableFault) =
    case+ status of
    | GlyphPassContextSet() => Some_vt(FaultContextSet())
    | GlyphPassContextRule() => Some_vt(FaultContextRule())
    | GlyphPassContextAction() => Some_vt(FaultContextAction())
    | GlyphPassSequence() => Some_vt(FaultSequence())
    | GlyphPassLigatureTable() => Some_vt(FaultLigatureTable())
    | GlyphPassLigatureOffset() => Some_vt(FaultLigatureOffset())
    | GlyphPassLigatureRule() => Some_vt(FaultLigatureRule())
    | GlyphPassApplied() => None_vt()
    | GlyphPassDomain() => None_vt()
    | GlyphPassReference() => None_vt()
    | GlyphPassCapacity() => None_vt()

fn position_fault(status: GlyphPositionStatus):<> Option_vt(TableFault) =
    case+ status of
    | PositionDevice() => Some_vt(FaultDevice())
    | PositionContextSet() => Some_vt(FaultContextSet())
    | PositionContextRule() => Some_vt(FaultContextRule())
    | PositionContextAction() => Some_vt(FaultContextAction())
    | PositionReady() => None_vt()
    | PositionDomain() => None_vt()
    | PositionReference() => None_vt()
    | PositionCapacity() => None_vt()
    | PositionOverflow() => None_vt()
    | PositionVariation() => None_vt()

(* What the tables of the face did wrong, when that is why the run was refused. *)
fn run_fault(error: NativeShapeError):<> Option_vt(TableFault) =
    case+ error.reason of
    | NativeShapeImage() => Some_vt(FaultShapeImage())
    | NativeShapeFace() => None_vt()
    | NativeShapeNominal() => None_vt()
    | NativeShapeSubstitution() => substitution_fault(error.substitution)
    | NativeShapePositioning() => position_fault(error.position)

fn run_logged(f: !Font, item: NativeTextItem, error: NativeShapeError):<!wrt> void = let
    val () =
        case+ run_fault(error) of
        | ~None_vt() => ()
        | ~Some_vt(fault) => font_report(f, ReportTableFault(fault))
in
    failure_logged(f, item, 6, 0)
end

(* A shaping failure is reported on f with its reason code and its detail (the OpenType reason,
   or the text error's); the shell logs it. *)
fn logged(f: !Font, item: NativeTextItem, result: !FontNativeRead):<!wrt> void =
    case+ result of
    | FontNativeShaped(run) => ()
    | FontNativeNoFace() => failure_logged(f, item, 1, 0)
    | FontNativeCacheError(error) => failure_logged(f, item, 2, ot_reason_code(error.reason))
    | FontNativeUnsupported(script) => failure_logged(f, item, 3, 0)
    | FontNativePlanError(error) => failure_logged(f, item, 4, ot_reason_code(error.reason))
    | FontNativeTextError(error) => failure_logged(f, item, 5, error.detail)
    | FontNativeRunError(error) => run_logged(f, item, error)

fn stored{n,i:nat | i < n}(
    f: !Font,
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    item: NativeTextItem,
    result: FontNativeRead
):<1> Option_vt(FontSpanFailure) = let
    val () = logged(f, item, result)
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
    f: !Font,
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    item: NativeTextItem,
    result: FontNativeRead
):<1> Option_vt(FontSpanFailure) = let
    val () = logged(f, item, result)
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
    f: !Font,
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    item: NativeTextItem,
    result: FontNativeRead,
    pen: FontSpanAdvance
):<1> Option_vt(FontSpanFailure) =
    case+ stored(f, layout, index, item, result) of
    | ~Some_vt(error) => Some_vt(error)
    | ~None_vt() => font_span_tab_place(layout, index, pen)

fn line_end{n,i:nat | i < n}(
    f: !Font,
    layout: !FontSpanLayoutOf(n),
    index: int(i),
    item: NativeTextItem,
    result: FontNativeRead
):<1> Option_vt(FontSpanFailure) =
    case+ stored(f, layout, index, item, result) of
    | ~Some_vt(error) => Some_vt(error)
    | ~None_vt() => let
            val () = font_span_line_end_place(layout, index)
        in
            None_vt()
        end

fn notdef_face(level: BidiLevel):<> FontGlyphFace =
    if font_span_level_odd(level) then
        GlyphFallbackFace()
    else
        GlyphPrimaryFace()

fn notdef_font(level: BidiLevel, options: FontSpanOptions):<> FaceId =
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
    notdef_stored(f, layout, index, item, read)
end

fn placed{n,i:nat | i < n}{a:int}(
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
    | SpanTabCandidate() => let
            val read = font_span_space_shape(f, assets, options)
        in
            tab(f, layout, index, item, read, pen)
        end
    | SpanLineEndCandidate() => let
            val read = font_span_space_shape(f, assets, options)
        in
            line_end(f, layout, index, item, read)
        end
    | SpanPrimaryCandidate() => let
            val read = font_span_shape_on(f, assets, a, c, item, options, GlyphPrimaryFace())
        in
            stored(f, layout, index, item, read)
        end
    | SpanFallbackCandidate() => let
            val read = font_span_shape_on(f, assets, a, c, item, options, GlyphFallbackFace())
        in
            stored(f, layout, index, item, read)
        end
    | SpanSymbolCandidate() => let
            val read = font_span_shape_on(f, assets, a, c, item, options, GlyphSymbolFace())
        in
            stored(f, layout, index, item, read)
        end
    | SpanEmojiCandidate() => let
            val read = font_span_shape_on(f, assets, a, c, item, options, GlyphEmojiFace())
        in
            stored(f, layout, index, item, read)
        end
    | SpanMissingCandidate() => let
            val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
            val () =
                if item.start < scalar_count(text) then
                    font_report(f, ReportSpanCoverage(scalar_value_at(text, item.start)))
                else
                    font_report(f, ReportSpanCoverageNone())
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
