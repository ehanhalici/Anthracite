#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn arabic(
    joining: !PropertyMap(3),
    m: OtShapeMasks,
    context: ArabicContext,
    run: GlyphRun(0)
):<1> GlyphRun(1) =
    case+ arabic_mask_plan(@{
        initial = m.initial,
        medial = m.medial,
        final = m.final,
        isolated = m.isolated
    }) of
    | ~ArabicMaskRejected(e) => glyph_run_substitute(run)
    | ~ArabicMaskAccepted(masks) => let
            val result = glyph_arabic_prepare(joining, masks, context, run)
            val () = arabic_mask_dispose(masks)
        in
            result
        end

implement native_shape_prepare(data, plan, context, run) = let
    val+ NativeShapeData(db, category, ignored, joining) = data
    val+ NativeShapePlan(sub, pos, info) = plan
    val run = glyph_unicode_prepare(category, ignored, run)
in
    case+ info.request.profile of
    | ShapeCommonHorizontal() => glyph_run_substitute(run)
    | ShapeArabicHorizontal() => arabic(joining, info.masks, context, run)
end
