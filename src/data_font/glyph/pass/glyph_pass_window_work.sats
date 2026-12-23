staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"

(* The slots a walk of at most x slots filled: k of them (k <= x), of which the first p take part in the
   input. *)
typedef GlyphWindowRows(x:int) = [k,p:nat | k <= x; p <= k] @{
    status = GlyphWindowStatus,
    count = int(k),
    input = int(p)
}

(* The slots a span takes of a window of n slots: k of them, the input run the p from start s on
   (s + p <= k), at most the x of the span. A span that is not valid for the window takes none (k = p = 0). *)
typedef GlyphWindowTaken(n:int,x:int) = [s,k,p:nat | k <= n; s + p <= k; p <= x] @{
    start = int(s),
    count = int(k),
    input = int(p)
}

fun glyph_window_status_valid(status: GlyphWindowStatus):<> bool
fun glyph_window_span_taken{b,i,l,n:nat}{x:nat | x <= SZ_MAX}(
    span: GlyphWindowSpanOf(x),
    limits: GlyphWindowLimits(b, i, l),
    capacity: int(n)
):<> GlyphWindowTaken(n, x)
(* Turns the k filled slots around; they fit the glyph column (4*k <= c) and the node column (k <= q). *)
fun glyph_window_reverse{c:nat | c <= SZ_MAX}{q,k:nat | 4 * k <= c; k <= q}(
    glyphs: !BufN(c),
    nodes: !arrayptr(Nat, q),
    count: int(k)
):<!wrt> void
fun glyph_window_write{n,c,q,i:nat | 4 * i + 4 <= c; i < q}(
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    glyphs: !BufN(c),
    nodes: !arrayptr(Nat, q),
    index: int(i)
):<!wrt> void
(* At most maximum slots are filled, and they fit the columns (4*x <= c, x <= q). *)
fun glyph_window_back
    {nb:nat}
    {n,c:nat | c <= SZ_MAX}
    {q,x:nat | 4 * x <= c; x <= q}
    {gm:nat | gm <= nb}
(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    node: GlyphNode(n),
    maximum: int(x),
    glyphs: !BufN(c),
    nodes: !arrayptr(Nat, q),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphWindowRows(x)
(* The window slot the node is written to is the first free one: start, the back rows already filled. At most
   maximum slots (at least the node's) are filled from there, and they fit the columns (4*(s+x) <= c, s+x <= q). *)
fun glyph_window_forward
    {nb:nat}
    {n,c:nat | c <= SZ_MAX}
    {q,s,x:nat | 1 <= x; 4 * (s + x) <= c; s + x <= q}
    {gm:nat | gm <= nb}
(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    node: GlyphNode(n),
    maximum: int(x),
    inputMaximum: Nat,
    start: int(s),
    glyphs: !BufN(c),
    nodes: !arrayptr(Nat, q),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphWindowRows(x)
fun glyph_window_check{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    node: GlyphNode(n)
):<1> GlyphWindowStatus
