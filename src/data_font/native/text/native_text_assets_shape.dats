#include "data_font/private/native_text_assets_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn joining(
    files: &AssetFiles >> _,
    db: UnicodeDb,
    c: PropertyMap(6),
    i: PropertyMap(8)
):<1> NativeShapeAssetsRead = let
    val path = AssetJoining()
    val result = property_load(asset_take(files, path), JoiningProperty())
in
    case+ result of
    | ~PropertyLoaded(j) => NativeShapeAssetsAccepted(NativeShapeData(db, c, i, j))
    | ~PropertyRejected(e) => let
            val () = unicode_dispose(db)
            and () = property_dispose(c)
            and () = property_dispose(i)
        in
            NativeShapeAssetsRejected(native_asset_error(AssetJoining()))
        end
end

fn ignored(
    files: &AssetFiles >> _,
    db: UnicodeDb,
    c: PropertyMap(6)
):<1> NativeShapeAssetsRead = let
    val path = AssetIgnorable()
    val result = property_load(asset_take(files, path), IgnorableProperty())
in
    case+ result of
    | ~PropertyLoaded(i) => joining(files, db, c, i)
    | ~PropertyRejected(e) => let
            val () = unicode_dispose(db)
            and () = property_dispose(c)
        in
            NativeShapeAssetsRejected(native_asset_error(AssetIgnorable()))
        end
end

fn category(files: &AssetFiles >> _, db: UnicodeDb):<1> NativeShapeAssetsRead = let
    val path = AssetCategory()
    val result = property_load(asset_take(files, path), CategoryProperty())
in
    case+ result of
    | ~PropertyLoaded(c) => ignored(files, db, c)
    | ~PropertyRejected(e) => let
            val () = unicode_dispose(db)
        in
            NativeShapeAssetsRejected(native_asset_error(AssetCategory()))
        end
end

implement native_text_shape_assets(files) = let
    val path = AssetGrapheme()
    val result = unicode_load(asset_take(files, path))
in
    case+ result of
    | ~UnicodeDataError() => NativeShapeAssetsRejected(native_asset_error(AssetGrapheme()))
    | ~UnicodeLoaded(db) => category(files, db)
end
