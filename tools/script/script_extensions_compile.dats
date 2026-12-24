#include "script_compile_internal.hats"
staload "os/files.sats"
staload "os/cstr.sats"

fun compiled(aliases: !ScriptAliases, b: Buf, output: string): bool = let
    val ix = buf_index_open(b)
    var rows: Buf = buf_make(1024)
    and tags: Buf = buf_make(1024)
    val result = script_extensions_source(aliases, ix, rows, tags)
    val written =
        result.valid andalso script_extensions_write(rows, tags, result.rows, result.total, output)
    val () = bufn_free(ix)
    and () = buf_free(rows)
    and () = buf_free(tags)
in
    written
end

implement script_extensions_compile(aliases, path, output) =
    case+ text_file_read(path) of
    | ~TextFileError(code) => false
    | ~TextFile(b) => compiled(aliases, b, output)
