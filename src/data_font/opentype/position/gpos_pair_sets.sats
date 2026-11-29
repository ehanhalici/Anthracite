staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"

fun gpos_pair_sets_make{n:nat}(count: int(n)): GposPairSets(n, 0)
fun gpos_pair_sets_count{n,i:nat}(sets: !GposPairSets(n, i)): int(n)
fun gpos_pair_sets_filled{n,i:nat}(sets: !GposPairSets(n, i)): int(i)
fun gpos_pair_sets_append{n,i:nat | i < n}(
    sets: GposPairSets(n, i),
    value: GposPairSet
): GposPairSets(n, i + 1)
fun gpos_pair_sets_get{n,i:nat | i < n}(sets: !GposPairSets(n, n), index: int(i)): GposPairSet
fun gpos_pair_sets_dispose{n,i:nat}(sets: GposPairSets(n, i)): void
fun gpos_pair_sets_read{bn,o,l,n:nat | o + l <= bn}(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    count: int(n),
    formats: GposPairFormat,
    glyphs: int
): GposPairSetRead(n)
fun gpos_pair_table_make{n,m:nat}(count: int(n)): GposPairTable(n, m)
fun gpos_pair_table_put{n,m,i:nat | i < n}(
    table: !GposPairTable(n, m),
    index: int(i),
    value: GposPairSetOf(m)
): void
fun gpos_pair_table_get{n,m,i:nat | i < n}(
    table: !GposPairTable(n, m),
    index: int(i)
): GposPairSetOf(m)
fun gpos_pair_table_dispose{n,m:nat}(table: GposPairTable(n, m)): void
