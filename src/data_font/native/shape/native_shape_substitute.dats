#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* The cached metadata was bound to the image it was parsed from; the stage compares that length with the
   image it reads once, then every GDEF query of the stage is a proven read. Another image reads the
   hollow face (no classes, no mark sets), logged: never a stray read. *)
fun bound_log(): void =
    println!(
        "event=glyph_metadata_bind status=rejected reason=image_length_mismatch fallback=empty_metadata"
    )

fun scheduled_sub{nb,sq:nat}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadata,
    slot: &GlyphSubstitutionSlot >> GlyphSubstitutionSlot,
    run: GlyphRun(1)
): GlyphSubstitutionStageResult = let
    val len = bufn_len(b)
    val+ GlyphMetadataBox(inner) = m
in
    if glyph_metadata_image(inner) = len then
        glyph_substitution_schedule_slot(b, g, s, inner, run, slot)
    else let
        val () = bound_log()
        val info = glyph_metadata_info_of(inner)
        val h = glyph_metadata_hollow(len, info.font)
        val r = glyph_substitution_schedule_slot(b, g, s, h, run, slot)
        val () = glyph_metadata_dispose_of(h)
    in
        r
    end
end

fun scheduled_pos{nb,sq:nat}(
    b: !BufN(nb),
    g: !OtPositionGraph,
    s: !OtShapeSchedule(2, sq),
    m: !GlyphMetadata,
    p: GlyphPositioned(0),
    d: GlyphPositionDirection
): GlyphPositionStageResult = let
    val len = bufn_len(b)
    val+ GlyphMetadataBox(inner) = m
in
    if glyph_metadata_image(inner) = len then
        glyph_position_schedule_apply(b, g, s, inner, p, d)
    else let
        val () = bound_log()
        val info = glyph_metadata_info_of(inner)
        val h = glyph_metadata_hollow(len, info.font)
        val r = glyph_position_schedule_apply(b, g, s, h, p, d)
        val () = glyph_metadata_dispose_of(h)
    in
        r
    end
end

fun tabled{nb,sq:nat}(
    b: !BufN(nb),
    sub: &NativeSubstitution >> NativeSubstitution,
    s: !OtShapeSchedule(1, sq),
    m: !GlyphMetadata,
    run: GlyphRun(1)
): GlyphSubstitutionStageResult =
    case+ sub of
    | NativeSubMissing() => SubStageResult(run, GlyphPassReference(), 0, 0)
    | @NativeSubTables(table, g, slot) => let
            val r = scheduled_sub(b, g, s, m, slot, run)
            prval () = fold@(sub)
        in
            r
        end

implement native_shape_substitute(b, cache, plan, run) = let
    val+ @NativeShapeCache(m, sub, pos, face, plans) = cache
    val+ NativeShapePlan(selected, positions, info) = plan
in
    case+ selected of
    | NativeSubNoPlan() => let
            prval () = fold@(cache)
        in
            SubStageResult(run, GlyphPassApplied(), 0, 0)
        end
    | NativeSubPlan(s) => let
            val r = tabled(b, sub, s, m, run)
            prval () = fold@(cache)
        in
            r
        end
end

implement native_shape_position(b, cache, plan, p) = let
    val+ NativeShapeCache(m, sub, pos, face, plans) = cache
    val+ NativeShapePlan(selected, positions, info) = plan
in
    case+ positions of
    | NativePosNoPlan() => PositionStageResult(p, PositionReady(), 0, 0)
    | NativePosPlan(s) => (
            case+ pos of
            | NativePosMissing() => PositionStageResult(p, PositionReference(), 0, 0)
            | NativePosTables(table, g) =>
                scheduled_pos(b, g, s, m, p, native_shape_direction(info.request))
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
