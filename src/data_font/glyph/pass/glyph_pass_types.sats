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
    (* a set, a rule or an action record of a validated context table lies outside the image *)
    | GlyphPassContextSet
    | GlyphPassContextRule
    | GlyphPassContextAction
    (* a sequence of a validated Multiple or Alternate table lies outside the image *)
    | GlyphPassSequence
    (* a ligature set, the offset of a rule or a rule of a validated table lies outside the image *)
    | GlyphPassLigatureTable
    | GlyphPassLigatureOffset
    | GlyphPassLigatureRule

(* One node's contribution to a count: it matched or it did not. *)
typedef GlyphBit = [i:nat | i <= 1] int(i)

datavtype GlyphPassResult(phase:int) =
    GlyphPassResult(phase) of (GlyphRun(phase), GlyphPassStatus, Nat, Nat)
