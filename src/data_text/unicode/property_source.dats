#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/source/text_source.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/property_symbols.sats"
staload "data_text/unicode/property_source.sats"

(* A field of a row: ~1 when absent or not a value of the domain. *)
typedef SourceValue = [r:int | r >= ~1] int(r)

typedef source_range = @{
    first = SourceValue,
    last = SourceValue,
    value = SourceValue
}

(* Every position below lies in a line [p, en] of the file, en <= SZ_MAX. A position just past the
   line (q + 1, q + 3) is where the scan of a missing field stops: no token fits there. *)

(* The field after the semicolon at or after p (blanks skipped), or the position past the line. *)
fn field_after{p,e:nat | p <= e; e <= SZ_MAX}(
    b: !Buf,
    p: int(p),
    en: int(e)
): [f:nat | f <= e + 1] int(f) = let
    val semicolon = text_find_span(b, p, en, 59)
in
    if semicolon + 1 <= en then
        text_skip_span(b, semicolon + 1, en)
    else
        semicolon + 1
end

fn range_with{kind:int}{q,e:nat | q <= e; e <= SZ_MAX}(
    domain: PropertyDomain(kind),
    b: !Buf,
    first: SourceValue,
    last: SourceValue,
    q: int(q),
    en: int(e)
): source_range =
    @{first = first, last = last, value = property_symbol_of(domain, b, field_after(b, q, en), en)}

(* first[..last] ; value: the range end after "..", the value after the semicolon. A ".." at the
   end of the line has no range end (0) and no field (the scan stops past the line). *)
fn source_range_of{kind:int}{p,e:nat | p <= e; e <= SZ_MAX}(
    domain: PropertyDomain(kind),
    b: !Buf,
    start: int(p),
    en: int(e)
): source_range = let
    val @(first, q) = text_hex_span(b, start, en)
in
    if buf_peek(b, q) != CHAR_DOT then
        range_with(domain, b, first, first, q, en)
    else if q + 2 <= en then let
        val @(last, r) = text_hex_span(b, q + 2, en)
    in
        range_with(domain, b, first, last, r, en)
    end else
        @{first = first, last = 0, value = property_symbol_of(domain, b, q + 3, en)}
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
    first: SourceValue,
    last: SourceValue,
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

fn apply_row{kind:int}{d:nat | 4 * 1114112 <= d}{p,e:nat | p <= e; e <= SZ_MAX}(
    domain: PropertyDomain(kind),
    b: !Buf,
    p: int(p),
    en: int(e),
    dense: !BufN(d)
): bool = let
    val row = source_range_of(domain, b, p, en)
in
    if row.value < 0 then
        false
    else if row.value > property_domain_max(domain) then
        false
    else
        assign_checked(dense, row.first, row.last, row.value)
end

fn requested{kind:int}{p,e:nat | p <= e; e <= SZ_MAX}(
    domain: PropertyDomain(kind),
    b: !Buf,
    p: int(p),
    en: int(e)
): bool =
    case+ domain of
    | IgnorableProperty() =>
        text_token_is(b, field_after(b, p, en), en, "Default_Ignorable_Code_Point")
    | ModifierMarkProperty() =>
        text_token_is(b, field_after(b, p, en), en, "Modifier_Combining_Mark")
    | ScriptProperty() => true
    | WordProperty() => true
    | BidiProperty() => true
    | JoiningProperty() => true
    | LineProperty() => true
    | EastAsianProperty() => true
    | CategoryProperty() => true

(* The default row of a "# @missing:" comment: its range starts after the 11 bytes of the mark (a
   line too short for the mark is no such comment). *)
fn missing_row{kind:int}{d:nat | 4 * 1114112 <= d}{p,e:nat | p + 11 <= e; e <= SZ_MAX}(
    domain: PropertyDomain(kind),
    b: !Buf,
    p: int(p),
    en: int(e),
    dense: !BufN(d)
): bool = let
    val start = text_skip_span(b, p + 11, en)
in
    if requested(domain, b, start, en) then
        apply_row(domain, b, start, en, dense)
    else
        true
end

fn source_row{kind:int}{d:nat | 4 * 1114112 <= d}{p,e:nat | p <= e; e <= SZ_MAX}(
    domain: PropertyDomain(kind),
    b: !Buf,
    p: int(p),
    en: int(e),
    dense: !BufN(d)
): bool =
    if p >= en then
        true
    else if p + 11 > en then (
        if buf_peek(b, p) = CHAR_HASH then
            true
        else if requested(domain, b, p, en) then
            apply_row(domain, b, p, en, dense)
        else
            true
    ) else if text_token_is(b, p, en, "# @missing:") then
        missing_row(domain, b, p, en, dense)
    else if buf_peek(b, p) = CHAR_HASH then
        true
    else if requested(domain, b, p, en) then
        apply_row(domain, b, p, en, dense)
    else
        true

(* The rows that are not valid ranges of the domain; every line ends past its start, so errors
   never pass the position. *)
fun source_lines
    {len,p,d:nat | p <= len; len <= SZ_MAX; 4 * 1114112 <= d}
    {kind:int}
    {x:nat | x <= p}
    .<len-p>.
(
    len: int(len),
    domain: PropertyDomain(kind),
    b: !Buf,
    p: int(p),
    dense: !BufN(d),
    errors: int(x)
): [r:nat] int(r) =
    if p >= len then
        errors
    else let
        val finish = text_line_span(b, p, len)
        val valid = source_row(domain, b, text_skip_span(b, p, finish), finish, dense)
        val counted = (if valid then errors else errors + 1): [y:nat | y <= p + 1] int(y)
    in
        if finish < len then
            source_lines(len, domain, b, finish + 1, dense, counted)
        else
            counted
    end

fn read_rows{kind:int}{d:nat | 4 * 1114112 <= d}(
    domain: PropertyDomain(kind),
    b: !Buf,
    dense: !BufN(d)
): PropertySourceRead = let
    val n = buf_len(b)
in
    if n <= 0 then
        PropertySourceInvalid()
    else if source_lines(n, domain, b, 0, dense, 0) = 0 then
        PropertySourceLoaded()
    else
        PropertySourceInvalid()
end

implement property_source_read(domain, input, dense) =
    case+ input of
    | ~TextFileError(code) => PropertySourceUnreadable()
    | ~TextFile(b) => let
            val read = read_rows(domain, b, dense)
            val () = buf_free(b)
        in
            read
        end
