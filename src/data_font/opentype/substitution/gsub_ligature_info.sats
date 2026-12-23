staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"

(* Validated immutable descriptor. Native lookup arrays use this query without
   constructing a heap-allocated linear table wrapper per candidate glyph. The window of count glyphs
   from start lies in the column (start < count, count <= c); the run engine holds both typed. *)
fun gsub_ligature_info_query_in{nb,c,m:nat | m <= nb}{k,s:nat | s < k; k <= c; k <= SZ_MAX}(
    b: !BufN(nb),
    info: GsubLigatureInfoOf(m),
    input: !arrayptr(natLte(65535), c),
    count: int(k),
    start: int(s),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureMatch
fun gsub_ligature_info_input_in{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    info: GsubLigatureInfoOf(m),
    glyph: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureInputBound
