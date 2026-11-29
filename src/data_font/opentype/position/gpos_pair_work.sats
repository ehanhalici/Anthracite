staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"

fun gpos_pair_formats{n,o,l:nat | o + l <= n; 8 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
): GposPairFormatRead
fun gpos_pair_coverage{n,o,l:nat | o + l <= n; 4 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    floor: int,
    glyphs: int
): OtCoverageRead
fun gpos_pair_empty_class(): OtClassInfo
fun gpos_pair_info{t:nat}(
    s: OtSpan,
    c: OtCoverageInfoOf(t),
    f: GposPairFormat,
    glyphs: Nat
): GposPairInfoOf(t)
fun gpos_pair_explicit{n,o,l:nat | o + l <= n; 10 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    f: GposPairFormat
): GposPairRead
fun gpos_pair_classes{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    f: GposPairFormat
): GposPairRead
fun gpos_pair_set_glyphs{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int,
    stride: int,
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
fun gpos_pair_matrix{bn:nat}(b: !BufN(bn), info: GposPairInfo): GposPairRead
fun gpos_pair_missing(): GposPairView
fun gpos_pair_view{n,i:nat | i + 1 < n}(
    cache: !OtValueCache(n, n),
    index: int(i),
    progress: GposPairProgress
): GposPairView
