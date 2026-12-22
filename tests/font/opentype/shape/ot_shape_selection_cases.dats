#include "font/opentype/shape/ot_shape_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "data_font/opentype/shape/ot_shape_work.sats"
#include "font/opentype/layout/ot_layout_holder.hats"

fun ot_shape_schedule_parse_t{kind:int}(
    b: !Buf,
    t: !OtLayoutTable(kind, 0),
    domain: OtLayoutDomain(kind),
    request: OtShapeRequest,
    masks: OtShapeMasks,
    font: int,
    glyphs: int
): OtShapeRead(kind) = let
    val () = buf_index_borrow(b)
    val r = ot_shape_schedule_parse(b, t, domain, request, masks, font, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun check_row{sq:nat}(
    s: !OtShapeSchedule(1, sq),
    index: int,
    id: int,
    stage: OtShapeStage,
    mask: uint
): Nat = let
    val n = ot_shape_schedule_count(s)
    val i = airlock_int(index)
in
    if i >= 0 then (
        if i < n then let
            val row = ot_shape_schedule_at(s, i)
            val selected =
                case+ row.selection.kind of
                | GlyphAll() => g0uint_eq_uint(mask, 0u)
                | GlyphMasked() => g0uint_eq_uint(mask, row.selection.mask)
            val correct = ot_shape_stage_equal(stage, row.stage)
        in
            if ieq(row.lookup, id) andalso selected andalso correct then
                0
            else
                1
        end else
            1
    ) else
        1
end

fun schedule(m: !GlyphMetadata, required: int): Nat = let
    val b = shape_test_fixture(required, "0001 0000 0001 0008 0001 0006 0001 0001 0001 0007")
    val [n:int] s = shape_test_schedule(b, m, required)
    val info = ot_shape_schedule_info(s)
    val errors = (
        if ieq(info.count, 4) then
            check_row(s, 0, 0, ShapeComposition(), 0u)
                + check_row(s, 1, 1, ShapeIsolated(), 8u)
                + check_row(s, 2, 1, ShapeInitial(), if ieq(required, 1) then 0u else 1u)
                + check_row(s, 3, 2, ShapeRequiredLigatures(), 0u)
        else
            1
    ): Nat
    val () = ot_shape_schedule_dispose(s)
    and () = buf_free(b)
in
    errors
end

fun shape_layout_failed(): OtLayoutTable(1, 0) = anth_die_box()

fun table(b: !Buf, m: !GlyphMetadata): OtLayoutTable(1, 0) =
    case+ ot_layout_parse(
        b,
        ot_fixture_span(b),
        OtSubstitution(),
        glyph_metadata_capabilities(m)
    ) of
    | ~LayoutRejected(e) => shape_layout_failed()
    | ~LayoutAccepted(t) => t

fun rejected(m: !GlyphMetadata): Nat = let
    val b = shape_test_fixture(WORD16_MAX_VALUE, "0001 0000 0000")
    val t = table(b, m)
    val invalid: OtShapeMasks = @{
        initial = 1u,
        medial = 1u,
        final = 4u,
        isolated = 8u,
        mirror = 16u
    }
    val errors: Nat =
        case+ ot_shape_schedule_parse_t(
            b,
            t,
            OtSubstitution(),
            shape_test_request(),
            invalid,
            3,
            128
        ) of
        | ~ShapeRejected(e) => 0
        | ~ShapeAccepted(s) => let
                val () = ot_shape_schedule_dispose(s)
            in
                1
            end
    val () = ot_layout_dispose(t)
    and () = buf_free(b)
in
    errors
end

implement shape_test_cases() = let
    val b = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(b)
    val errors: Nat = schedule(m, WORD16_MAX_VALUE) + schedule(m, 0) + schedule(m, 1) + rejected(m)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors
end
