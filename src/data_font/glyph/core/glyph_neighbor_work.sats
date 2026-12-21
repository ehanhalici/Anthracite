staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_neighbor_types.sats"

fun glyph_neighbor_empty(status: GlyphNeighborStatus):<> GlyphNeighbor
fun glyph_neighbor_check{gm:nat}(
    metadata: !GlyphMetadataOf(gm),
    meta: &GlyphRunMeta,
    flags: OtLookupFlags,
    set: natLte(65535)
):<1> GlyphNeighborStatus
fun glyph_neighbor_search{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    metadata: !GlyphMetadataOf(gm),
    storage: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    flags: OtLookupFlags,
    set: natLte(65535),
    node: GlyphLinkId,
    travel: GlyphTravel
):<1> GlyphNeighbor
