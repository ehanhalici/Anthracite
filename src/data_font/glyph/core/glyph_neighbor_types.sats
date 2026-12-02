staload "data_font/glyph/run/glyph_run_types.sats"

datatype GlyphTravel =
      GlyphForward
    | GlyphBackward

datatype GlyphNeighborStatus =
      NeighborFound
    | NeighborEnd
    | NeighborDomain
    | NeighborReference
    | NeighborNode

(* node is the found run node when status is NeighborFound, otherwise ~1 (no node); read status first. *)
typedef GlyphNeighbor = @{
    status = GlyphNeighborStatus,
    node = GlyphLinkId,
    core = GlyphCore
}
