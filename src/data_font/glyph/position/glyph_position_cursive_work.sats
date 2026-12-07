staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_anchor.sats"

typedef GlyphCursiveChange = @{
    status = GlyphPositionStatus,
    first = GlyphPosition,
    second = GlyphPosition
}

typedef GlyphCursiveStep = @{
    status = GlyphPositionStatus,
    matched = bool
}

fun glyph_position_cursive_main(
    d: GlyphPositionDirection,
    a: GlyphPosition,
    c: GlyphPosition,
    exit: GlyphAnchorOffset,
    entry: GlyphAnchorOffset
): GlyphCursiveChange
fun glyph_position_cursive_detached(p: GlyphPosition): GlyphPosition
fun glyph_position_cursive_attached(p: GlyphPosition, parent: GlyphLinkId, y: int): GlyphPosition
fun glyph_position_cursive_reverse{n:nat}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    c: !GlyphPositionCache(n),
    child: GlyphNode(n),
    parent: GlyphNode(n)
): GlyphPositionStatus
fun glyph_position_cursive_connect{n:nat}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    c: !GlyphPositionCache(n),
    flags: OtLookupFlags,
    first: GlyphNode(n),
    second: GlyphNode(n),
    delta: GlyphAnchorOffset
): GlyphPositionStatus
fun glyph_position_cursive_step{nb:nat}{m:nat | m <= nb}{n:nat}(
    b: !BufN(nb),
    t: !GposCursiveOf(m),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    f: OtLookupFlags,
    d: GlyphPositionDirection,
    first: GlyphNode(n),
    second: GlyphNode(n)
): GlyphCursiveStep
fun glyph_position_cursive_walk{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposCursiveOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    c: !GlyphPositionCache(n)
): GlyphPositionWalk
