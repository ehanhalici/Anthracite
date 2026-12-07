staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup_types.sats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_reverse.sats"
staload "font/opentype/lookup_holder/ot_reverse_lookup_holder.sats"

fun ot_reverse_lookup_parse{nb:nat}(b: !BufN(nb), span: OtSpan, glyphs: int): OtReverseLookupRead =
    case+ ot_reverse_lookup_parse_bound(b, span, glyphs) of
    | ~ReverseLookupBoundRejected(e) => ReverseLookupRejected(e)
    | ~ReverseLookupBoundAccepted(t) => ReverseLookupAccepted(OtReverseLookup(bufn_capacity(b), t))

fun ot_reverse_lookup_dispose(t: OtReverseLookup): void = let
    val+ ~OtReverseLookup(m, inner) = t
in
    ot_reverse_lookup_dispose_of(inner)
end

(* The lookup was bound to the first m bytes of its image: the one comparison of a pass. *)
fun glyph_pass_reverse{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtReverseLookup,
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val+ OtReverseLookup(image, inner) = t
in
    if image <= bufn_capacity(b) then
        glyph_pass_reverse_at(b, inner, m, run, selection)
    else
        GlyphPassResult(run, GlyphPassReference(), 0, 0)
end

fun glyph_pass_reverse_budget{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtReverseLookup,
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    selection: GlyphSelection,
    remaining: &int >> int
): GlyphPassResult(1) = let
    val+ OtReverseLookup(image, inner) = t
in
    if image <= bufn_capacity(b) then
        glyph_pass_reverse_budget_at(b, inner, m, run, selection, remaining)
    else
        GlyphPassResult(run, GlyphPassReference(), 0, 0)
end
