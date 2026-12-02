#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"

fun upper{a,b:nat | a <= 65535; b <= 65535}(a: int(a), b: int(b)): [m:nat | m <= 65535] int(m) =
    if a > b then a else b

(* The rows were proven inside the span by the count test, and the span inside the first SZ_MAX
   bytes by the gate: every read is a proven index. *)
fun list_maximum
    {n,o,l,c,i,x:nat | o + l <= n; o + l <= SZ_MAX; 6 + 2 * c <= l; i <= c; x <= 65535}
    .<c-i>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    i: int(i),
    maximum: int(x)
): [m:nat | m <= 65535] int(m) =
    if i >= count then
        maximum
    else let
        val value = ot_u16_at(b, s, 6 + 2 * i)
    in
        list_maximum(b, s, count, i + 1, upper(value, maximum))
    end

fun parse_list{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 4 <= l}{g:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int(g)
): OtClassRead =
    if s.length < 6 then
        ClassRejected(ot_error(OtBounds(), s))
    else let
        val first = ot_u16_at(b, s, 2)
        val count = ot_u16_at(b, s, 4)
    in
        if 6 + 2 * count > s.length then
            ClassRejected(ot_error(OtBounds(), s))
        else if first > glyphs then
            ClassRejected(ot_error(OtGlyphDomain(), s))
        else if count > glyphs - first then
            ClassRejected(ot_error(OtGlyphDomain(), s))
        else
            ClassAccepted(@{
                span = s,
                encoding = OtList(),
                count = count,
                first = first,
                maximum = list_maximum(b, s, count, 0, 0)
            })
    end

(* The largest class of the rows, or a sentinel: -1 for rows out of order or outside the glyph
   domain. *)
fun ranges_maximum
    {n,o,l,c,i,x:nat | o + l <= n; o + l <= SZ_MAX; 4 + 6 * c <= l; i <= c; x <= 65535}
    {pp:int | ~1 <= pp; pp <= 65535}
    {g:int}
    .<c-i>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    i: int(i),
    previous: int(pp),
    maximum: int(x),
    glyphs: int(g)
): [r:int | ~1 <= r; r <= 65535] int(r) =
    if i >= count then
        maximum
    else let
        val row = ot_range_row_at(b, s, 4, i)
        val first = row.first
        and last = row.last
        and value = row.value
    in
        if first <= previous then
            ~1
        else if last >= glyphs then
            ~1
        else if last < first then
            ~1
        else
            ranges_maximum(b, s, count, i + 1, last, upper(value, maximum), glyphs)
    end

fun parse_ranges{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 4 <= l}{g:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int(g)
): OtClassRead = let
    val count = ot_u16_at(b, s, 2)
in
    if 4 + 6 * count > s.length then
        ClassRejected(ot_error(OtBounds(), s))
    else let
        val maximum = ranges_maximum(b, s, count, 0, ~1, 0, glyphs)
    in
        if maximum < 0 then
            ClassRejected(ot_error(OtOrder(), s))
        else
            ClassAccepted(@{
                span = s,
                encoding = OtRanges(),
                count = count,
                first = 0,
                maximum = maximum
            })
    end
end

fun parse_encoding{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 4 <= l}{g:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int(g)
): OtClassRead =
    case+ ot_encoding_of(ot_u16_at(b, s, 0)) of
    | ~None_vt() => ClassRejected(ot_error(OtFormat(), s))
    | ~Some_vt(encoding) =>
        case+ encoding of
        | OtList() => parse_list(b, s, glyphs)
        | OtRanges() => parse_ranges(b, s, glyphs)

(* The one gate of a class definition: the span inside the image (and so the first SZ_MAX bytes),
   the glyph domain a uint16. *)
implement ot_classdef_parse_n(b, s, glyphs0) = let
    val cap = bufn_capacity(b)
    val glyphs = airlock_int(glyphs0)
in
    if s.length < 4 then
        ClassRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        ClassRejected(ot_error(OtGlyphDomain(), s))
    else
        parse_encoding(b, s, glyphs)
end

fun parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): OtClassRead = let
    val s = ot_span_lift(s0)
    val m = bufn_len(b)
in
    if ot_span_in(m, s) then
        ot_classdef_parse_n(b, s, glyphs)
    else
        ClassRejected(ot_error(OtBounds(), s0))
end

implement ot_classdef_parse(b, s, glyphs) = let
    val () = buf_index_borrow(b)
    val r = parse_bound(b, s, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end
