staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_sequence.sats"
staload "font/opentype/lookup_holder/ot_sequence_lookup_holder.sats"

(* A count outside 1..65535 is a glyph-domain rejection; otherwise the lookup is bound to the image. *)
fun ot_sequence_lookup_parse{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind)
): OtSequenceLookupRead(kind) = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then (
        case+ ot_sequence_lookup_parse_bound(b, span, g, domain) of
        | ~SequenceLookupBoundRejected(e) => SequenceLookupRejected(e)
        | ~SequenceLookupBoundAccepted(t) =>
            SequenceLookupAccepted(OtSequenceLookup(bufn_capacity(b), t))
    ) else
        SequenceLookupRejected(ot_error(OtGlyphDomain(), span))
end

(* The lookup was bound to the first m bytes of its image: the one comparison of a query. *)
fun ot_multiple_lookup_query_n{nb:nat}(
    b: !BufN(nb),
    lookup: !OtSequenceLookup(2),
    glyph: int
): GsubSequenceView = let
    val+ OtSequenceLookup(m, inner) = lookup
in
    if m <= bufn_capacity(b) then
        ot_multiple_lookup_query_bound(b, inner, glyph)
    else
        @{matched = false, span = @{offset = 0, length = 0}, count = 0}
end

fun ot_multiple_lookup_query(
    b: !Buf,
    lookup: !OtSequenceLookup(2),
    glyph: int
): GsubSequenceView = let
    val () = buf_index_borrow(b)
    val r = ot_multiple_lookup_query_n(b, lookup, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_alternate_lookup_query_n{nb:nat}(
    b: !BufN(nb),
    lookup: !OtSequenceLookup(3),
    glyph: int,
    choice: int
): GsubSingleResult = let
    val+ OtSequenceLookup(m, inner) = lookup
    val g = airlock_int(glyph)
in
    if m <= bufn_capacity(b) then (
        if g < 0 then
            @{matched = false, glyph = g}
        else if g > 65535 then
            @{matched = false, glyph = g}
        else
            ot_alternate_lookup_query_bound(b, inner, g, choice)
    ) else
        @{matched = false, glyph = g}
end

fun ot_alternate_lookup_query(
    b: !Buf,
    lookup: !OtSequenceLookup(3),
    glyph: int,
    choice: int
): GsubSingleResult = let
    val () = buf_index_borrow(b)
    val r = ot_alternate_lookup_query_n(b, lookup, glyph, choice)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_sequence_lookup_dispose{kind:int}(lookup: OtSequenceLookup(kind)): void = let
    val+ ~OtSequenceLookup(m, inner) = lookup
in
    ot_sequence_lookup_dispose_of(inner)
end

fun glyph_pass_multiple{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    lookup: !OtSequenceLookup(2),
    metadata: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val+ OtSequenceLookup(m, inner) = lookup
in
    if m <= bufn_capacity(b) then
        glyph_pass_multiple_at(b, inner, metadata, run, selection)
    else
        GlyphPassResult(run, GlyphPassReference(), 0, 0)
end

fun glyph_pass_alternate{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    lookup: !OtSequenceLookup(3),
    metadata: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    selection: GlyphSelection,
    choice: int
): GlyphPassResult(1) = let
    val+ OtSequenceLookup(m, inner) = lookup
in
    if m <= bufn_capacity(b) then
        glyph_pass_alternate_at(b, inner, metadata, run, selection, choice)
    else
        GlyphPassResult(run, GlyphPassReference(), 0, 0)
end
