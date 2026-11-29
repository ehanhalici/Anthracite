#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"

(* The rows were proven inside the span by the count test, so every read below is an index
   the type checker proves. *)
fun list_valid{n,o,l,c,i:nat | o + l <= n; 4 + 2 * c <= l; i <= c} .<c-i>. (
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    i: int(i),
    previous: int,
    glyphs: int
): bool =
    if i >= count then
        true
    else let
        val gid = ot_u16n(b, s, 4 + 2 * i)
    in
        if ile(gid, previous) orelse ige(gid, glyphs) then
            false
        else
            list_valid(b, s, count, i + 1, gid, glyphs)
    end

fun parse_list{n,o,l:nat | o + l <= n; 4 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int
): OtCoverageRead = let
    val count = ot_u16n(b, s, 2)
in
    if 4 + 2 * count > s.length then
        CoverageRejected(ot_error(OtBounds(), s))
    else if not(list_valid(b, s, count, 0, ~1, glyphs)) then
        CoverageRejected(ot_error(OtOrder(), s))
    else
        CoverageAccepted(@{span = s, encoding = OtList(), count = count, total = count})
end

(* The running total of the ranges, ~1 for rows out of order or outside the glyph domain,
   ~2 for a row whose start index is not the running total. *)
fun ranges_count{n,o,l,c,i:nat | o + l <= n; 4 + 6 * c <= l; i <= c}{t:nat} .<c-i>. (
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    i: int(i),
    previous: int,
    total: int(t),
    glyphs: int
): [r:int | r >= ~2] int(r) =
    if i >= count then
        total
    else let
        val row = ot_range_n(b, s, i)
        val first = row.first
        and last = row.last
    in
        if ile(first, previous) orelse ige(last, glyphs) then
            ~1
        else if last < first then
            ~1
        else if row.value != total then
            ~2
        else
            ranges_count(b, s, count, i + 1, last, total + (last - first) + 1, glyphs)
    end

fun parse_ranges{n,o,l:nat | o + l <= n; 4 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int
): OtCoverageRead = let
    val count = ot_u16n(b, s, 2)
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

fun parse_encoding{n,o,l:nat | o + l <= n; 4 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int
): OtCoverageRead =
    case+ ot_encoding_of(ot_u16n(b, s, 0)) of
    | ~None_vt() => CoverageRejected(ot_error(OtFormat(), s))
    | ~Some_vt(encoding) =>
        case+ encoding of
        | OtList() => parse_list(b, s, glyphs)
        | OtRanges() => parse_ranges(b, s, glyphs)

implement ot_coverage_parse_n(b, s, glyphs) =
    if s.length < 4 then
        CoverageRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        CoverageRejected(ot_error(OtGlyphDomain(), s))
    else
        parse_encoding(b, s, glyphs)

fun parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): OtCoverageRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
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
