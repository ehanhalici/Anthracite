#include "data_font/private/native_text_assets_internal.hats"
#include "foundation/arith_strict.hats"

datatype AssetRoot =
      GeneratedAssetRoot
    | SourceAssetRoot

(* The file names are literals of at most 64 bytes: the length is read from the name's type. *)
typedef AssetPath = [n:nat | n <= 64] @{
    root = AssetRoot,
    name = string(n)
}

fn file(kind: NativeAssetKind):<> AssetPath =
    case+ kind of
    | AssetGrapheme() => @{root = GeneratedAssetRoot(), name = "unicode18.bin"}
    | AssetCategory() => @{root = GeneratedAssetRoot(), name = "unicode18-category.bin"}
    | AssetIgnorable() => @{root = GeneratedAssetRoot(), name = "unicode18-ignorable.bin"}
    | AssetJoining() => @{root = GeneratedAssetRoot(), name = "unicode18-joining.bin"}
    | AssetNormalization() => @{root = GeneratedAssetRoot(), name = "unicode18-normalization.bin"}
    | AssetModifierMarks() => @{root = GeneratedAssetRoot(), name = "unicode18-modifier-mark.bin"}
    | AssetScripts() => @{root = GeneratedAssetRoot(), name = "unicode18-script.bin"}
    | AssetExtensions() => @{root = GeneratedAssetRoot(), name = "unicode18-script-extensions.bin"}
    | AssetBidi() => @{root = GeneratedAssetRoot(), name = "unicode18-bidi.bin"}
    | AssetBrackets() => @{root = SourceAssetRoot(), name = "BidiBrackets.txt"}
    | AssetMirrors() => @{root = SourceAssetRoot(), name = "BidiMirroring.txt"}
    | AssetWords() => @{root = GeneratedAssetRoot(), name = "unicode18-word.bin"}
    | AssetLines() => @{root = GeneratedAssetRoot(), name = "unicode18-line.bin"}
    | AssetEastAsian() => @{root = GeneratedAssetRoot(), name = "unicode18-east-asian.bin"}

fun copy{n,o,i,c,k:nat | o + i + n <= c; i + n <= k; c <= I32_MAX} .<n>. (
    left: int(n),
    text: string(k),
    b: !BufN(c),
    index: int(i),
    offset: int(o)
):<1> void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(b, offset + index, str_byte(text, index))
    in
        copy(left - 1, text, b, index + 1, offset)
    end

(* The path is root + '/' + name: the separator sits at root_size, the name starts at offset, the table is offset+size+1 long. *)
fn joined{r,s:nat | r <= SZ_MAX; s <= 64}(
    root: string(r),
    name: string(s),
    root_size: int(r),
    size: int(s)
):<1> Buf =
    if root_size > 0 then let
        val b = bufn_make(root_size + 1 + size + 1)
        val () = copy(root_size, root, b, 0, 0)
        val () = bufn_set(b, root_size, 47)
        val () = copy(size, name, b, 0, root_size + 1)
        val () = bufn_set_len(b, root_size + 1 + size)
    in
        buf_index_close(b)
    end else let
        val b = bufn_make(size + 1)
        val () = copy(size, name, b, 0, 0)
        val () = bufn_set_len(b, size)
    in
        buf_index_close(b)
    end

(* A root too long to be a size (no path is: strlen is compared with SZ_MAX, see os/cstr.sats) is
   answered with an empty path, which the loader rejects. The file names are literals, so only
   the root's length is read from outside. *)
fn rejected():<1> Buf = let
    val b = bufn_make(1)
    val () = bufn_set_len(b, 0)
in
    buf_index_close(b)
end

implement native_asset_path(location, kind) = let
    val path = file(kind)
    val root: string =
        case+ path.root of
        | GeneratedAssetRoot() => location.generated
        | SourceAssetRoot() => location.source
    val size = sz2i(string1_length(path.name))
    val root = airlock_string(root)
    val root_size = string1_length(root)
in
    if root_size <= i2sz(SZ_MAX_VALUE) then
        joined(root, path.name, sz2i(root_size), size)
    else
        rejected()
end

implement native_asset_error(kind) = @{asset = kind, reason = AssetData(), detail = 0}

fn kind_code(kind: NativeAssetKind):<> natLt(NATIVE_ASSET_FILES) =
    case+ kind of
    | AssetGrapheme() => 0
    | AssetCategory() => 1
    | AssetIgnorable() => 2
    | AssetJoining() => 3
    | AssetNormalization() => 4
    | AssetModifierMarks() => 5
    | AssetScripts() => 6
    | AssetExtensions() => 7
    | AssetBidi() => 8
    | AssetBrackets() => 9
    | AssetMirrors() => 10
    | AssetWords() => 11
    | AssetLines() => 12
    | AssetEastAsian() => 13

fun files_rebuild{a,r:nat} .<a>. (
    acc: AssetFilesOf(a),
    rest: AssetFilesOf(r)
):<> AssetFilesOf(a + r) =
    case+ acc of
    | ~AssetFilesNil() => rest
    | ~AssetFilesCons(k, v, more) => files_rebuild(more, AssetFilesCons(k, v, rest))

(* The file of kind, removed from the list; a kind already taken (or never read) is a missing file. *)
fun files_take{n,a:nat} .<n>. (
    xs: AssetFilesOf(n),
    acc: AssetFilesOf(a),
    code: natLt(NATIVE_ASSET_FILES)
):<1> @(TextFileResult, AssetFiles) =
    case+ xs of
    | ~AssetFilesNil() => @(TextFileError(IngressMissing()), files_rebuild(acc, AssetFilesNil()))
    | ~AssetFilesCons(k, v, rest) =>
        if kind_code(k) = code then
            @(v, files_rebuild(acc, rest))
        else
            files_take(rest, AssetFilesCons(k, v, acc), code)

implement asset_take(files, kind) = let
    val @(r, rest) = files_take(files, AssetFilesNil(), kind_code(kind))
    val () = files := rest
in
    r
end
