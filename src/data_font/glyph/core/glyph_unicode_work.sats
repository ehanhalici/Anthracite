staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_text/unicode/unicode_property.sats"

fun glyph_unicode_kind_of(category: PropertyValue(6), ignorable: bool):<1> GdefGlyphKind
fun glyph_unicode_core(core: &GlyphCore, kind: GdefGlyphKind, ignorable: bool):<> GlyphCore
fun glyph_unicode_walk{n:nat}(
    category: !PropertyMap(6),
    ignorables: !PropertyMap(8),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta
):<1> void
