(* Test holder of a bound cursive-positioning subtable (see gpos_test_single.hats). *)
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_cursive.sats"

datavtype TestCursive =
    {m:nat} TestCursive of (int(m), GposCursiveOf(m))

datavtype TestCursiveRead =
      TestCursiveAccepted of TestCursive
    | TestCursiveRejected of OtError

fun test_cursive_wrap{nb:nat}(b: !BufN(nb), r: GposCursiveBoundRead(nb)): TestCursiveRead =
    case+ r of
    | ~CursiveBoundRejected(e) => TestCursiveRejected(e)
    | ~CursiveBoundAccepted(t) => TestCursiveAccepted(TestCursive(bufn_capacity(b), t))

fun test_cursive_parse(b: !Buf, span: OtSpan, glyphs: int): TestCursiveRead = let
    val () = buf_index_borrow(b)
    val r = test_cursive_wrap(b, gpos_cursive_parse_bound(b, span, glyphs))
    val () = buf_unindex_borrow(b)
in
    r
end

fun test_cursive_query_bound{nb,m:nat}(
    b: !BufN(nb),
    m: int(m),
    t: !GposCursiveOf(m),
    glyph: int
): GposCursiveView =
    if m <= bufn_capacity(b) then
        gpos_cursive_query_bound(b, t, glyph)
    else
        @{matched = false, entry = ot_anchor_missing(), exit = ot_anchor_missing()}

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
): GposCursivePair =
    if m <= bufn_capacity(b) then
        gpos_cursive_pair_bound(b, t, first, second)
    else
        @{matched = false, exit = ot_anchor_missing(), entry = ot_anchor_missing()}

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
