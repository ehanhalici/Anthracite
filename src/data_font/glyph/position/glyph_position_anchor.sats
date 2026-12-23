staload "data_font/glyph/run/glyph_run_types.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"

typedef GlyphAnchorOffset = @{
    status = GlyphPositionStatus,
    x = GlyphCoord,
    y = GlyphCoord
}

(* Native unhinted static outlines: format 2 uses its design coordinates.
   A future hinted rasterizer must supply contour-point anchor resolution. *)
fun glyph_position_anchor_delta{nb:nat}(
    b: !BufN(nb),
    scale: GlyphScaleIn,
    mark: OtAnchorInfo,
    target: OtAnchorInfo
):<1> GlyphAnchorOffset
fun glyph_position_anchor_sample{nb:nat}(
    b: !BufN(nb),
    scale: GlyphScaleIn,
    anchor: OtAnchorInfo
):<1> GlyphAnchorOffset
fun glyph_position_anchor_attach{nb:nat}{n:nat}(
    b: !BufN(nb),
    scale: GlyphScaleIn,
    cache: !GlyphPositionCache(n),
    cross: GlyphCoordinate,
    node: GlyphNode(n),
    parent: GlyphLinkId,
    mark: OtAnchorSlot,
    target: OtAnchorSlot
):<1> GlyphPositionStatus
