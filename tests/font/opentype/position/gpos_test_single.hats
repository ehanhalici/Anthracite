(* Test holder of a bound single-positioning subtable: the subtable of the library is bound to the
   image it was parsed from; the test keeps that image length beside it and compares it once per query. *)
#include "./../../../support/test_compare.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_single.sats"
#include "font/opentype/tables/opentype_doors.hats"

datavtype TestSingle =
    {m:nat} TestSingle of (int(m), GposSingleOf(m))

datavtype TestSingleRead =
      TestSingleAccepted of TestSingle
    | TestSingleRejected of OtError

fun test_single_wrap{nb:nat}(b: !BufN(nb), r: GposSingleBoundRead(nb)): TestSingleRead =
    case+ r of
    | ~PositionSingleBoundRejected(e) => TestSingleRejected(e)
    | ~PositionSingleBoundAccepted(t) => TestSingleAccepted(TestSingle(bufn_capacity(b), t))

(* A count outside 1..65535 is a glyph-domain rejection: the subtable parse takes a proven count. *)
fun test_single_read{nb:nat}(b: !BufN(nb), span: OtSpan, glyphs: int): TestSingleRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then
        test_single_wrap(b, gpos_single_parse_bound(b, span, g))
    else
        TestSingleRejected(ot_error(OtGlyphDomain(), span))
end

fun test_single_parse(b: !Buf, span: OtSpan, glyphs: int): TestSingleRead = let
    val () = buf_index_borrow(b)
    val r = test_single_read(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun test_single_query_bound{nb,m:nat}(
    b: !BufN(nb),
    m: int(m),
    t: !GposSingleOf(m),
    glyph: int
): GposSingleView = let
    val g0 = ot_glyph_domain_of(glyph)
in
    if not(ieq(g0, glyph)) then
        @{matched = false, value = ot_value_zero()}
    else if m <= bufn_capacity(b) then
        gpos_single_query_bound(b, t, g0)
    else
        @{matched = false, value = ot_value_zero()}
end

fun test_single_query(b: !Buf, t: !TestSingle, glyph: int): GposSingleView = let
    val () = buf_index_borrow(b)
    val+ TestSingle(m, inner) = t
    val r = test_single_query_bound(b, m, inner, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

fun test_single_dispose(t: TestSingle): void = let
    val+ ~TestSingle(m, inner) = t
in
    gpos_single_dispose_of(inner)
end
