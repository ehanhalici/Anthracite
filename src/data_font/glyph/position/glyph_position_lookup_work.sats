staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_pair_work.sats"
staload "data_font/glyph/position/glyph_position_mark_work.sats"

fun glyph_position_lookup_single{nb:nat}{m:nat | m <= nb}{n:nat}(
    b: !BufN(nb),
    t: !GposSingleOf(m),
    scale: GlyphScaleIn,
    c: !GlyphPositionCache(n),
    node: GlyphNode(n),
    core: &GlyphCore,
    next: GlyphLinkId
):<1> GlyphPairStep
fun glyph_position_lookup_pair{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposPairsOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    c: !GlyphPositionCache(n),
    f: OtLookupFlags,
    set: natLte(65535),
    selection: GlyphSelection,
    node: GlyphNode(n),
    core: &GlyphCore,
    next: GlyphLinkId
):<1> GlyphPairStep
fun glyph_position_lookup_cursive{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposCursiveOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    c: !GlyphPositionCache(n),
    f: OtLookupFlags,
    set: natLte(65535),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    next: GlyphLinkId
):<1> GlyphPairStep
fun glyph_position_lookup_mark{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    f: OtLookupFlags,
    set: natLte(65535),
    selection: GlyphSelection,
    node: GlyphNode(n)
):<1> GlyphMarkParent
fun glyph_position_lookup_payload{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    p: !OtPositionPayloadOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    c: !GlyphPositionCache(n),
    f: OtLookupFlags,
    set: natLte(65535),
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    base: GlyphLinkId
):<1> GlyphPairStep

(* Per-node parent links of one storage: every stored parent is a node below n or -1, proven when written. *)
datavtype GlyphPositionParents(int) =
    {n:nat}{l:addr} GlyphPositionParents(n) of (arrayptr(GlyphLink(n), l, n), int(n))

fun glyph_position_parents_make{n:nat | n <= SZ_MAX}(n: int(n)):<1> GlyphPositionParents(n)
fun glyph_position_parents_get{n:nat}(
    parents: !GlyphPositionParents(n),
    node: GlyphNode(n)
):<> GlyphLink(n)
fun glyph_position_parents_set{n:nat}(
    parents: !GlyphPositionParents(n),
    node: GlyphNode(n),
    parent: GlyphLink(n)
):<!wrt> void
fun glyph_position_parents_dispose{n:nat}(parents: GlyphPositionParents(n)):<1> void
