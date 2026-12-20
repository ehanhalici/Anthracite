#include "data_text/script/script_internal.hats"
staload "data_text/source/text_source.sats"
staload "effect/need.sats"

fn rejected(failure: PropertyFailure):<> ScriptExtensionsRead =
    ScriptExtensionsRejected(@{failure = failure, cause = IngressMalformed()})

(* The most rows and tags a table of at most SZ_MAX bytes holds (SCRIPT_EXTENSIONS_ROWS_MAX and
   SCRIPT_EXTENSIONS_TAGS_MAX): a header word above them names a table longer than any buffer. *)
macdef SCRIPT_EXTENSIONS_MAX_ROWS = 67108862
macdef SCRIPT_EXTENSIONS_MAX_TAGS = 268435451

(* The header fixes n rows and m tags; the length is exactly the header, the rows and the tags,
   so the capacity covers every row and tag word (the length is at most the capacity). *)
fn sized{c,l:nat | c <= SZ_MAX; 16 <= l; l <= c}(
    b: !BufN(c),
    bytes: int(l)
):<1> ScriptExtensionsRead = let
    val count = bufn_get32(b, 2)
    and total = bufn_get32(b, 3)
in
    if bytes % 4 != 0 then
        rejected(PropertyHeader())
    else if bufn_get32(b, 0) != SCRIPT_EXTENSIONS_MAGIC then
        rejected(PropertyHeader())
    else if bufn_get32(b, 1) != PROPERTY_VERSION then
        rejected(PropertyHeader())
    else if count < 0 then
        rejected(PropertyHeader())
    else if total < 0 then
        rejected(PropertyHeader())
    else if count > SCRIPT_EXTENSIONS_MAX_ROWS then
        rejected(PropertyHeader())
    else if total > SCRIPT_EXTENSIONS_MAX_TAGS then
        rejected(PropertyHeader())
    else if 16 + 16 * count + 4 * total != bytes then
        rejected(PropertyHeader())
    else
        script_extensions_read(b, count, total)
end

implement script_extensions_of(b) = let
    val bytes = bufn_len(b)
in
    if bytes < 16 then
        rejected(PropertyHeader())
    else
        sized(b, bytes)
end

implement script_extensions_parse(b) = let
    val t = buf_index_open(b)
    val result = script_extensions_of(t)
    val () = bufn_free(t)
in
    result
end

implement script_extensions_load(input) =
    case+ input of
    | ~TextFileError(e) => ScriptExtensionsRejected(@{failure = PropertyIo(), cause = e})
    | ~TextFile(b) => script_extensions_parse(b)

implement script_extensions_dispose(extensions) = let
    val+ ~ScriptExtensions(rows, tags, count, total) = extensions
in
    script_extensions_release(rows, tags, count, total)
end
