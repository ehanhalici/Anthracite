#include "data_font/private/native_text_assets_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fun load(files: &AssetFiles >> _): NativeTextAssetsRead =
    case+ native_text_shape_assets(files) of
    | ~NativeShapeAssetsRejected(e) => NativeAssetsRejected(e)
    | ~NativeShapeAssetsAccepted(data) => native_text_asset_base(files, data)

(* The kinds in the order of the requests (and of the answers). *)
fun kind_at(i: int): NativeAssetKind =
    if ieq(i, 0) then
        AssetGrapheme()
    else if ieq(i, 1) then
        AssetCategory()
    else if ieq(i, 2) then
        AssetIgnorable()
    else if ieq(i, 3) then
        AssetJoining()
    else if ieq(i, 4) then
        AssetNormalization()
    else if ieq(i, 5) then
        AssetModifierMarks()
    else if ieq(i, 6) then
        AssetScripts()
    else if ieq(i, 7) then
        AssetExtensions()
    else if ieq(i, 8) then
        AssetBidi()
    else if ieq(i, 9) then
        AssetBrackets()
    else if ieq(i, 10) then
        AssetMirrors()
    else if ieq(i, 11) then
        AssetWords()
    else if ieq(i, 12) then
        AssetLines()
    else
        AssetEastAsian()

fun needs_from{k:nat | k <= NATIVE_ASSET_FILES} .<NATIVE_ASSET_FILES-k>. (
    location: NativeAssetLocation,
    k: int(k),
    acc: Needs(nk_file, k)
): Needs(nk_file, NATIVE_ASSET_FILES) =
    if k >= NATIVE_ASSET_FILES then
        needs_reverse(acc)
    else let
        val path = native_asset_path(location, kind_at(k))
        val need = NeedFile(need_path_of(path), 2147483647)
        val () = buf_free(path)
    in
        needs_from(location, k + 1, NeedsCons(need, acc))
    end

implement native_text_assets_needs(location) = needs_from(location, 0, NeedsNil())

(* A file the door could not give: missing (~1, as the reader reported it), too large (~2),
   otherwise a failed read (0; the reader reported the short count). *)
fun text_result(r: FileRead): TextFileResult =
    case+ r of
    | ~FileBytes(b) => TextFile(b)
    | ~FileMissing() => TextFileError(~1)
    | ~FileRejected(e) => TextFileError(
            case+ e of
              IngressTooLarge() => ~2
            | IngressMissing() => ~1
            | IngressIoFailed() => 0
            | IngressBadUtf8() => 0
            | IngressOutOfRange() => ~1
            | IngressMalformed() => 0
        )

(* i answers are taken and n remain, i + n = NATIVE_ASSET_FILES: the answer in hand belongs to the kind at position i. *)
fun files_from{n,a,i:nat | i + n == NATIVE_ASSET_FILES} .<n>. (
    xs: Answers(nk_file, n),
    i: int(i),
    acc: AssetFilesOf(a)
): AssetFiles =
    case+ xs of
    | ~AnswersNil() => acc
    | ~AnswersCons(a, rest) =>
        files_from(rest, i + 1, AssetFilesCons(kind_at(i), text_result(answer_file(a)), acc))

fun files_free{n:nat} .<n>. (xs: AssetFilesOf(n)): void =
    case+ xs of
    | ~AssetFilesNil() => ()
    | ~AssetFilesCons(k, r, rest) => let
            val () = text_file_free(r)
        in
            files_free(rest)
        end

implement native_text_assets_load(location, answers) = let
    var files: AssetFiles = files_from(answers, 0, AssetFilesNil())
    val result = (
        if igt(c_strlen(location.generated), 4000) orelse igt(c_strlen(location.source), 4000) then
            NativeAssetsRejected(@{asset = AssetGrapheme(), reason = AssetInput(), detail = 4000})
        else
            load(files)
    ): NativeTextAssetsRead
    val () = files_free(files)
in
    result
end

implement native_text_aux_dispose(aux) = let
    val+ ~NativeTextAux(base, s, b, brackets, mirrors) = aux
    val () = native_text_base_dispose(base)
    and () = script_data_dispose(s)
    and () = property_dispose(b)
    val () = bidi_brackets_dispose(brackets)
in
    bidi_mirrors_dispose(mirrors)
end

implement native_text_assets_dispose(assets) = let
    val+ ~NativeTextAssets(aux, words, lines, east) = assets
    val () = native_text_aux_dispose(aux)
    and () = property_dispose(words)
    and () = property_dispose(lines)
in
    property_dispose(east)
end
