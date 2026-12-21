staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"

(* The subtable bound to the image it is parsed from (m = the image's n). *)
fun gsub_reverse_parse_bound{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: OtGlyphCount
):<1> GsubReverseBoundRead(nb)
(* The query of a bound subtable: every probe is a proven read of an image of n >= m bytes, and of
   the k input words of the window (4*k <= c) from start s <= k. *)
fun gsub_reverse_match_bound{nb,m,c:nat | m <= nb; c <= SZ_MAX}{k,s:nat | s <= k; 4 * k <= c}(
    b: !BufN(nb),
    table: !GsubReverseOf(m),
    input: !BufN(c),
    count: int(k),
    start: int(s)
):<1> GsubSingleResult
fun gsub_reverse_dispose_of{m:nat}(table: GsubReverseOf(m)):<1> void
