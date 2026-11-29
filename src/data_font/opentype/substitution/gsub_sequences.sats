staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"

(* The subtable bound to the image it is parsed from (m = the image's n). *)
fun gsub_sequences_parse_bound{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind)
): GsubSequenceBoundRead(kind, nb)
fun gsub_sequences_parse{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind)
): GsubSequencesRead(kind)
fun gsub_sequences_query{kind:int}(
    b: !Buf,
    table: !GsubSequences(kind),
    glyph: int
): GsubSequenceView
(* A glyph ID is 0..65535. The view is bound to the image once per read; a view outside it
   (never one a validated table produced) is logged and reads glyph 0. *)
fun gsub_sequence_glyph{n,i:nat | i < n}(
    b: !Buf,
    view: GsubSequenceViewOf(n),
    index: int(i)
): [r:nat | r <= 65535] int(r)
fun gsub_sequence_glyph_n{nb,n,i:nat | i < n}(
    b: !BufN(nb),
    view: GsubSequenceViewOf(n),
    index: int(i)
): [r:nat | r <= 65535] int(r)
(* Feature values choose a 1-based alternate, zero disables selection. *)
fun gsub_alternate_select(
    b: !Buf,
    table: !GsubSequences(3),
    glyph: int,
    choice: int
): GsubSingleResult
fun gsub_sequences_dispose{kind:int}(table: GsubSequences(kind)): void
