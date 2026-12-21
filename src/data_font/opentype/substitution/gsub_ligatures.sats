staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"

(* The subtable bound to the image it is parsed from (m = the image's n). *)
fun gsub_ligatures_parse_bound{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: OtGlyphCount
):<1> GsubLigatureBoundRead(nb)
