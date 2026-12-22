(* Test holder of a bound cursive-positioning subtable (see gpos_test_single.hats). *)
#include "./../../../support/test_compare.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_cursive.sats"
#include "font/opentype/tables/opentype_doors.hats"

datavtype TestCursive =
    {m:nat} TestCursive of (int(m), GposCursiveOf(m))

datavtype TestCursiveRead =
      TestCursiveAccepted of TestCursive
    | TestCursiveRejected of OtError

fun test_cursive_wrap{nb:nat}(b: !BufN(nb), r: GposCursiveBoundRead(nb)): TestCursiveRead =
    case+ r of
    | ~CursiveBoundRejected(e) => TestCursiveRejected(e)
    | ~CursiveBoundAccepted(t) => TestCursiveAccepted(TestCursive(bufn_capacity(b), t))

(* A count outside 1..65535 is a glyph-domain rejection: the subtable parse takes a proven count. *)
fun test_cursive_read{nb:nat}(b: !BufN(nb), span: OtSpan, glyphs: int): TestCursiveRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then
        test_cursive_wrap(b, gpos_cursive_parse_bound(b, span, g))
    else
        TestCursiveRejected(ot_error(OtGlyphDomain(), span))
end

fun test_cursive_parse(b: !Buf, span: OtSpan, glyphs: int): TestCursiveRead = let
    val () = buf_index_borrow(b)
    val r = test_cursive_read(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun test_cursive_query_bound{nb,m:nat}(
    b: !BufN(nb),
    m: int(m),
    t: !GposCursiveOf(m),
    glyph: int
): GposCursiveView = let
    val g0 = ot_glyph_domain_of(glyph)
in
    if not(ieq(g0, glyph)) then
        @{matched = false, entry = ot_anchor_missing(), exit = ot_anchor_missing()}
    else if m <= bufn_capacity(b) then
        gpos_cursive_query_bound(b, t, g0)
    else
        @{matched = false, entry = ot_anchor_missing(), exit = ot_anchor_missing()}
end

fun test_cursive_query(b: !Buf, t: !TestCursive, glyph: int): GposCursiveView = let
    val () = buf_index_borrow(b)
    val+ TestCursive(m, inner) = t
    val r = test_cursive_query_bound(b, m, inner, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

fun test_cursive_pair_bound{nb,m:nat}(
    b: !BufN(nb),
    m: int(m),
    t: !GposCursiveOf(m),
    first: int,
    second: int
): GposCursivePair = let
    val g0 = ot_glyph_domain_of(first)
    val g1 = ot_glyph_domain_of(second)
in
    if not(ieq(g0, first) andalso ieq(g1, second)) then
        @{matched = false, exit = ot_anchor_missing(), entry = ot_anchor_missing()}
    else if m <= bufn_capacity(b) then
        gpos_cursive_pair_bound(b, t, g0, g1)
    else
        @{matched = false, exit = ot_anchor_missing(), entry = ot_anchor_missing()}
end

fun test_cursive_pair(b: !Buf, t: !TestCursive, first: int, second: int): GposCursivePair = let
    val () = buf_index_borrow(b)
    val+ TestCursive(m, inner) = t
    val r = test_cursive_pair_bound(b, m, inner, first, second)
    val () = buf_unindex_borrow(b)
in
    r
end

fun test_cursive_dispose(t: TestCursive): void = let
    val+ ~TestCursive(m, inner) = t
in
    gpos_cursive_dispose_of(inner)
end
