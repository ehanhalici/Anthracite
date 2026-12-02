staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"

(* node is a live run node id (0 or more); ~1 only in an unfilled row of a plan under construction. *)
typedef GlyphExpansion = @{
    node = int,
    view = GsubSequenceView
}

(* A plan of n rows, i of them filled. The counters only ever count down from n, so the proof of each
   step is a subtraction of naturals: n - i rows still to fill, and n - m rows that are not (yet) a
   match, m of the i filled rows being matches. added is the net growth of the run (a deletion
   shrinks it). *)
datavtype GlyphExpansionPlan(int,int) =
    {n:nat}{i:nat | i <= n}{m:nat | m <= i}{l:addr} GlyphExpansionPlan(n, i) of (
        arrayptr(GlyphExpansion, l, n),
        int(n),
        int(n - i),
        int,
        int(n - m)
    )

datavtype GlyphExpansionRead =
      {n:nat} ExpansionAccepted of GlyphExpansionPlan(n, n)
    | ExpansionRejected of GlyphPassStatus
