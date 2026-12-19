staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"

(* The slots a walk filled in columns of capacity c: k of them (4*k <= c), of which the first p take part
   in the input. *)
typedef GlyphWindowRows(c:int) = [k,p:nat | 4 * k <= c; p <= k] @{
    status = GlyphWindowStatus,
    count = int(k),
    input = int(p)
}

fun glyph_window_status_valid(status: GlyphWindowStatus):<> bool
fun glyph_window_span_valid(span: GlyphWindowSpan, limits: OtContextLimits, capacity: int):<1> bool
(* Turns the k filled slots around; they fit the columns (4*k <= c). *)
fun glyph_window_reverse{c:nat | c <= SZ_MAX}{k:nat | 4 * k <= c}(
    glyphs: !BufN(c),
    nodes: !BufN(c),
    count: int(k)
):<!wrt> void
fun glyph_window_write{n,c,i:nat | 4 * i + 4 <= c}(
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    glyphs: !BufN(c),
    nodes: !BufN(c),
    index: int(i)
):<!wrt> void
fun glyph_window_back{nb:nat}{n,c:nat | c <= SZ_MAX}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    node: GlyphNode(n),
    maximum: int,
    glyphs: !BufN(c),
    nodes: !BufN(c),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphWindowRows(c)
(* The window slot the node is written to is the first free one: start, the back rows already filled. *)
fun glyph_window_forward{nb:nat}{n,c:nat | c <= SZ_MAX}{s:nat | 4 * s <= c}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    node: GlyphNode(n),
    maximum: int,
    inputMaximum: int,
    start: int(s),
    glyphs: !BufN(c),
    nodes: !BufN(c),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphWindowRows(c)
fun glyph_window_check{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    node: GlyphNode(n)
):<1> GlyphWindowStatus
