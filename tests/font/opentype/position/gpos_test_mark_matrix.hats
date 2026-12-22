(* Test holder of a bound mark-attachment table (see gpos_test_single.hats). *)
#include "./../../../support/test_compare.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix.sats"
#include "font/opentype/tables/opentype_doors.hats"

datavtype TestMarkMatrix(kind:int) =
    | {m:nat} TestMarkMatrix(kind) of (int(m), GposMarkMatrixOf(kind, m))

datavtype TestMarkMatrixRead(kind:int) =
      TestMarkMatrixAccepted(kind) of TestMarkMatrix(kind)
    | TestMarkMatrixRejected(kind) of OtError

fun test_mark_matrix_wrap{kind:int}{nb:nat}(
    b: !BufN(nb),
    r: GposMarkMatrixBoundRead(kind, nb)
): TestMarkMatrixRead(kind) =
    case+ r of
    | ~MarkMatrixBoundRejected(e) => TestMarkMatrixRejected(e)
    | ~MarkMatrixBoundAccepted(t) => TestMarkMatrixAccepted(TestMarkMatrix(bufn_capacity(b), t))

(* A count outside 1..65535 is a glyph-domain rejection: the subtable parse takes a proven count. *)
fun test_mark_matrix_read{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    domain: GposMarkMatrixDomain(kind)
): TestMarkMatrixRead(kind) = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then
        test_mark_matrix_wrap(b, gpos_mark_matrix_parse_bound(b, span, g, domain))
    else
        TestMarkMatrixRejected(ot_error(OtGlyphDomain(), span))
end

fun test_mark_matrix_parse{kind:int}(
    b: !Buf,
    span: OtSpan,
    glyphs: int,
    domain: GposMarkMatrixDomain(kind)
): TestMarkMatrixRead(kind) = let
    val () = buf_index_borrow(b)
    val r = test_mark_matrix_read(b, span, glyphs, domain)
    val () = buf_unindex_borrow(b)
in
    r
end

fun test_mark_matrix_query_bound{kind:int}{nb,m:nat}(
    b: !BufN(nb),
    m: int(m),
    t: !GposMarkMatrixOf(kind, m),
    mark: int,
    target: int
): GposMarkMatrixView = let
    val g0 = ot_glyph_domain_of(mark)
    val g1 = ot_glyph_domain_of(target)
in
    if not(ieq(g0, mark) andalso ieq(g1, target)) then
        @{matched = false, mark = ot_anchor_missing(), target = ot_anchor_missing(), markClass = 0}
    else if m <= bufn_capacity(b) then
        gpos_mark_matrix_query_bound(b, t, g0, g1)
    else
        @{matched = false, mark = ot_anchor_missing(), target = ot_anchor_missing(), markClass = 0}
end

fun test_mark_matrix_query{kind:int}(
    b: !Buf,
    t: !TestMarkMatrix(kind),
    mark: int,
    target: int
): GposMarkMatrixView = let
    val () = buf_index_borrow(b)
    val+ TestMarkMatrix(m, inner) = t
    val r = test_mark_matrix_query_bound(b, m, inner, mark, target)
    val () = buf_unindex_borrow(b)
in
    r
end

fun test_mark_matrix_dispose{kind:int}(t: TestMarkMatrix(kind)): void = let
    val+ ~TestMarkMatrix(m, inner) = t
in
    gpos_mark_matrix_dispose_of(inner)
end
