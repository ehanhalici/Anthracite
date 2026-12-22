staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "mem.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_lookup_graph_types.sats"
staload "data_font/glyph/position/glyph_position_lookup_workspace_types.sats"

fun glyph_position_lookup_workspace_make{n,w,l:nat | n <= SZ_MAX; w <= SZ_MAX; l <= SZ_MAX}(
    count: int(n),
    used: int(w),
    lookups: int(l),
    capacity: GlyphPositionLookupGraphCapacity
):<1> GlyphPositionLookupWorkspace(n)
fun glyph_position_lookup_workspace_dispose{n:nat}(
    workspace: GlyphPositionLookupWorkspace(n)
):<1> void
fun glyph_position_lookup_workspace_prepare{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    workspace: !GlyphPositionLookupWorkspace(n)
):<1> GlyphPositionStatus
fun glyph_position_lookup_workspace_walk{nb:nat}{gp:nat | gp <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    g: !OtPositionGraphOf(gp),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    lookup: natLte(65535),
    w: !GlyphContextWindow,
    workspace: !GlyphPositionLookupWorkspace(n),
    remaining: &WorkLeft >> WorkLeft,
    matches: &Sz >> Sz
):<1> GlyphPositionStatus
fun glyph_position_lookup_workspace_commit{n:nat}(
    workspace: !GlyphPositionLookupWorkspace(n),
    s: !GlyphStorage(n)
):<!wrt> void
