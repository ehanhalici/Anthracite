#include "data_font/native/ownership/font_native_slot_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fun owned(result: NativeItemShapeRead, token: FontNativeToken): FontNativeRead =
    case+ result of
    | ~NativeItemShaped(run) => FontNativeShaped(FontNativeRun(run, token))
    | ~NativeItemUnsupported(s) => FontNativeUnsupported(s)
    | ~NativeItemPlanError(e) => FontNativePlanError(e)
    | ~NativeItemTextError(e) => FontNativeTextError(e)
    | ~NativeItemRunError(e) => FontNativeRunError(e)

fun cached{nb:nat}(
    cache: !NativeShapeCache,
    dir: !SfntCharMap,
    b: !BufN(nb),
    info: SfntInfo,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    item: NativeTextItem,
    token: FontNativeToken,
    language: OtShapeLanguage,
    masks: OtShapeMasks,
    scale: NativeShapeScale
): FontNativeRead = let
    val+ NativeShapeCache(m, sub, pos, key, plans) = cache
in
    if ine(key.font, token.font) then
        FontNativeCacheError(@{reason = OtReference(), offset = 0})
    else
        owned(
            native_text_item_shape(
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
            ),
            token
        )
end

fun borrowed{nb:nat}(
    slot: &Option_vt(NativeShapeCache) >> _,
    dir: !SfntCharMap,
    b: !BufN(nb),
    info: SfntInfo,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    item: NativeTextItem,
    token: FontNativeToken,
    language: OtShapeLanguage,
    masks: OtShapeMasks,
    scale: NativeShapeScale
): FontNativeRead =
    case+ slot of
    | @Some_vt(cache) => let
            val result = cached(
                cache,
                dir,
                b,
                info,
                assets,
                a,
                contexts,
                item,
                token,
                language,
                masks,
                scale
            )
            prval () = fold@(slot)
        in
            result
        end
    | @None_vt() => let
            prval () = fold@(slot)
        in
            FontNativeNoFace()
        end

fun slotted{nb:nat}(
    slot: &Option_vt(NativeShapeCache) >> _,
    dir: !SfntCharMap,
    b: !BufN(nb),
    info: SfntInfo,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    item: NativeTextItem,
    token: FontNativeToken,
    language: OtShapeLanguage,
    masks: OtShapeMasks,
    scale: NativeShapeScale
): FontNativeRead =
    if ilt(token.font, 0) then
        FontNativeCacheError(@{reason = OtReference(), offset = 0})
    else
        case+ slot of
        | @Some_vt(cache) => let
                prval () = fold@(slot)
            in
                borrowed(
                    slot,
                    dir,
                    b,
                    info,
                    assets,
                    a,
                    contexts,
                    item,
                    token,
                    language,
                    masks,
                    scale
                )
            end
        | ~None_vt() => (
                case+ native_shape_cache_parse(b, info, token.font) of
                | ~NativeCacheRejected(e) => let
                        val () = slot := None_vt()
                    in
                        FontNativeCacheError(e)
                    end
                | ~NativeCacheAccepted(cache) => let
                        val () = slot := Some_vt(cache)
                    in
                        borrowed(
                            slot,
                            dir,
                            b,
                            info,
                            assets,
                            a,
                            contexts,
                            item,
                            token,
                            language,
                            masks,
                            scale
                        )
                    end
            )

(* The face's file is indexed once here, nearest to the Font that owns it: the cache parse and the whole shaping run
   (text composition, plan, substitution, positioning) read the same proven image. *)
implement font_native_slot_shape(
    slot,
    dir,
    b,
    info,
    assets,
    a,
    contexts,
    item,
    token,
    language,
    masks,
    scale
) = let
    val () = buf_index_borrow(b)
    val r = slotted(slot, dir, b, info, assets, a, contexts, item, token, language, masks, scale)
    val () = buf_unindex_borrow(b)
in
    r
end
