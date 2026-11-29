staload "mem.sats"

datatype PairFixture =
      GlyphPairs
    | ClassPairs
    | ZeroPairs
    | DevicePairs
    | AbsentSecond

fun gpos_pair_fixture(which: PairFixture): Buf
fun gpos_pair_test_matches(): [ne:nat] int(ne)
fun gpos_pair_test_errors(): [ne:nat] int(ne)
fun gpos_pair_test_stress(): [ne:nat] int(ne)
fun gpos_pair_test_font(path: string): [ne:nat] int(ne)
