#include "data_font/native/text/native_text_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn requested{nb:nat}(
    dir: !SfntCharMap,
    b: !BufN(nb),
    info: SfntInfo,
    cache: !NativeShapeCache,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    item: NativeTextItem,
    request: OtShapeRequest,
    masks: OtShapeMasks,
    scale: NativeShapeScale
):<1> NativeItemShapeRead =
    case+ native_shape_plan_take(b, cache, request, masks) of
    | ~NativePlanRejected(e) => NativeItemPlanError(e)
    | ~NativePlanImageShort() => NativeItemRunError(native_shape_error(NativeShapeImage()))
    | ~NativePlanAccepted(plan) => let
            val result = native_item_shape_planned(
                dir,
                b,
                info,
                cache,
                assets,
                a,
                contexts,
                item,
                plan,
                scale
            )
            val () = native_shape_plan_keep(cache, plan)
        in
            result
        end

implement native_text_item_shape(
    dir,
    b,
    info,
    cache,
    assets,
    a,
    contexts,
    item,
    language,
    masks,
    scale
) =
    case+ native_shape_script_request(item.script, language, native_text_item_direction(item)) of
    | ~NativeScriptRequestUnsupported(script) => NativeItemUnsupported(script)
    | ~NativeScriptRequestAccepted(request) =>
        requested(dir, b, info, cache, assets, a, contexts, item, request, masks, scale)
