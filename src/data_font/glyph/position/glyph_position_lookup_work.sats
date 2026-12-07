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

fun glyph_position_lookup_check{gm:nat}(
    t: !OtPositionLookup,
    m: !GlyphMetadataOf(gm),
    meta: &GlyphRunMeta
): GlyphPositionStatus
fun glyph_position_lookup_single{nb:nat}{m:nat | m <= nb}{n:nat}(
    b: !BufN(nb),
    t: !GposSingleOf(m),
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    node: GlyphNode(n),
    core: &GlyphCore,
    next: GlyphLinkId
): GlyphPairStep
fun glyph_position_lookup_pair{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposPairsOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    node: GlyphNode(n),
    core: &GlyphCore,
    next: GlyphLinkId
): GlyphPairStep
fun glyph_position_lookup_cursive{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposCursiveOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    next: GlyphLinkId
): GlyphPairStep
fun glyph_position_lookup_mark{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    node: GlyphNode(n)
): GlyphMarkParent
fun glyph_position_lookup_payload{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    p: !OtPositionPayloadOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    base: GlyphLinkId
): GlyphPairStep

datavtype GlyphPositionBases(int) =
    {n:nat}{l:addr} GlyphPositionBases(n) of (arrayptr(GlyphLinkId, l, n), int(n))

fun glyph_position_bases_make{n:nat}(n: int(n)): GlyphPositionBases(n)
fun glyph_position_bases_get{k,i:nat | i < k}(bases: !GlyphPositionBases(k), i: int(i)): GlyphLinkId
fun glyph_position_bases_set{k,i:nat | i < k}(
    bases: !GlyphPositionBases(k),
    i: int(i),
    node: GlyphLinkId
): void
fun glyph_position_bases_dispose{n:nat}(bases: GlyphPositionBases(n)): void

(* Per-node parent links of one storage: every stored parent is a node below n or -1, proven when written. *)
datavtype GlyphPositionParents(int) =
    {n:nat}{l:addr} GlyphPositionParents(n) of (arrayptr(GlyphLink(n), l, n), int(n))

fun glyph_position_parents_make{n:nat}(n: int(n)): GlyphPositionParents(n)
fun glyph_position_parents_get{n:nat}(
    parents: !GlyphPositionParents(n),
    node: GlyphNode(n)
): GlyphLink(n)
fun glyph_position_parents_set{n:nat}(
    parents: !GlyphPositionParents(n),
    node: GlyphNode(n),
    parent: GlyphLink(n)
): void
fun glyph_position_parents_dispose{n:nat}(parents: GlyphPositionParents(n)): void
fun glyph_position_lookup_tables{nb:nat}{m:nat | m <= nb}{n,k:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtPositionTables(m, k, k),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    bases: !GlyphPositionBases(k)
): GlyphPairStep
fun glyph_position_lookup_refresh{nb:nat}{m:nat | m <= nb}{n,k:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtPositionTables(m, k, k),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    selection: GlyphSelection,
    bases: !GlyphPositionBases(k)
): void
fun glyph_position_lookup_walk{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtPositionLookup,
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    selection: GlyphSelection,
    d: GlyphPositionDirection
): GlyphPositionWalk
