staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"

(* A 16-bit glyph ID: the sum is taken modulo 65536, which for a glyph ID and a signed 16-bit delta
   is the one remainder of a non-negative number. *)
fun gsub_delta_add{g,d:int | 0 <= g; g <= 65535; ~32768 <= d; d <= 32767}(
    glyph: int(g),
    delta: int(d)
):<> [r:nat | r <= 65535] int(r)
(* Over the indexed image: the bound coverage's rows are read as proven words. *)
fun gsub_delta_valid{n,m:nat | m <= n}{d:int | ~32768 <= d; d <= 32767}(
    b: !BufN(n),
    coverage: OtCoverageBound(m),
    delta: int(d),
    glyphs: OtGlyphCount
):<1> bool
fun gsub_array_valid{n,o,l,c:nat | o + l <= n; 6 + 2 * c <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    count: int(c),
    glyphs: OtGlyphCount
):<1> bool
