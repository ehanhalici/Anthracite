#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"
staload "data_text/arabic/marks/arabic_marks_types.sats"
staload "data_text/arabic/marks/arabic_marks.sats"
staload "data_font/native/shape/native_shape_text_work.sats"

fun arabic(
    dir: !SfntCharMap,
    n: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarText,
    start: int,
    finish: int
): NativeShapeTextRead =
    case+ arabic_marks_apply_range(n, mcm, source, start, finish) of
    | ~ArabicMarksRejected(e) => NativeTextRejected(e)
    | ~ArabicMarksReady(text) => (
            case+ native_shape_text_compose(dir, n, text) of
            | ~ArabicMarksRejected(e) => NativeTextRejected(e)
            | ~ArabicMarksReady(composed) =>
                NativeTextAccepted(NativeShapeText(composed, ShapeArabicHorizontal()))
        )

fun common(
    n: !NormalizationData,
    source: !ScalarText,
    start: int,
    finish: int
): NativeShapeTextRead =
    case+ normalization_apply_range(n, source, start, finish, NFC()) of
    | ~CannotNormalize(e) => NativeTextRejected(e)
    | ~NormalizedText(text) => NativeTextAccepted(NativeShapeText(text, ShapeCommonHorizontal()))

implement native_shape_text_parse(dir, plan, n, mcm, source) =
    native_shape_text_parse_range(dir, plan, n, mcm, source, 0, scalar_count(source))

implement native_shape_text_parse_range(dir, plan, n, mcm, source, start, finish) = let
    val+ NativeShapePlan(sub, pos, p) = plan
in
    case+ p.request.profile of
    | ShapeCommonHorizontal() => common(n, source, start, finish)
    | ShapeArabicHorizontal() => arabic(dir, n, mcm, source, start, finish)
end

implement native_shape_text_dispose(text) = let
    val+ ~NativeShapeText(source, profile) = text
in
    scalar_dispose(source)
end
