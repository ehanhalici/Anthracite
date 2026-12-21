#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
#include "foundation/sorted_search.hats"
staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "data_text/unicode/unicode_scalar.sats"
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

fn lower{c:int}(c: int(c)):<> bool = c >= 97 andalso c <= 122

(* Four letters, one per byte, the first uppercase (an ISO 15924 tag). *)
fn script_value_valid{v:nat}(value: int(v)):<> bool = let
    val first = value / 16777216
in
    first >= 65
        andalso first <= 90
        andalso lower(value / WORD16_MODULUS % 256)
        andalso lower(value / 256 % 256)
        andalso lower(value % 256)
end

(* What a value within the domain's bound must be besides: a script's value is a tag. *)
fn value_shaped{kind:int}{v:nat}(domain: PropertyDomain(kind), value: int(v)):<> bool =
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

(* The comparison with 0 is the bound the checks below rely on. *)
implement property_serialized_value_valid(domain, value) =
    if value < 0 then
        false
    else if value > property_domain_max(domain) then
        false
    else
        value_shaped(domain, value)

vtypedef Scalars(l:addr,n:int) = arrayptr(UnicodeScalar, l, n)
vtypedef Values(m:int,l:addr,n:int) = arrayptr(natLte(m), l, n)

fn scalar_at{l:addr}{n,i:nat | i < n}(a: !Scalars(l, n), i: int(i)):<> UnicodeScalar =
    arrayptr_get_at<UnicodeScalar>(a, g1int2uint_int_size(i))

fn value_at{m:nat}{l:addr}{n,i:nat | i < n}(a: !Values(m, l, n), i: int(i)):<> natLte(m) =
    arrayptr_get_at<natLte(m)>(a, g1int2uint_int_size(i))

fn reject_map{kind:int}(failure: PropertyFailure):<> PropertyLoad(kind) =
    PropertyRejected(@{failure = failure, cause = IngressMalformed()})

(* ---- loading: the file's words are read once, validated, and stored in typed columns ---- *)

(* Range r of the raw table: words 4+3r (first), 5+3r (last), 6+3r (value); the length 16 + 12n
   covers them. Each range must start where the previous one ended, keep first <= last <
   UNICODE_SCALAR_LIMIT and a value of the domain; the last range ends at the limit. *)
fun ranges_load
    {kind,m:int | m >= 0}
    {c,n:nat | c <= SZ_MAX; 16 + 12 * n <= c}
    {r:nat | r <= n}
    {e:nat | e <= 1114112}
    {lf,ll,lv:addr}
    .<n-r>.
(
    raw: !BufN(c),
    domain: PropertyDomain(kind),
    limit: int(m),
    count: int(n),
    r: int(r),
    expected: int(e),
    firsts: !Scalars(lf, n),
    lasts: !Scalars(ll, n),
    values: !Values(m, lv, n)
):<!wrt> bool =
    if r >= count then
        expected = UNICODE_SCALAR_LIMIT
    else let
        val first = bufn_get32(raw, 4 + 3 * r)
        val last = bufn_get32(raw, 5 + 3 * r)
        val value = bufn_get32(raw, 6 + 3 * r)
    in
        if first != expected then
            false
        else if last < first then
            false
        else if last >= UNICODE_SCALAR_LIMIT then
            false
        else if value < 0 then
            false
        else if value > limit then
            false
        else if not(value_shaped(domain, value)) then
            false
        else let
            val () = arrayptr_set_at<UnicodeScalar>(firsts, g1int2uint_int_size(r), first)
            val () = arrayptr_set_at<UnicodeScalar>(lasts, g1int2uint_int_size(r), last)
            val () = arrayptr_set_at<natLte(m)>(values, g1int2uint_int_size(r), value)
        in
            ranges_load{kind,m}(raw, domain, limit, count, r + 1, last + 1, firsts, lasts, values)
        end
    end

(* Dense slots [s, last] (clipped to the dense array) take value. *)
fun dense_span{m:nat}{s:nat | s <= UNICODE_DENSE_SCALARS}{ld:addr} .<UNICODE_DENSE_SCALARS-s>. (
    dense: !Values(m, ld, UNICODE_DENSE_SCALARS),
    s: int(s),
    last: UnicodeScalar,
    value: natLte(m)
):<!wrt> void =
    if s >= UNICODE_DENSE_SCALARS then
        ()
    else if s <= last then let
        val () = arrayptr_set_at<natLte(m)>(dense, g1int2uint_int_size(s), value)
    in
        dense_span{m}(dense, s + 1, last, value)
    end else
        ()

(* Ranges are contiguous from 0 and sorted, so every dense slot gets written and the first range
   starting past the dense array ends the fill. *)
fun dense_fill{m:nat}{n:nat | n <= SZ_MAX}{r:nat | r <= n}{lf,ll,lv,ld:addr} .<n-r>. (
    firsts: !Scalars(lf, n),
    lasts: !Scalars(ll, n),
    values: !Values(m, lv, n),
    dense: !Values(m, ld, UNICODE_DENSE_SCALARS),
    count: int(n),
    r: int(r)
):<!wrt> void =
    if r >= count then
        ()
    else let
        val first = scalar_at(firsts, r)
    in
        if first >= UNICODE_DENSE_SCALARS then
            ()
        else let
            val () = dense_span{m}(dense, first, scalar_at(lasts, r), value_at{m}(values, r))
        in
            dense_fill{m}(firsts, lasts, values, dense, count, r + 1)
        end
    end

fn columns_free{m:nat}{n:nat}{lf,ll,lv:addr}(
    firsts: Scalars(lf, n),
    lasts: Scalars(ll, n),
    values: Values(m, lv, n),
    count: int(n)
):<1> void = let
    val () = mem_array_free<UnicodeScalar>(firsts, g1int2uint_int_size(count))
    val () = mem_array_free<UnicodeScalar>(lasts, g1int2uint_int_size(count))
in
    mem_array_free<natLte(m)>(values, g1int2uint_int_size(count))
end

fn table{kind:int}{c,n:nat | c <= SZ_MAX; 16 + 12 * n <= c; 0 < n}(
    raw: !BufN(c),
    domain: PropertyDomain(kind),
    count: int(n)
):<1> PropertyLoad(kind) = let
    val [m:int] limit = property_domain_max(domain)
    val size = g1int2uint_int_size(count)
    val firsts = mem_array_make_elt<UnicodeScalar>(size, 0)
    val lasts = mem_array_make_elt<UnicodeScalar>(size, 0)
    val values = mem_array_make_elt<natLte(m)>(size, 0)
in
    if ranges_load{kind,m}(raw, domain, limit, count, 0, 0, firsts, lasts, values) then let
        val dense = mem_array_make_elt<natLte(m)>(g1int2uint_int_size(UNICODE_DENSE_SCALARS), 0)
        val () = dense_fill{m}(firsts, lasts, values, dense, count, 0)
    in
        PropertyLoaded(PropertyMap{kind}{m}(firsts, lasts, values, dense, count))
    end else let
        val () = columns_free{m}(firsts, lasts, values, count)
    in
        reject_map(PropertyRanges())
    end
end

(* The most ranges a table of at most SZ_MAX bytes holds: (SZ_MAX - 16) / 12. *)
macdef PROPERTY_MAX_RANGES = 89478483

(* The header: the magic, the version, the domain's code, a positive range count, and a length of
   exactly the header and the ranges. *)
fn parsed{kind:int}{c,m:nat | c <= SZ_MAX; m <= c}(
    raw: !BufN(c),
    length: int(m),
    domain: PropertyDomain(kind)
):<1> PropertyLoad(kind) =
    if length < 16 then
        reject_map(PropertyHeader())
    else let
        val count = bufn_get32(raw, 3)
    in
        if bufn_get32(raw, 0) != PROPERTY_MAGIC then
            reject_map(PropertyHeader())
        else if bufn_get32(raw, 1) != PROPERTY_VERSION then
            reject_map(PropertyHeader())
        else if bufn_get32(raw, 2) != property_domain_code(domain) then
            reject_map(PropertyHeader())
        else if count <= 0 then
            reject_map(PropertyHeader())
        else if count > PROPERTY_MAX_RANGES then
            reject_map(PropertyHeader())
        else if 16 + 12 * count != length then
            reject_map(PropertyHeader())
        else
            table(raw, domain, count)
    end

implement property_parse(b, domain) = let
    val raw = buf_index_open(b)
    val result = parsed(raw, bufn_len(raw), domain)
    val () = bufn_free(raw)
in
    result
end

implement property_load(input, domain) =
    case+ input of
    | ~TextFileError(e) => PropertyRejected(@{failure = PropertyIo(), cause = e})
    | ~TextFile(b) => property_parse(b, domain)

(* ---- lookup ---- *)

(* The value of the range holding cp, 0 when none does: the ranges are sorted by scalar. *)
fn search{m:nat}{n:nat | n <= SZ_MAX}{lf,ll,lv:addr}(
    firsts: !Scalars(lf, n),
    lasts: !Scalars(ll, n),
    values: !Values(m, lv, n),
    cp: UnicodeScalar,
    count: int(n)
):<1> natLte(m) = let
    stadef fit = lam (k: int) => ROWS_HELD(k, n)

    implement bsearch_rows$order<Scalars(lf,n),Scalars(ll,n)><fit> {m,i}(
        pf | firsts,
        lasts,
        i,
        x
    ) = let
        prval ROWS_HELD() = pf
    in
        sorted_order_span(x, scalar_at(firsts, i), scalar_at(lasts, i))
    end

    val row = bsearch_rows<Scalars(lf,n),Scalars(ll,n)><fit> {n}(
        ROWS_HELD() | firsts,
        lasts,
        cp,
        0,
        count
    )
in
    if row >= 0 then value_at{m}(values, row) else 0
end

(* The value of a number that is no scalar: the domain's code 0. *)
fn unlisted{kind:int}(map: !PropertyMap(kind)):<> PropertyValue(kind) = let
    val+ PropertyMap{k}{m}(firsts, lasts, values, dense, count) = map
in
    0
end

implement property_value_of{kind}(map, cp) = let
    val+ PropertyMap{k}{m}(firsts, lasts, values, dense, count) = map
in
    if cp < UNICODE_DENSE_SCALARS then
        value_at{m}(dense, cp)
    else
        search{m}(firsts, lasts, values, cp, count)
end

implement property_value{kind}(map, cp) = let
    val s = int_of_llint(llint_of_any_int(cp))
in
    if s < 0 then
        unlisted(map)
    else if s < UNICODE_SCALAR_LIMIT then
        property_value_of(map, s)
    else
        unlisted(map)
end

fun dense_match{kind:int}{s:nat | s <= UNICODE_DENSE_SCALARS} .<UNICODE_DENSE_SCALARS-s>. (
    map: !PropertyMap(kind),
    scalar: int(s)
):<1> bool =
    if scalar < UNICODE_DENSE_SCALARS then let
        val+ PropertyMap{k}{m}(firsts, lasts, values, dense, count) = map
    in
        value_at{m}(dense, scalar) = search{m}(firsts, lasts, values, scalar, count)
            andalso dense_match(map, scalar + 1)
    end else
        true

implement property_dense_match(map) = dense_match(map, 0)

fn dense_free{m:nat}{ld:addr}(dense: Values(m, ld, UNICODE_DENSE_SCALARS)):<1> void =
    mem_array_free<natLte(m)>(dense, g1int2uint_int_size(UNICODE_DENSE_SCALARS))

implement property_dispose(map) = let
    val+ ~PropertyMap{k}{m}(firsts, lasts, values, dense, count) = map
    val () = columns_free{m}(firsts, lasts, values, count)
in
    dense_free{m}(dense)
end
