#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fun tabled{nb,m,k,sq:nat | k <= m; m <= nb}(
    b: !BufN(nb),
    sub: &NativeSubstitutionOf(m) >> NativeSubstitutionOf(m),
    s: !OtShapeSchedule(1, sq),
    md: !GlyphMetadataOf(k),
    run: GlyphRun(1)
): GlyphSubstitutionStageResult =
    case+ sub of
    | NativeSubMissing() => SubStageResult(run, GlyphPassReference(), 0, 0)
    | @NativeSubTables(table, g, slot) => let
            val r = glyph_substitution_schedule_slot_bound(b, g, s, md, run, slot)
            prval () = fold@(sub)
        in
            r
        end

implement native_shape_substitute(b, md, sub, plan, run) = let
    val+ NativeShapePlan(selected, positions, info) = plan
in
    case+ selected of
    | NativeSubNoPlan() => SubStageResult(run, GlyphPassApplied(), 0, 0)
    | NativeSubPlan(s) => tabled(b, sub, s, md, run)
end

implement native_shape_position(b, md, pos, plan, p) = let
    val+ NativeShapePlan(selected, positions, info) = plan
in
    case+ positions of
    | NativePosNoPlan() => PositionStageResult(p, PositionReady(), 0, 0)
    | NativePosPlan(s) => (
            case+ pos of
            | NativePosMissing() => PositionStageResult(p, PositionReference(), 0, 0)
            | NativePosTables(table, g) => glyph_position_schedule_apply_bound(
                    b,
                    g,
                    s,
                    md,
                    p,
                    native_shape_direction(info.request)
                )
        )
end

implement native_shape_direction(r) =
    case+ r.direction of
    | ShapeLTR() => PositionLTR()
    | ShapeRTL() => PositionRTL()

implement native_shape_error(reason) =
    @{
        reason = reason,
        edit = GlyphUnchanged(),
        substitution = GlyphPassApplied(),
        position = PositionReady()
    }

implement native_shape_profile_equal(a, b) =
    case+ a of
    | ShapeCommonHorizontal() => (
            case+ b of
            | ShapeCommonHorizontal() => true
            | ShapeArabicHorizontal() => false
        )
    | ShapeArabicHorizontal() => (
            case+ b of
            | ShapeCommonHorizontal() => false
            | ShapeArabicHorizontal() => true
        )
