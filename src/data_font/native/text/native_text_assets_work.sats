staload "data_text/source/text_source.sats"
staload "mem.sats"
staload "data_font/native/shape/native_shape_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/unicode/unicode_property.sats"

fun native_asset_path(location: NativeAssetLocation, kind: NativeAssetKind):<1> Buf
(* The asset files the shell read (native_text_assets_needs), taken once each by kind. *)
fun asset_take(files: &AssetFiles >> _, kind: NativeAssetKind):<1> TextFileResult
fun native_asset_error(kind: NativeAssetKind):<> NativeAssetError
fun native_text_shape_assets(files: &AssetFiles >> _):<1> NativeShapeAssetsRead
fun native_text_asset_base(files: &AssetFiles >> _, data: NativeShapeData):<1> NativeTextAssetsRead
fun native_text_asset_scripts(
    files: &AssetFiles >> _,
    base: NativeTextBase
):<1> NativeTextAssetsRead
fun native_text_base_dispose(base: NativeTextBase):<1> void
fun native_text_aux_dispose(aux: NativeTextAux):<1> void
fun native_text_asset_boundaries(
    files: &AssetFiles >> _,
    aux: NativeTextAux
):<1> NativeTextAssetsRead
