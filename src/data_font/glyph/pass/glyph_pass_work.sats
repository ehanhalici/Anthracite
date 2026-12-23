staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"

(* The pass goes on; any other status is why it stopped. *)
fun glyph_pass_ready(status: GlyphPassStatus):<> bool
fun glyph_pass_domain_check{gm:nat}(
    meta: &GlyphRunMeta,
    metadata: !GlyphMetadataOf(gm),
    glyphs: natLte(65535),
    flags: OtLookupFlags,
    markSet: natLte(65535),
    count: natLte(65535)
):<1> GlyphPassStatus
fun glyph_pass_selected(selection: GlyphSelection, mask: uint):<> bool
