#include "./../../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
staload "font/opentype/substitution/gsub_sequences_holder.sats"
#include "font/opentype/tables/opentype_doors.hats"

(* A subtable bound to more bytes than the image holds is rejected as out of bounds, never read. *)
fun gsub_sequences_validated{n,m:nat}{kind:int}(
    b: !BufN(n),
    info: GsubSequenceInfoOf(m),
    domain: GsubSequenceDomain(kind),
    remaining: &WorkLeft >> WorkLeft
): Option_vt(OtError) =
    if info.image <= bufn_capacity(b) then
        gsub_sequences_validate_in{n,m}(b, info, domain, remaining)
    else
        Some_vt(ot_error(OtBounds(), info.span))

fun gsub_sequences_validate{kind:int}(
    b: !Buf,
    info: GsubSequenceInfo,
    domain: GsubSequenceDomain(kind),
    remaining: &WorkLeft >> WorkLeft
): Option_vt(OtError) = let
    val () = buf_index_borrow(b)
    val r = gsub_sequences_validated(b, info, domain, remaining)
    val () = buf_unindex_borrow(b)
in
    r
end

fun gsub_sequences_parse{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind)
): GsubSequencesRead(kind) = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then (
        case+ gsub_sequences_parse_bound(b, span, g, domain) of
        | ~SequencesBoundRejected(e) => SequencesRejected(e)
        | ~SequencesBoundAccepted(info) => SequencesAccepted(GsubSequences(info))
    ) else
        SequencesRejected(ot_error(OtGlyphDomain(), span))
end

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
): GsubSequenceView = let
    val g = ot_glyph_domain_of(glyph)
in
    if info.image > bufn_capacity(b) then
        gsub_sequences_image_log()
    else if ieq(g, glyph) then
        gsub_sequences_query_info_in{n,m}(b, info, g)
    else
        @{matched = false, span = @{offset = 0, length = 0}, count = 0}
end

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
    and c = airlock_int(choice)
in
    if info.image <= bufn_capacity(b) then (
        if g < 0 then
            @{matched = false, glyph = g}
        else if g > 65535 then
            @{matched = false, glyph = g}
        else if c < 0 then
            @{matched = false, glyph = g}
        else
            gsub_alternate_select_info_in{n,m}(b, info, g, c)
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
