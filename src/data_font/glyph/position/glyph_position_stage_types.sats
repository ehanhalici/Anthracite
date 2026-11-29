staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"

(* One lookup id word per planned lookup: 4*n <= c, so the stage walk reads proven words. *)
datavtype GlyphPositionStage =
    {c,n:nat | 4 * n <= c} GlyphPositionStage of (OtPositionGraph, BufN(c), GlyphSelection, int(n))

datavtype GlyphPositionStageRead =
      PositionStageAccepted of GlyphPositionStage
    | PositionStageRejected of OtError

datavtype GlyphPositionStageResult =
    PositionStageResult of (GlyphPositioned(0), GlyphPositionStatus, int, int)
