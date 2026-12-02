staload "data_font/glyph/run/glyph_run_types.sats"

datatype GlyphMaskKind =
      GlyphAll
    | GlyphMasked

typedef GlyphSelection = @{
    kind = GlyphMaskKind,
    mask = uint
}

datatype GlyphPassStatus =
      GlyphPassApplied
    | GlyphPassDomain
    | GlyphPassReference
    | GlyphPassCapacity

(* One node's contribution to a count: it matched or it did not. *)
typedef GlyphBit = [i:nat | i <= 1] int(i)

typedef GlyphPassWalk = @{
    status = GlyphPassStatus,
    matches = int
}

datavtype GlyphPassResult(phase:int) =
    GlyphPassResult(phase) of (GlyphRun(phase), GlyphPassStatus, int, int)
