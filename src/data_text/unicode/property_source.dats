#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/nat_ix.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/property_symbols.sats"
staload "data_text/unicode/property_source.sats"

typedef source_range = @{
    first = int,
    last = int,
    value = int
}

fun source_range_of{kind:int}(
    domain: PropertyDomain(kind),
    b: !Buf,
    start: int,
    en: int
): source_range = let
    var p: int = start
    val first = text_hex(b, p, en)
    val last =
        if ieq(buf_peek(b, p), CHAR_DOT) then let
            val () = p := iadd(p, 2)
        in
            text_hex(b, p, en)
        end else
            first
    val field = text_skip_space(b, iadd(text_find_byte(b, p, en, 59), 1), en)
in
    @{first = first, last = last, value = property_symbol_of(domain, b, field, en)}
end

fun assign_range{n,p,d:nat | p + n <= 1114112; 4 * 1114112 <= d} .<n>. (
    n: int(n),
    dense: !BufN(d),
    cp: int(p),
    value: int
): void =
    if n = 0 then
        ()
    else let
        val () = bufn_set32(dense, cp, value)
    in
        assign_range(n - 1, dense, cp + 1, value)
    end

fun assign_checked{d:nat | 4 * 1114112 <= d}(
    dense: !BufN(d),
    first: [f:int] int(f),
    last: [l:int] int(l),
    value: int
): bool =
    if first >= 0 then (
        if last >= first then (
            if last < 1114112 then let
                val () = assign_range(last - first + 1, dense, first, value)
            in
                true
            end else
                false
        ) else
            false
    ) else
        false

fun apply_row{kind:int}{d:nat | 4 * 1114112 <= d}(
    domain: PropertyDomain(kind),
    b: !Buf,
    p: int,
    en: int,
    dense: !BufN(d)
): bool = let
    val row = source_range_of(domain, b, p, en)
in
    if ilt(row.value, 0) orelse igt(row.value, property_domain_max(domain)) then
        false
    else
        assign_checked(dense, airlock_int(row.first), airlock_int(row.last), row.value)
end

fun requested{kind:int}(domain: PropertyDomain(kind), b: !Buf, p: int, en: int): bool =
    case+ domain of
    | IgnorableProperty() => let
            val field = text_skip_space(b, iadd(text_find_byte(b, p, en, 59), 1), en)
        in
            text_token_is(b, field, en, "Default_Ignorable_Code_Point")
        end
    | ModifierMarkProperty() => let
            val field = text_skip_space(b, iadd(text_find_byte(b, p, en, 59), 1), en)
        in
            text_token_is(b, field, en, "Modifier_Combining_Mark")
        end
    | ScriptProperty() => true
    | WordProperty() => true
    | BidiProperty() => true
    | JoiningProperty() => true
    | LineProperty() => true
    | EastAsianProperty() => true
    | CategoryProperty() => true

fun source_row{kind:int}{d:nat | 4 * 1114112 <= d}(
    domain: PropertyDomain(kind),
    b: !Buf,
    p: int,
    en: int,
    dense: !BufN(d)
): bool =
    if ige(p, en) then
        true
    else if text_token_is(b, p, en, "# @missing:") then let
        val start = text_skip_space(b, iadd(p, 11), en)
    in
        if requested(domain, b, start, en) then
            apply_row(domain, b, start, en, dense)
        else
            true
    end else if ieq(buf_peek(b, p), CHAR_HASH) then
        true
    else if requested(domain, b, p, en) then
        apply_row(domain, b, p, en, dense)
    else
        true

fun source_lines{len,p,d:nat | p <= len; 4 * 1114112 <= d}{kind:int} .<len-p>. (
    len: int(len),
    domain: PropertyDomain(kind),
    b: !Buf,
    p: int(p),
    dense: !BufN(d),
    errors: int
): int =
    if p >= len then
        errors
    else let
        val finish = text_line_span(b, p, len)
        val valid = source_row(domain, b, text_skip_space(b, p, finish), finish, dense)
        val errors1 = iadd(errors, if valid then 0 else 1)
    in
        if finish < len then
            source_lines(len, domain, b, finish + 1, dense, errors1)
        else
            errors1
    end

fun read_rows{kind:int}{d:nat | 4 * 1114112 <= d}(
    domain: PropertyDomain(kind),
    b: !Buf,
    dense: !BufN(d)
): bool = let
    val n = buf_len(b)
in
    if igt(n, 0) then (
        case+ nat_ix(n) of
        | ~Some_vt(len) => ieq(source_lines(len, domain, b, 0, dense, 0), 0)
        | ~None_vt() => let
                val () = println!("event=property_source status=rejected reason=negative_length")
            in
                false
            end
    ) else
        false
end

fun read_dense{kind:int}{d:nat}(
    domain: PropertyDomain(kind),
    input: TextFileResult,
    dense: !BufN(d)
): bool =
    case+ input of
    | ~TextFileError(code) => false
    | ~TextFile(b) =>
        if bufn_capacity(dense) >= 4 * 1114112 then let
            val valid = read_rows(domain, b, dense)
            val () = buf_free(b)
        in
            valid
        end else let
            val () = buf_free(b)
        in
            false
        end

implement property_source_read(domain, input, dense) = let
    val () = buf_index_var(dense)
    val ok = read_dense(domain, input, dense)
    val () = buf_unindex_var(dense)
in
    ok
end
