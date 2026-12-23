#include "data_font/opentype/shape/ot_shape_internal.hats"

fn filled{kind:int}{n:nat}{nb,m,f:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableAt(kind, m, f),
    c: &OtShapeContext(kind, m, f),
    s: OtShapeSchedule(kind, n),
    remaining: &OtShapeBudget >> OtShapeBudget
):<1> OtShapeRead(kind) =
    case+ ot_shape_fill{kind}{n}{nb,m,f}(b, t, c, s, remaining) of
    | ~None_vt() => ShapeAccepted(s)
    | ~Some_vt(e) => let
            val () = ot_shape_schedule_dispose(s)
        in
            ShapeRejected(e)
        end

fn measured{kind:int}{nb,m,f:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableAt(kind, m, f),
    c: &OtShapeContext(kind, m, f),
    font: FaceId,
    glyphs: OtGlyphCount
):<1> OtShapeRead(kind) = let
    var remaining: OtShapeBudget = OT_WORK_BUDGET
    val count = ot_shape_measure{kind}{nb,m,f}(b, t, c, remaining)
in
    case+ count.kind of
    | ShapeCountRejected() => ShapeRejected(count.error)
    | ShapeCountReady() =>
        filled(b, t, c, ot_shape_schedule_make(count.count, font, glyphs), remaining)
end

fn reference_rejected{kind:int}{m,f:nat}(
    t: !OtLayoutTableAt(kind, m, f)
):<1> OtShapeRead(kind) = let
    val info = ot_layout_table_info(t)
in
    ShapeRejected(ot_error(OtReference(), info.span))
end

implement ot_shape_schedule_parse_of{kind}{nb,m,f}(b, t, domain, r, masks, font, glyphs) =
    if not(ot_shape_masks_valid(masks)) then
        reference_rejected(t)
    else let
        var c: OtShapeContext(kind, m, f) = ot_shape_context{kind}{nb,m,f}(b, t, domain, r, masks)
    in
        measured{kind}{nb,m,f}(b, t, c, font, glyphs)
    end
