#include "data_font/opentype/shape/ot_shape_internal.hats"

fn filled{kind:int}{n:nat}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableOf(kind, m),
    c: &OtShapeContext(kind, m),
    s: OtShapeSchedule(kind, n),
    remaining: &OtShapeBudget >> OtShapeBudget
):<1> OtShapeRead(kind) =
    case+ ot_shape_fill{kind}{n}{nb,m}(b, t, c, s, remaining) of
    | ~None_vt() => ShapeAccepted(s)
    | ~Some_vt(e) => let
            val () = ot_shape_schedule_dispose(s)
        in
            ShapeRejected(e)
        end

fn measured{kind:int}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableOf(kind, m),
    c: &OtShapeContext(kind, m),
    font: int,
    glyphs: int
):<1> OtShapeRead(kind) = let
    var remaining: OtShapeBudget = OT_WORK_BUDGET
    val count = ot_shape_measure{kind}{nb,m}(b, t, c, remaining)
in
    case+ count.kind of
    | ShapeCountRejected() => ShapeRejected(count.error)
    | ShapeCountReady() =>
        filled(b, t, c, ot_shape_schedule_make(count.count, font, glyphs), remaining)
end

implement ot_shape_schedule_parse_of{kind}{nb,m}(b, t, domain, r, masks, font, glyphs) =
    if ilt(font, 0)
        orelse not(ot_glyph_domain_valid(glyphs))
        orelse not(ot_shape_masks_valid(masks))
    then let
        val info = ot_layout_table_info(t)
    in
        ShapeRejected(ot_error(OtReference(), info.span))
    end else let
        var c: OtShapeContext(kind, m) = ot_shape_context{kind}{nb,m}(b, t, domain, r, masks)
    in
        measured{kind}{nb,m}(b, t, c, font, glyphs)
    end
