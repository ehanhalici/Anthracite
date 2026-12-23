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
(* The glyph at an index of a view of the image: a glyph ID is 0..65535. *)
fun gsub_sequence_glyph_n{nb,n,i:nat | i < n}(
    b: !BufN(nb),
    view: GsubSequenceViewIn(nb, n),
    index: int(i)
):<1> [r:nat | r <= 65535] int(r)
