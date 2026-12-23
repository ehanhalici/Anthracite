staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"

fun gpos_pair_sets_make{n:nat | n <= SZ_MAX}(count: int(n)):<1> GposPairSets(n, 0)
fun gpos_pair_sets_count{n,i:nat}(sets: !GposPairSets(n, i)):<> [n <= SZ_MAX] int(n)
fun gpos_pair_sets_filled{n,i:nat}(sets: !GposPairSets(n, i)):<> int(i)
fun gpos_pair_sets_append{n,i:nat | i < n}(
    sets: GposPairSets(n, i),
    value: GposPairSet
):<!wrt> GposPairSets(n, i + 1)
fun gpos_pair_sets_get{n,i:nat | i < n}(sets: !GposPairSets(n, n), index: int(i)):<> GposPairSet
fun gpos_pair_sets_dispose{n,i:nat}(sets: GposPairSets(n, i)):<1> void
fun gpos_pair_sets_read
    {bn,o,l,n,x,y:nat | o + l <= bn; o + l <= SZ_MAX; n <= 65535; 10 + 2 * n <= l; x <= 16; y <= 16}
(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    count: int(n),
    formats: GposPairFormatOf(x, y),
    glyphs: OtGlyphCount
):<1> GposPairSetRead(n)
fun gpos_pair_table_make{m,n,r:nat | n <= SZ_MAX}{w:int | 2 <= w; w <= 34}(
    count: int(n),
    width: int(w)
):<1> GposPairTable(m, n, r, w)
fun gpos_pair_table_put{m,n,r,i:nat | i < n}{w:int}(
    table: !GposPairTable(m, n, r, w),
    index: int(i),
    value: GposPairSetOf(m, r, w)
):<!wrt> void
fun gpos_pair_table_get{m,n,r,i:nat | i < n}{w:int}(
    table: !GposPairTable(m, n, r, w),
    index: int(i)
):<> GposPairSetOf(m, r, w)
(* The bytes of a record of the sets. *)
fun gpos_pair_table_width{m,n,r:nat}{w:int}(
    table: !GposPairTable(m, n, r, w)
):<> [2 <= w; w <= 34] int(w)
fun gpos_pair_table_dispose{m,w:int}{n,r:nat}(table: GposPairTable(m, n, r, w)):<1> void
