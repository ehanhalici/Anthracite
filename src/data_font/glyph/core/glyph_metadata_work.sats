staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"

fun glyph_property_rows_make{n:nat | n <= SZ_MAX}(count: int(n)):<1> GlyphPropertyRows(n, 0)
fun glyph_property_rows_append{n,i:nat | i < n}(
    rows: GlyphPropertyRows(n, i),
    property: GlyphProperty
):<!wrt> GlyphPropertyRows(n, i + 1)
fun glyph_property_rows_get{n,i:nat | i < n}(
    rows: !GlyphPropertyRows(n, n),
    index: int(i)
):<> GlyphProperty
fun glyph_property_rows_dispose{n,i:nat}(rows: GlyphPropertyRows(n, i)):<1> void
fun glyph_property_rows_read{n,k:nat | k <= n}{g:nat | g <= 65535}(
    b: !BufN(n),
    classes: GdefClassMetadataOf(k),
    glyphs: int(g)
):<1> GlyphPropertyRows(g, g)
(* The classes of a font without GDEF, vacant over an image of n bytes. *)
fun glyph_metadata_empty_classes{n:nat}(image: int(n)):<> GdefClassMetadataOf(n)
fun glyph_metadata_build{n,m,k:nat | k <= n}{g:nat | g <= 65535}(
    b: !BufN(n),
    classes: GdefClassMetadataOf(k),
    marks: GdefMarkSetsOf(m),
    font: FaceId,
    glyphs: int(g)
):<1> GlyphMetadataOf(m)
