staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"

datatype GlyphPositionVisit =
      PositionFresh
    | PositionVisiting
    | PositionResolved

typedef GlyphPositionGraphMode = @{
    final = bool,
    direction = GlyphPositionDirection
}

typedef GlyphPositionOrigin = @{
    x = llint,
    y = llint
}

(* depth counts the path slots a descent claimed; it is never negative. *)
typedef GlyphPathDepth = [d:nat] int(d)

typedef GlyphPositionPathStep = @{
    status = GlyphPositionStatus,
    node = GlyphLinkId,
    depth = GlyphPathDepth
}

datavtype GlyphPositionGraph(int) =
    {n:nat}{a,b,c:addr} GlyphPositionGraph(n) of (
        int(n),
        arrayptr(GlyphPositionOrigin, a, n),
        arrayptr(GlyphPositionVisit, b, n),
        arrayptr(GlyphLink(n), c, n)
    )
