staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"

(* The subtable bound to the image it is parsed from (m = the image's n). *)
fun gsub_sequences_parse_bound{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: OtGlyphCount,
    domain: GsubSequenceDomain(kind)
):<1> GsubSequenceBoundRead(kind, nb)
(* A glyph ID is 0..65535. The view is bound to the image once per read; a view outside it
   (never one a validated table produced) is logged and reads glyph 0. *)
fun gsub_sequence_glyph_n{nb,n,i:nat | i < n}(
    b: !BufN(nb),
    view: GsubSequenceViewOf(n),
    index: int(i)
):<1> [r:nat | r <= 65535] int(r)
