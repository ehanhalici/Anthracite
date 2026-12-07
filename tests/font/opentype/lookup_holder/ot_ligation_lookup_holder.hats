staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_ligation.sats"
staload "font/opentype/lookup_holder/ot_ligation_lookup_holder.sats"

(* A count outside 1..65535 is a glyph-domain rejection; otherwise the lookup is bound to the image. *)
fun ot_ligation_lookup_parse{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int
): OtLigationLookupRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then (
        case+ ot_ligation_lookup_parse_bound(b, span, g) of
        | ~LigationLookupBoundRejected(e) => LigationLookupRejected(e)
        | ~LigationLookupBoundAccepted(t) =>
            LigationLookupAccepted(OtLigationLookup(bufn_capacity(b), t))
    ) else
        LigationLookupRejected(ot_error(OtGlyphDomain(), span))
end

(* The lookup was bound to the first m bytes of its image: the one comparison of a query. *)
fun ot_ligation_lookup_query{nb,c:nat}(
    b: !BufN(nb),
    t: !OtLigationLookup,
    input: !BufN(c),
    count: int,
    start: int,
    remaining: &int >> _
): GsubLigatureMatch = let
    val+ OtLigationLookup(m, inner) = t
in
    if m <= bufn_capacity(b) then
        ot_ligation_lookup_query_bound(b, inner, input, count, start, remaining)
    else
        @{status = LigatureMiss(), result = @{matched = false, glyph = 0, components = 0, rule = 0}}
end

fun ot_ligation_lookup_info(t: !OtLigationLookup): OtLookupInfo(1) = let
    val+ OtLigationLookup(m, inner) = t
in
    ot_ligation_lookup_info_of(inner)
end

fun ot_ligation_lookup_glyphs(t: !OtLigationLookup): [n:nat] int(n) = let
    val+ OtLigationLookup(m, inner) = t
in
    ot_ligation_lookup_glyphs_of(inner)
end

fun ot_ligation_lookup_maximum(t: !OtLigationLookup): [n:nat] int(n) = let
    val+ OtLigationLookup(m, inner) = t
in
    ot_ligation_lookup_maximum_of(inner)
end

fun ot_ligation_lookup_dispose(t: OtLigationLookup): void = let
    val+ ~OtLigationLookup(m, inner) = t
in
    ot_ligation_lookup_dispose_of(inner)
end

fun glyph_pass_ligation{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtLigationLookup,
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val+ OtLigationLookup(image, inner) = t
in
    if image <= bufn_capacity(b) then
        glyph_pass_ligation_at(b, inner, m, run, selection)
    else
        GlyphPassResult(run, GlyphPassReference(), 0, 0)
end
