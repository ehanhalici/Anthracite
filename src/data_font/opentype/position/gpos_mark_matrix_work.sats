staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"

fun gpos_mark_matrix_header{n,m,o,l:nat | m <= n; o + l <= m; m <= SZ_MAX}(
    b: !BufN(n),
    image: int(m),
    span: OtSpanAt(o, l),
    glyphs: OtGlyphCount
):<1> GposMarkMatrixHeader(m)
fun gpos_mark_matrix_validate{m,a,g:nat}(info: GposMarkInfoOf(m, a, g)):<> GposMarkMatrixHeader(m)
