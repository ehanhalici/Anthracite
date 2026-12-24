#include "data_font/native/ownership/font_native_slot_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn owned(result: NativeItemShapeRead, token: FontNativeToken):<> FontNativeRead =
    case+ result of
    | ~NativeItemShaped(run) => FontNativeShaped(FontNativeRun(run, token))
    | ~NativeItemUnsupported(s) => FontNativeUnsupported(s)
    | ~NativeItemPlanError(e) => FontNativePlanError(e)
    | ~NativeItemTextError(e) => FontNativeTextError(e)
    | ~NativeItemRunError(e) => FontNativeRunError(e)

fn cached{nb:nat}(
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
):<1> FontNativeRead = let
    val+ NativeShapeCache(m, sub, pos, key, plans) = cache
in
    if key.font <> token.font then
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

fn borrowed{nb:nat}(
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
):<1> FontNativeRead =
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

fn slotted{nb:nat}(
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
    scale: NativeShapeScale,
    inert: &Nat >> Nat,
    dropped: &DroppedTables(0) >> DroppedTablesAny
):<1> FontNativeRead = let
    val font = token.font
in
    if font < 0 then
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
        | ~None_vt() =>
            case+ native_shape_cache_parse(b, info, font) of
            | ~NativeCacheRejected(e) => let
                    val () = slot := None_vt()
                in
                    FontNativeCacheError(e)
                end
            | ~NativeCacheAccepted(cache, tables) => let
                    val+ ~DroppedNone() = dropped
                    val () = dropped := tables
                    val () = inert := native_shape_cache_inert(cache)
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
end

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
    scale,
    inert,
    dropped
) = let
    val () = buf_index_borrow(b)
    val r = slotted(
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
        scale,
        inert,
        dropped
    )
    val () = buf_unindex_borrow(b)
in
    r
end
