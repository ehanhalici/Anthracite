#include "data_font/private/native_text_assets_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn load(files: &AssetFiles >> _):<1> NativeTextAssetsRead =
    case+ native_text_shape_assets(files) of
    | ~NativeShapeAssetsRejected(e) => NativeAssetsRejected(e)
    | ~NativeShapeAssetsAccepted(data) => native_text_asset_base(files, data)

(* The kinds in the order of the requests (and of the answers). *)
fn kind_at(i: int):<> NativeAssetKind =
    case+ i of
    | 0 => AssetGrapheme()
    | 1 => AssetCategory()
    | 2 => AssetIgnorable()
    | 3 => AssetJoining()
    | 4 => AssetNormalization()
    | 5 => AssetModifierMarks()
    | 6 => AssetScripts()
    | 7 => AssetExtensions()
    | 8 => AssetBidi()
    | 9 => AssetBrackets()
    | 10 => AssetMirrors()
    | 11 => AssetWords()
    | 12 => AssetLines()
    | _ => AssetEastAsian()

fun needs_from{k:nat | k <= NATIVE_ASSET_FILES} .<NATIVE_ASSET_FILES-k>. (
    location: NativeAssetLocation,
    k: int(k),
    acc: Needs(nk_file, k)
):<1> Needs(nk_file, NATIVE_ASSET_FILES) =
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
fn text_result(r: FileRead):<> TextFileResult =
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
):<1> AssetFiles =
    case+ xs of
    | ~AnswersNil() => acc
    | ~AnswersCons(a, rest) =>
        files_from(rest, i + 1, AssetFilesCons(kind_at(i), text_result(answer_file(a)), acc))

fun files_free{n:nat} .<n>. (xs: AssetFilesOf(n)):<1> void =
    case+ xs of
    | ~AssetFilesNil() => ()
    | ~AssetFilesCons(k, r, rest) => let
            val () = text_file_free(r)
        in
            files_free(rest)
        end

(* A root longer than 4000 bytes, or too long to be a size (os/cstr.sats), is refused. *)
fn over_path_limit(root: string):<> bool =
    case+ strlen_of(root) of
    | ~StrlenFits(n) => n > 4000
    | ~StrlenTooLong() => true

implement native_text_assets_load(location, answers) = let
    var files: AssetFiles = files_from(answers, 0, AssetFilesNil())
    val result = (
        if over_path_limit(location.generated) orelse over_path_limit(location.source) then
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
