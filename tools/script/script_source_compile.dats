#include "script_compile_internal.hats"
staload "os/files.sats"
staload "os/cstr.sats"

macdef SCRIPT_DENSE_BYTES = 4456448

(* The table of a dense buffer that holds every scalar (4 bytes each), or None_vt for a smaller one. *)
fun encoded_indexed{kind:int}{d:nat}(
    domain: PropertyDomain(kind),
    dense: !BufN(d)
): Option_vt(Buf) =
    if bufn_capacity(dense) >= 4 * 1114112 then
        Some_vt(property_encode(domain, dense))
    else
        None_vt()

fun encoded{kind:int}(domain: PropertyDomain(kind), dense: &Buf): Option_vt(Buf) = let
    val () = buf_index_var(dense)
    val bytes = encoded_indexed(domain, dense)
    val () = buf_unindex_var(dense)
in
    bytes
end

(* The encoded table reaches the output file atomically (the generator, not the parser, writes). *)
fun write_encoded(bytes: Option_vt(Buf), path: string): bool =
    case+ bytes of
    | ~None_vt() => false
    | ~Some_vt(b) => let
            val n = buf_len(b)
            val written = fs_write_buf(path, b, n)
            val () = buf_free(b)
        in
            written = 1
        end

fun assign{c,n,cp:nat | cp + n <= 1114112; 4456448 <= c} .<n>. (
    left: int(n),
    dense: !BufN(c),
    cp: int(cp),
    code: int
): void =
    if left > 0 then let
        val () = bufn_set32(dense, cp, airlock_int(code))
    in
        assign(left - 1, dense, cp + 1, code)
    end else
        ()

(* The scalar span is parsed once: past this test every code point is below the limit. *)
fun fill_span{c:nat | 4456448 <= c}(dense: !BufN(c), first: int, last: int, code: int): bool = let
    val [f:int] f = airlock_int(first)
    val [l:int] l = airlock_int(last)
in
    if f >= 0 then (
        if l >= f then (
            if l < 1114112 then let
                val () = assign(l - f + 1, dense, f, code)
            in
                true
            end else
                false
        ) else
            false
    ) else
        false
end

fun row{n,e,p,c:nat | p <= e; e <= n; 4456448 <= c}(
    aliases: !ScriptAliases,
    b: !BufN(n),
    e: int(e),
    p: int(p),
    dense: !BufN(c)
): bool =
    if p >= e then
        true
    else if bufn_get(b, p) = 35 then
        true
    else let
        val r = source_range(b, e, p)
        val code = script_aliases_find_at(aliases, b, e, r.field)
    in
        if r.valid andalso code > 0 then
            fill_span(dense, r.first, r.last, code)
        else
            false
    end

fun lines{n,m,p,c:nat | p <= m; m <= n; 4456448 <= c} .<m-p>. (
    aliases: !ScriptAliases,
    b: !BufN(n),
    m: int(m),
    p: int(p),
    dense: !BufN(c)
): bool =
    if p < m then let
        val finish = scan_find(b, m, p, 10)
        val start = scan_blank(b, finish, p)
    in
        if row(aliases, b, finish, start, dense) then (
            if finish < m then
                lines(aliases, b, m, finish + 1, dense)
            else
                true
        ) else
            false
    end else
        true

fun compile_text{n,c:nat | 4456448 <= c}(
    aliases: !ScriptAliases,
    b: !BufN(n),
    dense: !BufN(c)
): bool = let
    val m = bufn_len(b)
in
    if m > SCRIPT_TOOL_INPUT_LIMIT then
        false
    else
        lines(aliases, b, m, 0, dense)
end

fun dense_fill{n:nat}(aliases: !ScriptAliases, b: !BufN(n), dense: &Buf >> Buf): bool = let
    val () = buf_index_var(dense)
    val () = bufn_reserve(dense, SCRIPT_DENSE_BYTES)
    val () = assign(1114112, dense, 0, SCRIPT_UNKNOWN)
    val ok = compile_text(aliases, b, dense)
    val () = buf_unindex_var(dense)
in
    ok
end

implement script_source_compile(aliases, path, output) =
    case+ text_file_read(path) of
    | ~TextFileError(code) => false
    | ~TextFile(b0) => let
            val b = buf_index_open(b0)
            var dense: Buf = buf_make(SCRIPT_DENSE_BYTES)
            val valid = dense_fill(aliases, b, dense)
            val written =
                if valid then
                    write_encoded(encoded(ScriptProperty(), dense), output)
                else
                    false
            val () = bufn_free(b)
            and () = buf_free(dense)
        in
            written
        end
