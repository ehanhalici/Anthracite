staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup_types.sats"

typedef GlyphReverseMatch = @{
    status = GlyphPassStatus,
    matched = bool,
    glyph = int
}

typedef GlyphReverseCount = @{
    status = GlyphPassStatus,
    visited = int,
    matches = int
}

fun glyph_reverse_window_status(status: GlyphWindowStatus): GlyphPassStatus
(* The query of a lookup bound to the first lm bytes of the image: every subtable is read with no comparison. *)
fun glyph_reverse_query_bound{nb,lm:nat | lm <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtReverseLookupOf(lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &int >> int
): GlyphReverseMatch
fun glyph_reverse_query{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtReverseLookup,
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &int >> int
): GlyphReverseMatch
fun glyph_reverse_walk{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtReverseLookup,
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    w: !GlyphContextWindow,
    remaining: &int >> int
): GlyphReverseCount
fun glyph_reverse_execute{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !OtReverseLookup,
    m: !GlyphMetadataOf(gm),
    s: GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    w: GlyphContextWindow,
    remaining: &int >> int
): GlyphPassResult(1)
