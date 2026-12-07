staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"

(* The subtable bound to the image it is parsed from (m = the image's n). *)
fun gsub_reverse_parse_bound{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int
): GsubReverseBoundRead(nb)
fun gsub_reverse_parse{nb:nat}(b: !BufN(nb), span: OtSpan, glyphs: int): GsubReverseRead
(* The query of a bound subtable: every probe is a proven read of an image of n >= m bytes. *)
fun gsub_reverse_match_bound{nb,m,c:nat | m <= nb}(
    b: !BufN(nb),
    table: !GsubReverseOf(m),
    input: !BufN(c),
    count: int,
    start: int
): GsubSingleResult
(* Logical uint32 input with lookup-context filtering already applied. A run
   scheduler must visit candidates from end to start for lookup type 8. *)
fun gsub_reverse_match{c:nat}(
    b: !Buf,
    table: !GsubReverse,
    input: !BufN(c),
    count: int,
    start: int
): GsubSingleResult
fun gsub_reverse_match_n{nb,c:nat}(
    b: !BufN(nb),
    table: !GsubReverse,
    input: !BufN(c),
    count: int,
    start: int
): GsubSingleResult
(* The one comparison of a holder of a bound subtable or lookup with the image it reads: a subtable bound
   to the first m bytes is read with an image of at least m. The refusal is the logged miss. *)
fun gsub_reverse_image_fits{nb,m:nat}(b: !BufN(nb), m: int(m)): bool(m <= nb)
fun gsub_reverse_image_refused(): void
fun gsub_reverse_dispose_of{m:nat}(table: GsubReverseOf(m)): void
fun gsub_reverse_dispose(table: GsubReverse): void
