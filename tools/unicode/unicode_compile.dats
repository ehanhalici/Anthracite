#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"
#include "text_scan.hats"

datatype PropertySource =
      GraphemeSource
    | ConjunctSource
    | PictographicSource

(* A property column is a code, ~1 (the row carries no such property) or
   invalid: a malformed UCD file is rejected, the compile fails. *)
typedef PropertyCode = @{
    valid = bool,
    value = int
}

typedef CodeRange(e:int) = [f:nat | f <= e] @{
    first = int,
    last = int,
    field = int(f),
    valid = bool
}

fun code_of(value: int): PropertyCode = @{valid = true, value = value}

fun code_invalid(): PropertyCode = @{valid = false, value = 0}

fun grapheme_code{n,e,p:nat | p <= e; e <= n}(b: !BufN(n), e: int(e), p: int(p)): PropertyCode =
    if scan_token(b, e, p, "CR") then
        code_of(1)
    else if scan_token(b, e, p, "LF") then
        code_of(2)
    else if scan_token(b, e, p, "Control") then
        code_of(3)
    else if scan_token(b, e, p, "Extend") then
        code_of(4)
    else if scan_token(b, e, p, "ZWJ") then
        code_of(5)
    else if scan_token(b, e, p, "Regional_Indicator") then
        code_of(6)
    else if scan_token(b, e, p, "Prepend") then
        code_of(7)
    else if scan_token(b, e, p, "SpacingMark") then
        code_of(8)
    else if scan_token(b, e, p, "L") then
        code_of(9)
    else if scan_token(b, e, p, "V") then
        code_of(10)
    else if scan_token(b, e, p, "T") then
        code_of(11)
    else if scan_token(b, e, p, "LV") then
        code_of(12)
    else if scan_token(b, e, p, "LVT") then
        code_of(13)
    else if scan_token(b, e, p, "Other") then
        code_of(0)
    else
        code_invalid()

fun conjunct_value{n,e,a:nat | a <= e; e <= n}(b: !BufN(n), e: int(e), at: int(a)): PropertyCode =
    if scan_token(b, e, at, "Consonant") then
        code_of(1)
    else if scan_token(b, e, at, "Extend") then
        code_of(2)
    else if scan_token(b, e, at, "Linker") then
        code_of(3)
    else if scan_token(b, e, at, "None") then
        code_of(0)
    else
        code_invalid()

fun conjunct_code{n,e,p:nat | p <= e; e <= n}(b: !BufN(n), e: int(e), p: int(p)): PropertyCode =
    if not(scan_token(b, e, p, "InCB")) then
        code_of(~1)
    else let
        val semi = scan_find(b, e, p, 59)
    in
        if semi < e then
            conjunct_value(b, e, scan_blank(b, e, semi + 1))
        else
            code_invalid()
    end

fun property_code{n,e,p:nat | p <= e; e <= n}(
    kind: PropertySource,
    b: !BufN(n),
    e: int(e),
    p: int(p)
): PropertyCode =
    case+ kind of
    | GraphemeSource() => grapheme_code(b, e, p)
    | ConjunctSource() => conjunct_code(b, e, p)
    | PictographicSource() =>
        if scan_token(b, e, p, "Extended_Pictographic") then
            code_of(1)
        else
            code_of(~1)

fun property_factor(kind: PropertySource): int =
    case+ kind of
    | GraphemeSource() => 1
    | ConjunctSource() => 16
    | PictographicSource() => 64

fun range_field{n,e,q:nat | q <= e; e <= n}(
    b: !BufN(n),
    e: int(e),
    q: int(q),
    first: int,
    last: int
): CodeRange(e) = let
    val semi = scan_find(b, e, q, 59)
in
    if semi < e then let
        val field = scan_blank(b, e, semi + 1)
    in
        @{first = first, last = last, field = field, valid = true}
    end else
        @{first = first, last = last, field = e, valid = false}
end

(* "first[..last] ; field" inside the line [p, e). *)
fun read_range{n,e,p:nat | p <= e; e <= n}(b: !BufN(n), e: int(e), p: int(p)): CodeRange(e) = let
    val @(first, q) = scan_hex(b, e, p, 0)
in
    if scan_byte(b, e, q) = 46 then (
        if q + 2 <= e then let
            val @(last, r) = scan_hex(b, e, q + 2, 0)
        in
            range_field(b, e, r, first, last)
        end else
            @{first = first, last = first, field = e, valid = false}
    ) else
        range_field(b, e, q, first, first)
end

fun fill_range{c,n,cp:nat | cp + n <= 1114112; 4456448 <= c} .<n>. (
    n: int(n),
    dense: !BufN(c),
    cp: int(cp),
    value: int
): void =
    if n > 0 then let
        val old = bufn_get32(dense, cp)
        val () = bufn_set32(dense, cp, airlock_int(old + value))
    in
        fill_range(n - 1, dense, cp + 1, value)
    end else
        ()

(* The scalar span is parsed once: past this test every code point is a scalar. *)
fun fill_span{c:nat | 4456448 <= c}(dense: !BufN(c), first: int, last: int, value: int): bool = let
    val [f:int] f = airlock_int(first)
    val [l:int] l = airlock_int(last)
in
    if f >= 0 then (
        if l >= f then (
            if l <= 1114111 then let
                val () = fill_range(l - f + 1, dense, f, value)
            in
                true
            end else
                false
        ) else
            false
    ) else
        false
end

fun parse_ranged{n,e,f,c:nat | f <= e; e <= n; 4456448 <= c}(
    kind: PropertySource,
    b: !BufN(n),
    e: int(e),
    field: int(f),
    first: int,
    last: int,
    dense: !BufN(c)
): bool = let
    val code = property_code(kind, b, e, field)
in
    if not(code.valid) then
        false
    else if code.value < 0 then (
        if first >= 0 andalso last >= first andalso last <= UNICODE_MAX_SCALAR then
            true
        else
            false
    ) else
        fill_span(dense, first, last, code.value * property_factor(kind))
end

fun parse_row{n,e,p,c:nat | p <= e; e <= n; 4456448 <= c}(
    kind: PropertySource,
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
        val r = read_range(b, e, p)
    in
        if r.valid then
            parse_ranged(kind, b, e, r.field, r.first, r.last, dense)
        else
            false
    end

fun parse_lines{n,m,p,c:nat | p <= m; m <= n; 4456448 <= c} .<m-p>. (
    kind: PropertySource,
    b: !BufN(n),
    m: int(m),
    p: int(p),
    dense: !BufN(c)
): bool =
    if p < m then let
        val finish = scan_find(b, m, p, 10)
        val start = scan_blank(b, finish, p)
    in
        if parse_row(kind, b, finish, start, dense) then (
            if finish < m then
                parse_lines(kind, b, m, finish + 1, dense)
            else
                true
        ) else
            false
    end else
        true

fun load_text{n,c:nat | 4456448 <= c}(
    kind: PropertySource,
    b: !BufN(n),
    dense: !BufN(c)
): bool = let
    val m = bufn_len(b)
in
    if m > SCRIPT_TOOL_INPUT_LIMIT then
        false
    else
        parse_lines(kind, b, m, 0, dense)
end

fun load_property{c:nat | 4456448 <= c}(kind: PropertySource, path: string, dense: !BufN(c)): bool =
    case+ text_file_read(path) of
    | ~TextFileError(code) => false
    | ~TextFile(b0) => let
            val b = buf_index_open(b0)
            val ok = load_text(kind, b, dense)
            val () = bufn_free(b)
        in
            ok
        end

fun emit_range(output: &Buf >> Buf, first: int, last: int, value: int, count: int): void = let
    val at = (3 + (count * 3))
    val () = word_put(output, at, first)
    val () = word_put(output, at + 1, last)
in
    word_put(output, at + 2, value)
end

fun compress{c,n,cp:nat | cp + n <= 1114112; 4456448 <= c} .<n>. (
    n: int(n),
    dense: !BufN(c),
    cp: int(cp),
    start: int,
    previous: int,
    output: &Buf >> Buf,
    count: int
): int =
    if n = 0 then let
        val () = emit_range(output, start, cp - 1, previous, count)
    in
        (count + 1)
    end else let
        val value = bufn_get32(dense, cp)
    in
        if value = previous then
            compress(n - 1, dense, cp + 1, start, previous, output, count)
        else let
            val () = emit_range(output, start, cp - 1, previous, count)
        in
            compress(n - 1, dense, cp + 1, cp, value, output, count + 1)
        end
    end

fun save_database{c:nat | 4456448 <= c}(dense: !BufN(c), path: string): bool = let
    var output: Buf = buf_make(WORD16_MODULUS)
    val count = compress(1114111, dense, 1, 0, bufn_get32(dense, 0), output, 0)
    val () = word_put(output, 0, 1096106837)
    val () = word_put(output, 1, 180000)
    val () = word_put(output, 2, count)
    val size = ((3 + (count * 3)) * 4)
    val sized = buf_set_len_checked(output, int_of_llint(llint_of_any_int(size)))
    val () =
        if sized then
            ()
        else
            println!("event=unicode_compile status=failed reason=table_overflow size=", size)
    val written =
        if sized then let
            val length = buf_len(output)
        in
            fs_write_buf(path, output, length) = 1
        end else
            false
    val () = buf_free(output)
in
    written
end

fun compile_indexed{c:nat | 4456448 <= c}(dense: !BufN(c)): bool = let
    val a = load_property(GraphemeSource(), argument_at(1), dense)
    val b = load_property(ConjunctSource(), argument_at(2), dense)
    val c = load_property(PictographicSource(), argument_at(3), dense)
in
    a andalso b andalso c andalso save_database(dense, argument_at(4))
end

fun compile_database(): bool = let
    var dense: Buf = buf_make(4456448)
    val () = buf_index_var(dense)
    val () = bufn_reserve(dense, 4456448)
    val ok = compile_indexed(dense)
    val () = buf_unindex_var(dense)
    val () = buf_free(dense)
in
    ok
end

implement main0() =
    if argument_count() <> 5 then
        exit(2)
    else if compile_database() then
        ()
    else
        exit(1)
