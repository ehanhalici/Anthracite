#include "data_font/private/native_text_assets_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn mirrors(
    files: &AssetFiles >> _,
    base: NativeTextBase,
    s: ScriptData,
    b: PropertyMap(2),
    brackets: BidiBrackets
):<1> NativeTextAssetsRead = let
    val path = AssetMirrors()
    val result = bidi_mirrors_load(asset_take(files, path))
in
    case+ result of
    | ~MirrorsLoaded(m) =>
        native_text_asset_boundaries(files, NativeTextAux(base, s, b, brackets, m))
    | ~MirrorsRejected(e) => let
            val () = native_text_base_dispose(base)
            and () = script_data_dispose(s)
            val () = property_dispose(b)
            and () = bidi_brackets_dispose(brackets)
        in
            NativeAssetsRejected(native_asset_error(AssetMirrors()))
        end
end

fun brackets(
    files: &AssetFiles >> _,
    base: NativeTextBase,
    s: ScriptData,
    b: PropertyMap(2)
):<1> NativeTextAssetsRead = let
    val path = AssetBrackets()
    val result = bidi_brackets_load(asset_take(files, path))
in
    case+ result of
    | ~BracketsLoaded(brackets) => mirrors(files, base, s, b, brackets)
    | ~BracketsRejected(e) => let
            val () = native_text_base_dispose(base)
            and () = script_data_dispose(s)
            and () = property_dispose(b)
        in
            NativeAssetsRejected(native_asset_error(AssetBrackets()))
        end
end

fn bidi(files: &AssetFiles >> _, base: NativeTextBase, s: ScriptData):<1> NativeTextAssetsRead = let
    val path = AssetBidi()
    val result = property_load(asset_take(files, path), BidiProperty())
in
    case+ result of
    | ~PropertyLoaded(b) => brackets(files, base, s, b)
    | ~PropertyRejected(e) => let
            val () = native_text_base_dispose(base)
            and () = script_data_dispose(s)
        in
            NativeAssetsRejected(native_asset_error(AssetBidi()))
        end
end

implement native_text_asset_scripts(files, base) = let
    val script = AssetScripts()
    and ext = AssetExtensions()
    val scripts = asset_take(files, script)
    val extensions = asset_take(files, ext)
    val result = script_data_load(scripts, extensions)
in
    case+ result of
    | ~ScriptDataAccepted(s) => bidi(files, base, s)
    | ~ScriptDataRejected(e) => let
            val () = native_text_base_dispose(base)
        in
            NativeAssetsRejected(native_asset_error(AssetScripts()))
        end
end
