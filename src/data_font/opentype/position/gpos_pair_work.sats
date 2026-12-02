staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"

fun gpos_pair_formats{n,o,l:nat | o + l <= n; 8 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
): GposPairFormatRead
fun gpos_pair_coverage{n,o,l,f:nat | o + l <= n; 4 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    floor: int(f),
    glyphs: int
): OtCoverageRead
fun gpos_pair_empty_class(): OtClassInfo
fun gpos_pair_info{t,x,y:nat | x <= 16; y <= 16}(
    s: OtSpan,
    c: OtCoverageInfoOf(t),
    f: GposPairFormatOf(x, y),
    glyphs: Nat
): GposPairInfoOf(t)
fun gpos_pair_explicit{n,o,l,x,y:nat | o + l <= n; 10 <= l; x <= 16; y <= 16}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    f: GposPairFormatOf(x, y)
): GposPairRead
fun gpos_pair_classes{n,o,l,x,y:nat | o + l <= n; o + l <= SZ_MAX; x <= 16; y <= 16}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    f: GposPairFormatOf(x, y)
): GposPairRead
(* The class matrix of cells q = class1 * class2 records of the format, from byte 16 to the floor, all
   inside the table: the cache of the table has two values for each cell. *)
fun gpos_pair_matrix
    {bn,o,l,x,y,q,fl:nat |
        o + l <= bn;
        o + l <= SZ_MAX;
        16 <= fl;
        fl <= l;
        q + 16 <= l;
        x <= 16;
        y <= 16
    }
(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    info: GposPairInfo,
    f: GposPairFormatOf(x, y),
    cells: int(q),
    floor: int(fl)
): GposPairRead
(* The value-row total after one more set of count records: the one sum of the sets' row total, which
   no type bounds (the capacity test that follows is a run-time one), so it stays checked. *)
fun gpos_pair_total_next(total: Nat, count: natLte(65535)): Nat
fun gpos_pair_set_glyphs{bn,o,l,c,z:nat | o + l <= bn; o + l <= SZ_MAX; z <= 34}(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    count: int(c),
    stride: int(z),
    glyphs: int
): bool
fun gpos_pair_set_values{bn,n,i:nat | i <= n}(
    b: !BufN(bn),
    set: GposPairSet,
    f: GposPairFormat,
    cache: OtValueCache(n, i)
): GposPairPartial(n)
fun gpos_pair_set_ingest{bn,n,m:nat}(
    b: !BufN(bn),
    info: GposPairInfoOf(n),
    sets: GposPairSets(n, n),
    count: int(m)
): GposPairRead
(* The candidate among the left (from lo) whose glyph word is the glyph, or ~1: the set is sorted by
   glyph and its records are stride + 2 bytes after the count word. *)
fun gpos_pair_search
    {k,lo,c,nb,o,l,z:nat | lo + k <= c; c <= 65535; o + l <= nb; o + l <= SZ_MAX; z <= 32}
(
    left: int(k),
    b: !BufN(nb),
    span: OtSpanAt(o, l),
    stride: int(z),
    glyph: int,
    lo: int(lo),
    count: int(c)
): [i:int | ~1 <= i; i < c] int(i)
fun gpos_pair_missing(): GposPairView
fun gpos_pair_view{n,i:nat | i + 1 < n}(
    cache: !OtValueCache(n, n),
    index: int(i),
    progress: GposPairProgress
): GposPairView
