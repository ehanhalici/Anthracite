staload "data_font/native/text/native_text_assets_types.sats"
staload "effect/need.sats"
staload "data_text/source/text_source.sats"

(* Loaded once, before layout and drawing; owners are shared by borrowing and never reread
   per text span or child document. The core reads no asset: the shell answers the
   NATIVE_ASSET_FILES requests of native_text_assets_needs (one batch, in kind order) and the
   assets are built from the answers. *)
#define NATIVE_ASSET_FILES 14
fun native_text_assets_needs(location: NativeAssetLocation):<1> Needs(nk_file, NATIVE_ASSET_FILES)
fun native_text_assets_load(
    location: NativeAssetLocation,
    files: Answers(nk_file, NATIVE_ASSET_FILES)
):<1> NativeTextAssetsRead
fun native_text_assets_dispose(assets: NativeTextAssets):<1> void
