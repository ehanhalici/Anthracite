staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"

fun gpos_pair_formats{n,o,l:nat | o + l <= n; 8 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> GposPairFormatRead
fun gpos_pair_coverage{n,o,l,f:nat | o + l <= n; 4 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    floor: int(f),
    glyphs: int
):<1> OtCoverageRead
fun gpos_pair_info{m,t,x,y:nat | x <= 16; y <= 16}(
    image: int(m),
    s: OtSpan,
    c: OtCoverageBoundOf(m, t),
    f: GposPairFormatOf(x, y),
    glyphs: Nat
):<> GposPairInfoOf(m, t)
fun gpos_pair_explicit
    {n,m,o,l,x,y:nat | m <= n; m <= SZ_MAX; o + l <= m; 10 <= l; x <= 16; y <= 16}
(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    f: GposPairFormatOf(x, y)
):<1> GposPairBoundRead(m)
fun gpos_pair_classes{n,m,o,l,x,y:nat | m <= n; m <= SZ_MAX; o + l <= m; x <= 16; y <= 16}(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    f: GposPairFormatOf(x, y)
):<1> GposPairBoundRead(m)
(* The class matrix of cells q = class1 * class2 records of the format, from byte 16 to the floor, all
   inside the table: the cache of the table has two values for each cell. *)
fun gpos_pair_matrix
    {bn,m,o,l,x,y,q,fl:nat |
        m <= bn;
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
    info: GposPairInfo(m),
    f: GposPairFormatOf(x, y),
    cells: int(q),
    floor: int(fl)
):<1> GposPairBoundRead(m)
(* The value-row total after one more set of count records: the one sum of the sets' row total, which
   no type bounds (the capacity test that follows is a run-time one), so it stays checked. *)
fun gpos_pair_total_next(total: Nat, count: natLte(65535)):<> Nat
fun gpos_pair_set_glyphs{bn,o,l,c,z:nat | o + l <= bn; o + l <= SZ_MAX; z <= 34}(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    count: int(c),
    stride: int(z),
    glyphs: int
):<1> bool
fun gpos_pair_set_values{bn,n,i:nat | i <= n}(
    b: !BufN(bn),
    set: GposPairSet,
    f: GposPairFormat,
    cache: OtValueCache(n, i)
):<1> GposPairPartial(n)
fun gpos_pair_set_ingest{bn,im,n,m:nat | im <= bn; im <= SZ_MAX}(
    b: !BufN(bn),
    image: int(im),
    info: GposPairInfoOf(im, n),
    sets: GposPairSets(n, n),
    count: int(m)
):<1> GposPairBoundRead(im)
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
):<1> [i:int | ~1 <= i; i < c] int(i)
fun gpos_pair_missing():<> GposPairView
fun gpos_pair_view{n,i:nat | i + 1 < n}(
    cache: !OtValueCache(n, n),
    index: int(i),
    progress: GposPairProgress
):<> GposPairView
