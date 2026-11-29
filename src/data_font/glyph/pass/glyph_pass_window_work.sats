staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"

typedef GlyphWindowRows = @{
    status = GlyphWindowStatus,
    count = int,
    input = int
}

fun glyph_window_status_valid(status: GlyphWindowStatus): bool
fun glyph_window_span_valid(span: GlyphWindowSpan, limits: OtContextLimits, capacity: int): bool
fun glyph_window_reverse{c:nat}(glyphs: !BufN(c), nodes: !BufN(c), count: int): bool
fun glyph_window_write{n,c,i:nat | 4 * i + 4 <= c}(
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    glyphs: !BufN(c),
    nodes: !BufN(c),
    index: int(i)
): void
fun glyph_window_back{nb:nat}{n,c:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    node: GlyphNode(n),
    maximum: int,
    glyphs: !BufN(c),
    nodes: !BufN(c),
    remaining: &int >> _
): GlyphWindowRows
fun glyph_window_forward{nb:nat}{n,c:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    node: GlyphNode(n),
    maximum: int,
    inputMaximum: int,
    start: int,
    glyphs: !BufN(c),
    nodes: !BufN(c),
    remaining: &int >> _
): GlyphWindowRows
fun glyph_window_check{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    node: GlyphNode(n)
): GlyphWindowStatus
