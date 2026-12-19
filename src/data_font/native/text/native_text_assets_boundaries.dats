#include "data_font/private/native_text_assets_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fun east(
    files: &AssetFiles >> _,
    aux: NativeTextAux,
    words: PropertyMap(1),
    lines: PropertyMap(4)
):<1> NativeTextAssetsRead = let
    val path = AssetEastAsian()
    val result = property_load(asset_take(files, path), EastAsianProperty())
in
    case+ result of
    | ~PropertyLoaded(east) => NativeAssetsAccepted(NativeTextAssets(aux, words, lines, east))
    | ~PropertyRejected(e) => let
            val () = native_text_aux_dispose(aux)
            and () = property_dispose(words)
            and () = property_dispose(lines)
        in
            NativeAssetsRejected(native_asset_error(AssetEastAsian()))
        end
end

fun lines(
    files: &AssetFiles >> _,
    aux: NativeTextAux,
    words: PropertyMap(1)
):<1> NativeTextAssetsRead = let
    val path = AssetLines()
    val result = property_load(asset_take(files, path), LineProperty())
in
    case+ result of
    | ~PropertyLoaded(lines) => east(files, aux, words, lines)
    | ~PropertyRejected(e) => let
            val () = native_text_aux_dispose(aux)
            and () = property_dispose(words)
        in
            NativeAssetsRejected(native_asset_error(AssetLines()))
        end
end

implement native_text_asset_boundaries(files, aux) = let
    val path = AssetWords()
    val result = property_load(asset_take(files, path), WordProperty())
in
    case+ result of
    | ~PropertyLoaded(words) => lines(files, aux, words)
    | ~PropertyRejected(e) => let
            val () = native_text_aux_dispose(aux)
        in
            NativeAssetsRejected(native_asset_error(AssetWords()))
        end
end
