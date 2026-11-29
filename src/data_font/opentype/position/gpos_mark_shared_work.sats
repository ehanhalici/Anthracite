staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"

fun gpos_mark_coverage{n,o,l,f:nat | o + l <= n; f + 2 <= l; 12 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    field: int(f),
    glyphs: int
): OtCoverageRead
fun gpos_mark_arrays{n,o,l,a,g:nat | o + l <= n; 12 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    marks: OtCoverageInfoOf(a),
    targets: OtCoverageInfoOf(g),
    glyphs: Nat
): GposMarkHeaderRead
fun gpos_mark_records{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int,
    classes: int
): bool
