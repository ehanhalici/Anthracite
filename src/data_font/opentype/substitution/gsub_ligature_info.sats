staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"

(* Validated immutable descriptor. Native lookup arrays use this query without
   constructing a heap-allocated linear table wrapper per candidate glyph. *)
fun gsub_ligature_info_query_in{nb,c,m:nat | m <= nb}(
    b: !BufN(nb),
    info: GsubLigatureInfoOf(m),
    input: !BufN(c),
    count: int,
    start: int,
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureMatch
fun gsub_ligature_info_input_in{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    info: GsubLigatureInfoOf(m),
    glyph: int,
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureInputBound
