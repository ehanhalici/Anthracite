#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"

(* The rows were proven inside the span by the count test, and the span inside the first SZ_MAX
   bytes by the gate, so every read below is an index the type checker proves. *)
fun list_valid
    {n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; 4 + 2 * c <= l; i <= c}
    {p,g:int}
    .<c-i>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    i: int(i),
    previous: int(p),
    glyphs: int(g)
):<1> bool =
    if i >= count then
        true
    else let
        val gid = ot_u16_at(b, s, 4 + 2 * i)
    in
        if gid <= previous then
            false
        else if gid >= glyphs then
            false
        else
            list_valid(b, s, count, i + 1, gid, glyphs)
    end

fn parse_list{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 4 <= l}{g:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int(g)
):<1> OtCoverageRead = let
    val count = ot_u16_at(b, s, 2)
in
    if 4 + 2 * count > s.length then
        CoverageRejected(ot_error(OtBounds(), s))
    else if not(list_valid(b, s, count, 0, ~1, glyphs)) then
        CoverageRejected(ot_error(OtOrder(), s))
    else
        CoverageAccepted(@{span = s, encoding = OtList(), count = count, total = count})
end

(* The running total of the ranges, ~1 for rows out of order or outside the glyph domain, ~2 for
   a row whose start index is not the running total. Every glyph a row covers lies after the
   previous row's last, so the total never passes the last glyph + 1 (the invariant t <= p + 1):
   it is a count of distinct glyphs of a 16-bit domain. *)
fun ranges_count
    {n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; 4 + 6 * c <= l; i <= c}
    {p,t,g:int | ~1 <= p; p <= 65535; 0 <= t; t <= p + 1}
    .<c-i>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    i: int(i),
    previous: int(p),
    total: int(t),
    glyphs: int(g)
):<1> [r:int | ~2 <= r; r <= 65536] int(r) =
    if i >= count then
        total
    else let
        val row = ot_range_row_at(b, s, 4, i)
        val first = row.first
        and last = row.last
    in
        if first <= previous then
            ~1
        else if last >= glyphs then
            ~1
        else if last < first then
            ~1
        else if row.value != total then
            ~2
        else
            ranges_count(b, s, count, i + 1, last, total + (last - first) + 1, glyphs)
    end

fn parse_ranges{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 4 <= l}{g:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int(g)
):<1> OtCoverageRead = let
    val count = ot_u16_at(b, s, 2)
in
    if 4 + 6 * count > s.length then
        CoverageRejected(ot_error(OtBounds(), s))
    else let
        val total = ranges_count(b, s, count, 0, ~1, 0, glyphs)
    in
        if total >= 0 then
            CoverageAccepted(@{span = s, encoding = OtRanges(), count = count, total = total})
        else if total = ~1 then
            CoverageRejected(ot_error(OtOrder(), s))
        else
            CoverageRejected(ot_error(OtCoverageIndex(), s))
    end
end

fn parse_encoding{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 4 <= l}{g:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int(g)
):<1> OtCoverageRead =
    case+ ot_encoding_of(ot_u16_at(b, s, 0)) of
    | ~None_vt() => CoverageRejected(ot_error(OtFormat(), s))
    | ~Some_vt(encoding) =>
        case+ encoding of
        | OtList() => parse_list(b, s, glyphs)
        | OtRanges() => parse_ranges(b, s, glyphs)

(* The one gate of a coverage: the span inside the image (and so the first SZ_MAX bytes), the
   glyph domain a uint16. *)
implement ot_coverage_parse_n(b, s, glyphs0) = let
    val cap = bufn_capacity(b)
    val glyphs = ot_glyph_domain_of(glyphs0)
in
    if s.length < 4 then
        CoverageRejected(ot_error(OtBounds(), s))
    else if glyphs < 1 then
        CoverageRejected(ot_error(OtGlyphDomain(), s))
    else
        parse_encoding(b, s, glyphs)
end

fn parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int):<1> OtCoverageRead = let
    val s = ot_span_lift(s0)
    val m = bufn_len(b)
in
    if ot_span_in(m, s) then
        ot_coverage_parse_n(b, s, glyphs)
    else
        CoverageRejected(ot_error(OtBounds(), s0))
end

implement ot_coverage_parse(b, s, glyphs) = let
    val () = buf_index_borrow(b)
    val r = parse_bound(b, s, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end
