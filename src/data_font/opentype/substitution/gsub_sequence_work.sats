staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"

fun gsub_sequences_parse_work{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubSequenceBoundRead(kind, nb)
fun gsub_alternate_select_info_in{n,m:nat | m <= n}(
    b: !BufN(n),
    info: GsubSequenceInfoOf(m),
    glyph: natLte(65535),
    choice: int
):<1> GsubSingleResult
fun gsub_sequences_validate{kind:int}(
    b: !Buf,
    info: GsubSequenceInfo,
    domain: GsubSequenceDomain(kind),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError)
(* The same over the indexed image: a bound subtable is read with no comparison against it, and a
   slot below the count (the slot of a covered glyph: the coverage total is the count) is a proven read. *)
fun gsub_sequence_child_in{n,m,c,i:nat | m <= n; i < c}(
    b: !BufN(n),
    info: GsubSequenceInfoAt(m, c),
    index: int(i)
):<1> OtChild
fun gsub_sequences_query_info_in{n,m:nat | m <= n}(
    b: !BufN(n),
    info: GsubSequenceInfoOf(m),
    glyph: int
):<1> GsubSequenceView
fun gsub_sequences_validate_in{n,m:nat | m <= n}{kind:int}(
    b: !BufN(n),
    info: GsubSequenceInfoOf(m),
    domain: GsubSequenceDomain(kind),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError)
