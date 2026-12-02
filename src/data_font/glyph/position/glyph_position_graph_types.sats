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

(* depth counts the path slots a descent claimed: never negative and never above the node count n. *)
typedef GlyphPositionPathStep(n:int) = [d:nat | d <= n] @{
    status = GlyphPositionStatus,
    depth = int(d)
}

datavtype GlyphPositionGraph(int) =
    {n:nat}{a,b,c:addr} GlyphPositionGraph(n) of (
        int(n),
        arrayptr(GlyphPositionOrigin, a, n),
        arrayptr(GlyphPositionVisit, b, n),
        arrayptr(GlyphLink(n), c, n)
    )
