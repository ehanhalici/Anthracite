#include "data_font/native/ownership/font_native_slot_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

implement font_native_primary_shape(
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
) =
    if not(info.present) then
        FontNativeNoFace()
    else
        font_native_slot_shape(
            slot,
            dir,
            b,
            info.info,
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

implement font_native_fallback_shape(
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
) =
    if not(info.present) then
        FontNativeNoFace()
    else
        case+ b of
        | @None_vt() => let
                prval () = fold@(b)
            in
                FontNativeNoFace()
            end
        | @Some_vt(file) => let
                val result = font_native_slot_shape(
                    slot,
                    dir,
                    file,
                    info.info,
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
                prval () = fold@(b)
            in
                result
            end
