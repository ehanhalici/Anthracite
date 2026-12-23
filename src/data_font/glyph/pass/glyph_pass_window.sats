staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "mem.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"

fun glyph_window_reverse_match{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    t: !GsubReverseOf(m),
    w: !GlyphContextWindow,
    span: GlyphWindowSpan
):<1> GsubSingleResult
fun glyph_window_make(limits: OtContextLimits):<1> GlyphWindowRead
fun glyph_window_dispose(w: GlyphContextWindow):<1> void
(* One reusable pair of native uint32 columns, allocated outside candidate
   traversal. Mask/association restrictions bound INPUT, never back/look text.
   Bytes, metadata and the borrowed run must belong to one immutable font. *)
fun glyph_window_gather{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    options: GlyphWindowSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphWindowSpan
(* A graph reuses a maximum-sized owner, but each subtable retains its own
   input/look boundary. Lookahead must not acquire another table's mask or
   ligature-affinity restrictions. *)
fun glyph_window_gather_limits{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    options: GlyphWindowSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    limits: OtContextLimits,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphWindowSpan
(* The match over a program bound to the first m bytes of the image the caller reads (m <= nb): it makes
   no comparison against the image. A match takes 1 .. x slots of the span's input run. *)
fun glyph_window_match_at{nb,m:nat | m <= nb}{kind:int}{x:nat | x <= SZ_MAX}(
    b: !BufN(nb),
    p: !OtContextProgramOf(kind, m),
    w: !GlyphContextWindow,
    span: GlyphWindowSpanOf(x)
):<1> OtContextMatchIn(kind, x)
(* Node id of input slot `sequence` of a span, or ~1 when the slot is absent or rejected (logged). *)
fun glyph_window_node(
    w: !GlyphContextWindow,
    span: GlyphWindowSpan,
    sequence: [q:int | q >= ~1] int(q)
):<1> GlyphLinkId
