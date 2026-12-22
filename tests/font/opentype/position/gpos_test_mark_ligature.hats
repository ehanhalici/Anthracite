(* Test holder of a bound mark-to-ligature table (see gpos_test_single.hats). *)
#include "./../../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature.sats"
#include "font/opentype/tables/opentype_doors.hats"

datavtype TestMarkLigature =
    {m:nat} TestMarkLigature of (int(m), GposMarkLigatureOf(m))

datavtype TestMarkLigatureRead =
      TestMarkLigatureAccepted of TestMarkLigature
    | TestMarkLigatureRejected of OtError

fun test_mark_ligature_wrap{nb:nat}(
    b: !BufN(nb),
    r: GposMarkLigatureBoundRead(nb)
): TestMarkLigatureRead =
    case+ r of
    | ~MarkLigatureBoundRejected(e) => TestMarkLigatureRejected(e)
    | ~MarkLigatureBoundAccepted(t) =>
        TestMarkLigatureAccepted(TestMarkLigature(bufn_capacity(b), t))

(* A count outside 1..65535 is a glyph-domain rejection: the subtable parse takes a proven count. *)
fun test_mark_ligature_read{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int
): TestMarkLigatureRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then
        test_mark_ligature_wrap(b, gpos_mark_ligature_parse_bound(b, span, g))
    else
        TestMarkLigatureRejected(ot_error(OtGlyphDomain(), span))
end

fun test_mark_ligature_parse(b: !Buf, span: OtSpan, glyphs: int): TestMarkLigatureRead = let
    val () = buf_index_borrow(b)
    val r = test_mark_ligature_read(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun test_mark_ligature_query_bound{nb,m:nat}(
    b: !BufN(nb),
    m: int(m),
    t: !GposMarkLigatureOf(m),
    mark: int,
    target: int,
    component: int
): GposMarkLigatureView = let
    val g0 = ot_glyph_domain_of(mark)
    val g1 = ot_glyph_domain_of(target)
    val c = airlock_int(component)
    val k = (if c < 0 then ~1 else c): [r:int | r >= ~1] int(r)
in
    if not(ieq(g0, mark) andalso ieq(g1, target)) then
        @{
            matched = false,
            mark = ot_anchor_missing(),
            target = ot_anchor_missing(),
            markClass = 0,
            components = 0
        }
    else if m <= bufn_capacity(b) then
        gpos_mark_ligature_query_bound(b, t, g0, g1, k)
    else
        @{
            matched = false,
            mark = ot_anchor_missing(),
            target = ot_anchor_missing(),
            markClass = 0,
            components = 0
        }
end

fun test_mark_ligature_query(
    b: !Buf,
    t: !TestMarkLigature,
    mark: int,
    target: int,
    component: int
): GposMarkLigatureView = let
    val () = buf_index_borrow(b)
    val+ TestMarkLigature(m, inner) = t
    val r = test_mark_ligature_query_bound(b, m, inner, mark, target, component)
    val () = buf_unindex_borrow(b)
in
    r
end

fun test_mark_ligature_dispose(t: TestMarkLigature): void = let
    val+ ~TestMarkLigature(m, inner) = t
in
    gpos_mark_ligature_dispose_of(inner)
end
