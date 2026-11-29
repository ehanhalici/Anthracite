#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/nat_ix.hats"
#include "foundation/checked_ix.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
staload "data_text/unicode/unicode_property.sats"

implement property_domain_code(domain) =
    case+ domain of
    | WordProperty() => 1
    | BidiProperty() => 2
    | JoiningProperty() => 3
    | LineProperty() => 4
    | EastAsianProperty() => 5
    | CategoryProperty() => 6
    | ScriptProperty() => 7
    | IgnorableProperty() => 8
    | ModifierMarkProperty() => 9

implement property_domain_max(domain) =
    case+ domain of
    | WordProperty() => 18
    | BidiProperty() => 22
    | JoiningProperty() => 5
    | LineProperty() => 48
    | EastAsianProperty() => 5
    | CategoryProperty() => 29
    | ScriptProperty() => SIGNED_INT_MAX_VALUE
    | IgnorableProperty() => 1
    | ModifierMarkProperty() => 1

fun lower(c: int): bool = ige(c, 97) andalso ile(c, 122)

fun script_value_valid(value: int): bool =
    ige(idiv(value, 16777216), 65)
        andalso ile(idiv(value, 16777216), 90)
        andalso lower(imod(idiv(value, WORD16_MODULUS), 256))
        andalso lower(imod(idiv(value, 256), 256))
        andalso lower(imod(value, 256))

implement property_serialized_value_valid(domain, value) =
    if ilt(value, 0) orelse igt(value, property_domain_max(domain)) then
        false
    else
        case+ domain of
        | ScriptProperty() => script_value_valid(value)
        | IgnorableProperty() => true
        | ModifierMarkProperty() => true
        | WordProperty() => true
        | BidiProperty() => true
        | JoiningProperty() => true
        | LineProperty() => true
        | EastAsianProperty() => true
        | CategoryProperty() => true

fun header_valid{kind:int}{c:nat}(b: !BufN(c), domain: PropertyDomain(kind)): bool =
    if bufn_capacity(b) < 16 then
        false
    else let
        val size = bufn_len(b)
        val count = bufn_get32(b, 3)
    in
        ige(size, 16)
            andalso ieq(bufn_get32(b, 0), PROPERTY_MAGIC)
            andalso ieq(bufn_get32(b, 1), PROPERTY_VERSION)
            andalso ieq(bufn_get32(b, 2), property_domain_code(domain))
            andalso igt(count, 0)
            andalso ieq(imod(isub(size, 16), 12), 0)
            andalso ieq(count, idiv(isub(size, 16), 12))
    end

fun header_count{c:nat}(b: !BufN(c)): int =
    if bufn_capacity(b) < 16 then
        0
    else
        bufn_get32(b, 3)

fun reject_map{kind:int}(b: Buf, error: PropertyError): PropertyLoad(kind) = let
    val () = buf_free(b)
in
    PropertyRejected(error)
end

(* ---- indexed table: capacity c covers header, n ranges and the dense array ---- *)
(* Range r of n: words 4+3r (first), 5+3r (last), 6+3r (value). *)
fun range_word{c,n:nat | 16 + 12 * n <= c}{r:nat | r < n}{f:nat | f < 3}(
    b: !BufN(c),
    count: int(n),
    r: int(r),
    field: int(f)
): int = bufn_get32(b, 4 + 3 * r + field)

fun ranges_valid{c,n:nat | 16 + 12 * n <= c}{r:nat | r <= n}{kind:int} .<n-r>. (
    b: !BufN(c),
    count: int(n),
    r: int(r),
    expected: int,
    domain: PropertyDomain(kind)
): bool =
    if r >= count then
        ieq(expected, UNICODE_SCALAR_LIMIT)
    else let
        val first = range_word(b, count, r, 0)
        val last = range_word(b, count, r, 1)
        val value = range_word(b, count, r, 2)
    in
        if ine(first, expected)
            orelse ilt(last, first)
            orelse ige(last, UNICODE_SCALAR_LIMIT)
            orelse not(property_serialized_value_valid(domain, value))
        then
            false
        else
            ranges_valid(b, count, r + 1, iadd(last, 1), domain)
    end

(* Dense slots [first, last] (clipped to the dense array) take value. *)
fun dense_span
    {c,n:nat | 16 + 12 * n + 4 * UNICODE_DENSE_SCALARS <= c}
    {s:nat | s <= UNICODE_DENSE_SCALARS}
    .<UNICODE_DENSE_SCALARS-s>.
(b: !BufN(c), count: int(n), s: int(s), last: int, value: int): void =
    if s < UNICODE_DENSE_SCALARS then (
        if s <= last then let
            val () = bufn_set32(b, 4 + 3 * count + s, value)
        in
            dense_span(b, count, s + 1, last, value)
        end else
            ()
    ) else
        ()

(* Ranges are validated contiguous from 0, so every dense slot gets written. *)
fun dense_fill{c,n:nat | 16 + 12 * n + 4 * UNICODE_DENSE_SCALARS <= c}{r:nat | r <= n} .<n-r>. (
    b: !BufN(c),
    count: int(n),
    r: int(r)
): void =
    if r >= count then
        ()
    else let
        val first = airlock_int(range_word(b, count, r, 0))
    in
        if first < 0 then
            ()
        else if first >= UNICODE_DENSE_SCALARS then
            ()
        else let
            val () =
                dense_span(b, count, first, range_word(b, count, r, 1), range_word(b, count, r, 2))
        in
            dense_fill(b, count, r + 1)
        end
    end

fun grown{n:nat}(b0: Buf, count: int(n)): Buf = let
    var b: Buf = b0
    val bytes = (4 + 3 * count + UNICODE_DENSE_SCALARS) * WORD32_BYTES
    val () = buf_extend(b, bytes)
in
    b
end

fun indexed_load{kind:int}{c,n:nat}(
    table: BufN(c),
    count: int(n),
    domain: PropertyDomain(kind)
): PropertyLoad(kind) =
    if bufn_capacity(table) >= 16 + 12 * count + 4 * UNICODE_DENSE_SCALARS then (
        if ranges_valid(table, count, 0, 0, domain) then let
            val () = dense_fill(table, count, 0)
        in
            PropertyLoaded(PropertyMap(table, count))
        end else
            reject_map(buf_index_close(table), @{failure = PropertyRanges(), code = 0})
    ) else
        reject_map(buf_index_close(table), @{failure = PropertyRanges(), code = 0})

implement property_parse(b, domain) = let
    val [c0:int] raw = buf_index_open(b)
in
    if not(header_valid(raw, domain)) then
        reject_map(buf_index_close(raw), @{failure = PropertyHeader(), code = 0})
    else let

    in
        case+ nat_ix(header_count(raw)) of
        | ~Some_vt(count) => let
                val [c:int] table = buf_index_open(grown(buf_index_close(raw), count))
            in
                indexed_load(table, count, domain)
            end
        | ~None_vt() => let
                val () =
                    println!("event=unicode_property status=rejected reason=negative_range_count")
            in
                reject_map(buf_index_close(raw), @{failure = PropertyHeader(), code = 0})
            end
    end
end

implement property_load(input, domain) =
    case+ input of
    | ~TextFileError(code) => PropertyRejected(@{failure = PropertyIo(), code = code})
    | ~TextFile(b) => property_parse(b, domain)

fun search{c,n:nat | 16 + 12 * n <= c}{low,high:nat | low <= high; high <= n} .<high-low>. (
    b: !BufN(c),
    count: int(n),
    cp: int,
    low: int(low),
    high: int(high)
): [v:nat] int(v) =
    if low >= high then
        0
    else let
        val mid = low + (high - low) / 2
    in
        let
            val first = range_word(b, count, mid, 0)
            val last = range_word(b, count, mid, 1)
        in
            if ilt(cp, first) then
                search(b, count, cp, low, mid)
            else if igt(cp, last) then
                search(b, count, cp, mid + 1, high)
            else
                checked_nat("property_value", range_word(b, count, mid, 2))
        end
    end

fun dense_value
    {c,n:nat | 16 + 12 * n + 4 * UNICODE_DENSE_SCALARS <= c}
    {s:nat | s < UNICODE_DENSE_SCALARS}
(b: !BufN(c), count: int(n), scalar: int(s)): [v:nat] int(v) =
    checked_nat("property_value", bufn_get32(b, 4 + 3 * count + scalar))

implement property_value(map, cp) = let
    val+ PropertyMap(b, count) = map
    val s = airlock_int(cp)
in
    if s >= 0 then (
        if s < UNICODE_DENSE_SCALARS then
            dense_value(b, count, s)
        else
            search(b, count, cp, 0, count)
    ) else
        search(b, count, cp, 0, count)
end

fun dense_match
    {c,n:nat | 16 + 12 * n + 4 * UNICODE_DENSE_SCALARS <= c}
    {s:nat | s <= UNICODE_DENSE_SCALARS}
    .<UNICODE_DENSE_SCALARS-s>.
(b: !BufN(c), count: int(n), scalar: int(s)): bool =
    if scalar < UNICODE_DENSE_SCALARS then
        ieq(dense_value(b, count, scalar), search(b, count, scalar, 0, count))
            andalso dense_match(b, count, scalar + 1)
    else
        true

implement property_dense_match(map) = let
    val+ PropertyMap(b, count) = map
in
    dense_match(b, count, 0)
end

implement property_dispose(map) = let
    val+ ~PropertyMap(b, count) = map
in
    bufn_free(b)
end
