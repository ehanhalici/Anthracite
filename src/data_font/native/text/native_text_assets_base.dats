#include "data_font/private/native_text_assets_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn modifier(
    files: &AssetFiles >> _,
    data: NativeShapeData,
    n: NormalizationData
):<1> NativeTextAssetsRead = let
    val path = AssetModifierMarks()
    val result = property_load(asset_take(files, path), ModifierMarkProperty())
in
    case+ result of
    | ~PropertyLoaded(mcm) => native_text_asset_scripts(files, NativeTextBase(data, n, mcm))
    | ~PropertyRejected(e) => let
            val () = native_shape_data_dispose(data)
            and () = normalization_dispose(n)
        in
            NativeAssetsRejected(native_asset_error(AssetModifierMarks()))
        end
end

implement native_text_asset_base(files, data) = let
    val path = AssetNormalization()
    val result = normalization_load(asset_take(files, path))
in
    case+ result of
    | ~NormalizationLoaded(n) => modifier(files, data, n)
    | ~NormalizationRejected(e) => let
            val () = native_shape_data_dispose(data)
        in
            NativeAssetsRejected(native_asset_error(AssetNormalization()))
        end
end

implement native_text_base_dispose(base) = let
    val+ ~NativeTextBase(data, n, mcm) = base
    val () = native_shape_data_dispose(data)
    and () = normalization_dispose(n)
in
    property_dispose(mcm)
end
