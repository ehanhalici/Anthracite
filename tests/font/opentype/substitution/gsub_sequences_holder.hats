staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
staload "font/opentype/substitution/gsub_sequences_holder.sats"

fun gsub_sequences_parse{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind)
): GsubSequencesRead(kind) =
    case+ gsub_sequences_parse_bound(b, span, glyphs, domain) of
    | ~SequencesBoundRejected(e) => SequencesRejected(e)
    | ~SequencesBoundAccepted(info) => SequencesAccepted(GsubSequences(info))

fun gsub_sequences_image_log(): GsubSequenceView = let
    val () = println!("event=sequence_query status=rejected reason=image_shorter_than_table")
in
    @{matched = false, span = @{offset = 0, length = 0}, count = 0}
end

(* The subtable was bound to the first m bytes of its image: read with fewer, it is a logged miss. *)
fun gsub_sequences_viewed{n,m:nat}(
    b: !BufN(n),
    info: GsubSequenceInfoOf(m),
    glyph: int
): GsubSequenceView =
    if info.image <= bufn_capacity(b) then
        gsub_sequences_query_info_in{n,m}(b, info, glyph)
    else
        gsub_sequences_image_log()

fun gsub_sequences_query{kind:int}(
    b: !Buf,
    table: !GsubSequences(kind),
    glyph: int
): GsubSequenceView = let
    val+ GsubSequences(info) = table
    val () = buf_index_borrow(b)
    val r = gsub_sequences_viewed(b, info, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

fun gsub_sequence_glyph{n,i:nat | i < n}(
    b: !Buf,
    view: GsubSequenceViewOf(n),
    index: int(i)
): [r:nat | r <= 65535] int(r) = let
    val () = buf_index_borrow(b)
    val r = gsub_sequence_glyph_n(b, view, index)
    val () = buf_unindex_borrow(b)
in
    r
end

fun gsub_alternate_selected{n,m:nat}(
    b: !BufN(n),
    info: GsubSequenceInfoOf(m),
    glyph: int,
    choice: int
): GsubSingleResult = let
    val g = airlock_int(glyph)
in
    if info.image <= bufn_capacity(b) then (
        if g < 0 then
            @{matched = false, glyph = g}
        else if g > 65535 then
            @{matched = false, glyph = g}
        else
            gsub_alternate_select_info_in{n,m}(b, info, g, choice)
    ) else let
        val v = gsub_sequences_image_log()
    in
        @{matched = false, glyph = g}
    end
end

(* Feature values choose a 1-based alternate, zero disables selection. *)
fun gsub_alternate_select(
    b: !Buf,
    table: !GsubSequences(3),
    glyph: int,
    choice: int
): GsubSingleResult = let
    val+ GsubSequences(info) = table
    val () = buf_index_borrow(b)
    val r = gsub_alternate_selected(b, info, glyph, choice)
    val () = buf_unindex_borrow(b)
in
    r
end

fun gsub_sequences_dispose{kind:int}(table: GsubSequences(kind)): void = let
    val+ ~GsubSequences(info) = table
in
    ()
end
