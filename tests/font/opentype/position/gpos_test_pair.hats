(* Test holder of a bound pair-positioning subtable (see gpos_test_single.hats). *)
#include "./../../../support/test_compare.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pairs.sats"
#include "font/opentype/tables/opentype_doors.hats"

datavtype TestPair =
    {m:nat} TestPair of (int(m), GposPairsOf(m))

datavtype TestPairRead =
      TestPairAccepted of TestPair
    | TestPairRejected of OtError

fun test_pair_wrap{nb:nat}(b: !BufN(nb), r: GposPairBoundRead(nb)): TestPairRead =
    case+ r of
    | ~PairBoundRejected(e) => TestPairRejected(e)
    | ~PairBoundAccepted(t) => TestPairAccepted(TestPair(bufn_capacity(b), t))

(* A count outside 1..65535 is a glyph-domain rejection: the subtable parse takes a proven count. *)
fun test_pair_read{nb:nat}(b: !BufN(nb), span: OtSpan, glyphs: int): TestPairRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then
        test_pair_wrap(b, gpos_pair_parse_bound(b, span, g))
    else
        TestPairRejected(ot_error(OtGlyphDomain(), span))
end

fun test_pair_parse(b: !Buf, span: OtSpan, glyphs: int): TestPairRead = let
    val () = buf_index_borrow(b)
    val r = test_pair_read(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun test_pair_query_bound{nb,m:nat}(
    b: !BufN(nb),
    m: int(m),
    t: !GposPairsOf(m),
    first: int,
    second: int
): GposPairView = let
    val g0 = ot_glyph_domain_of(first)
    val g1 = ot_glyph_domain_of(second)
in
    if not(ieq(g0, first) andalso ieq(g1, second)) then
        @{
            matched = false,
            first = ot_value_zero(),
            second = ot_value_zero(),
            progress = PairContinueSecond()
        }
    else if m <= bufn_capacity(b) then
        gpos_pair_query_bound(b, t, g0, g1)
    else
        @{
            matched = false,
            first = ot_value_zero(),
            second = ot_value_zero(),
            progress = PairContinueSecond()
        }
end

fun test_pair_query(b: !Buf, t: !TestPair, first: int, second: int): GposPairView = let
    val () = buf_index_borrow(b)
    val+ TestPair(m, inner) = t
    val r = test_pair_query_bound(b, m, inner, first, second)
    val () = buf_unindex_borrow(b)
in
    r
end

fun test_pair_dispose(t: TestPair): void = let
    val+ ~TestPair(m, inner) = t
in
    gpos_pair_dispose_of(inner)
end
