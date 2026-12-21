staload "data_font/glyph/position/glyph_position_types.sats"

(* The run after a schedule: how it went, the rows applied and the matches (0 and 0 unless ready). *)
datavtype GlyphPositionStageResult =
    PositionStageResult of (GlyphPositioned(0), GlyphPositionStatus, Nat, Nat)
