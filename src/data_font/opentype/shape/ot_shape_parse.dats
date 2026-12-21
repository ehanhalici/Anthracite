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
    glyphs: OtGlyphCount
):<1> OtShapeRead(kind) = let
    var remaining: OtShapeBudget = OT_WORK_BUDGET
    val count = ot_shape_measure{kind}{nb,m}(b, t, c, remaining)
in
    case+ count.kind of
    | ShapeCountRejected() => ShapeRejected(count.error)
    | ShapeCountReady() =>
        filled(b, t, c, ot_shape_schedule_make(count.count, font, glyphs), remaining)
end

fn reference_rejected{kind:int}{m:nat}(t: !OtLayoutTableOf(kind, m)):<1> OtShapeRead(kind) = let
    val info = ot_layout_table_info(t)
in
    ShapeRejected(ot_error(OtReference(), info.span))
end

(* The one gate of the plain glyph count of a schedule: outside 1..65535 it is a reference rejection. *)
implement ot_shape_schedule_parse_of{kind}{nb,m}(b, t, domain, r, masks, font, glyphs0) = let
    val glyphs = ot_glyph_domain_of(glyphs0)
in
    if ilt(font, 0) orelse not(ot_shape_masks_valid(masks)) then
        reference_rejected(t)
    else if glyphs < 1 then
        reference_rejected(t)
    else let
        var c: OtShapeContext(kind, m) = ot_shape_context{kind}{nb,m}(b, t, domain, r, masks)
    in
        measured{kind}{nb,m}(b, t, c, font, glyphs)
    end
end
