staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_lookup.sats"
staload "font/opentype/lookup_holder/ot_single_lookup_holder.sats"

(* A count outside 1..65535 is a glyph-domain rejection; otherwise the lookup is bound to the image. *)
fun ot_single_lookup_parse{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int
): OtSingleLookupRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then (
        case+ ot_single_lookup_parse_bound(b, span, g) of
        | ~SingleLookupBoundRejected(e) => SingleLookupRejected(e)
        | ~SingleLookupBoundAccepted(t) => SingleLookupAccepted(OtSingleLookup(bufn_capacity(b), t))
    ) else
        SingleLookupRejected(ot_error(OtGlyphDomain(), span))
end

(* The lookup was bound to the first m bytes of its image: the one comparison of a query. *)
fun ot_single_lookup_query_n{nb:nat}(
    b: !BufN(nb),
    lookup: !OtSingleLookup,
    glyph: int
): GsubSingleResult = let
    val+ OtSingleLookup(m, inner) = lookup
    val g = airlock_int(glyph)
in
    if m <= bufn_capacity(b) then (
        if g < 0 then
            @{matched = false, glyph = g}
        else if g > 65535 then
            @{matched = false, glyph = g}
        else
            ot_single_lookup_query_bound(b, inner, g)
    ) else
        @{matched = false, glyph = g}
end

fun ot_single_lookup_query(b: !Buf, lookup: !OtSingleLookup, glyph: int): GsubSingleResult = let
    val () = buf_index_borrow(b)
    val r = ot_single_lookup_query_n(b, lookup, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_single_lookup_header(lookup: !OtSingleLookup): OtSingleHeader = let
    val+ OtSingleLookup(m, inner) = lookup
in
    ot_single_lookup_header_of(inner)
end

fun ot_single_lookup_dispose(lookup: OtSingleLookup): void = let
    val+ ~OtSingleLookup(m, inner) = lookup
in
    ot_single_lookup_dispose_of(inner)
end

fun glyph_pass_lookup{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    lookup: !OtSingleLookup,
    metadata: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val+ OtSingleLookup(m, inner) = lookup
in
    if m <= bufn_capacity(b) then
        glyph_pass_lookup_at(b, inner, metadata, run, selection)
    else
        GlyphPassResult(run, GlyphPassReference(), 0, 0)
end
