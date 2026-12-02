#include "data_text/script/script_internal.hats"
staload "data_text/source/text_source.sats"

fun rejected{c:nat}(b: BufN(c), failure: PropertyFailure): ScriptExtensionsRead = let
    val () = bufn_free(b)
in
    ScriptExtensionsRejected(@{failure = failure, code = 0})
end

(* The most rows and tags a table of at most SZ_MAX bytes holds: (SZ_MAX - 16) / 16 and
   (SZ_MAX - 16) / 4. A header word above them names a table longer than any buffer. *)
macdef SCRIPT_EXTENSIONS_MAX_ROWS = 67108862
macdef SCRIPT_EXTENSIONS_MAX_TAGS = 268435451

(* The header fixes n rows and m tags; the length is exactly the header, the rows and the tags,
   so the capacity covers every row and tag word (the length is at most the capacity). *)
fun sized{c,l:nat | c <= SZ_MAX; 16 <= l; l <= c}(
    b: BufN(c),
    bytes: int(l)
): ScriptExtensionsRead = let
    val count = script_word(b, 2)
    and total = script_word(b, 3)
in
    if bytes % 4 != 0 then
        rejected(b, PropertyHeader())
    else if script_word(b, 0) != SCRIPT_EXTENSIONS_MAGIC then
        rejected(b, PropertyHeader())
    else if script_word(b, 1) != PROPERTY_VERSION then
        rejected(b, PropertyHeader())
    else if count < 0 then
        rejected(b, PropertyHeader())
    else if total < 0 then
        rejected(b, PropertyHeader())
    else if count > SCRIPT_EXTENSIONS_MAX_ROWS then
        rejected(b, PropertyHeader())
    else if total > SCRIPT_EXTENSIONS_MAX_TAGS then
        rejected(b, PropertyHeader())
    else if 16 + 16 * count + 4 * total != bytes then
        rejected(b, PropertyHeader())
    else if script_extensions_valid(b, count, total) then
        ScriptExtensionsAccepted(ScriptExtensions(b, count, total))
    else
        rejected(b, PropertyRanges())
end

implement script_extensions_parse(b) = let
    val t = buf_index_open(b)
    val bytes = bufn_len(t)
in
    if bytes < 16 then
        rejected(t, PropertyHeader())
    else
        sized(t, bytes)
end

implement script_extensions_load(input) =
    case+ input of
    | ~TextFileError(code) => ScriptExtensionsRejected(@{failure = PropertyIo(), code = code})
    | ~TextFile(b) => script_extensions_parse(b)

implement script_extensions_dispose(extensions) = let
    val+ ~ScriptExtensions(b, count, total) = extensions
in
    bufn_free(b)
end
