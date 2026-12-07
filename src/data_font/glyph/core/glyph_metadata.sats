staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"

(* Immutable parent font bytes must outlive the metadata. Missing GDEF stays
   explicitly unclassified, not silently guessed to be base or mark. *)
fun glyph_metadata_parse{nb:nat}(
    b: !BufN(nb),
    gdef: OtChild,
    font: int,
    glyphs: int
): GlyphMetadataRead
(* The same over the image: the GDEF child is proven inside it (the bound face's slot). *)
fun glyph_metadata_parse_n{n:nat}{g:nat | g <= 65535}(
    b: !BufN(n),
    gdef: OtChildOf(n),
    font: int,
    glyphs: int(g)
): GlyphMetadataRead
(* The same bound to the image: the metadata of the result carries in its type the length k <= n of the image
   its mark sets were read from. *)
fun glyph_metadata_parse_of{n:nat}{g:nat | g <= 65535}(
    b: !BufN(n),
    gdef: OtChildOf(n),
    font: int,
    glyphs: int(g)
): GlyphMetadataBoundRead(n)
(* The twin of the face above for a count already proven above zero: no zero check. *)
fun glyph_metadata_parse_at{n:nat}{g:nat | 0 < g; g <= 65535}(
    b: !BufN(n),
    gdef: OtChildOf(n),
    font: int,
    glyphs: int(g)
): GlyphMetadataRead
fun glyph_metadata_info(metadata: !GlyphMetadata): GlyphMetadataInfo
fun glyph_metadata_capabilities(metadata: !GlyphMetadata): OtGdefCapabilities
fun glyph_metadata_property(metadata: !GlyphMetadata, glyph: natLte(65535)): GlyphPropertyView
fun glyph_metadata_dispose(metadata: GlyphMetadata): void
(* The same queries over metadata whose image length is in its type (the glyph layer's face). *)
fun glyph_metadata_info_of{m:nat}(metadata: !GlyphMetadataOf(m)): GlyphMetadataInfo
fun glyph_metadata_capabilities_of{m:nat}(metadata: !GlyphMetadataOf(m)): OtGdefCapabilities
fun glyph_metadata_property_of{m:nat}(
    metadata: !GlyphMetadataOf(m),
    glyph: natLte(65535)
): GlyphPropertyView
fun glyph_metadata_dispose_of{m:nat}(metadata: GlyphMetadataOf(m)): void
(* Opt-in fallback needs a Unicode-prepared run. Actual GDEF classes, including
   class zero, always take precedence. No Unicode class is cached by glyph ID. *)
fun glyph_metadata_unicode(metadata: GlyphMetadata): GlyphMetadata
fun glyph_metadata_unicode_of{m:nat}(metadata: GlyphMetadataOf(m)): GlyphMetadataOf(m)
fun glyph_metadata_has_classes(metadata: !GlyphMetadata): bool
fun glyph_metadata_has_classes_of{m:nat}(metadata: !GlyphMetadataOf(m)): bool
fun glyph_metadata_run_ready(metadata: !GlyphMetadata, meta: &GlyphRunMeta): bool
fun glyph_metadata_run_ready_of{m:nat}(metadata: !GlyphMetadataOf(m), meta: &GlyphRunMeta): bool
fun glyph_metadata_core_property(metadata: !GlyphMetadata, core: &GlyphCore): GlyphPropertyView
fun glyph_metadata_core_property_of{m:nat}(
    metadata: !GlyphMetadataOf(m),
    core: &GlyphCore
): GlyphPropertyView
(* The same from the two core fields it reads (the glyph and its Unicode kind): hot callers pass
   these instead of copying the whole GlyphCore record per query. *)
fun glyph_metadata_glyph_property_of{m:nat}(
    metadata: !GlyphMetadataOf(m),
    glyph: natLte(65535),
    kind: GdefGlyphKind
): GlyphPropertyView
fun glyph_metadata_allows_core{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    metadata: !GlyphMetadataOf(m),
    flags: OtLookupFlags,
    set: int,
    core: &GlyphCore
): bool
fun glyph_metadata_allows_glyph{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    metadata: !GlyphMetadataOf(m),
    flags: OtLookupFlags,
    set: int,
    glyph: natLte(65535),
    kind: GdefGlyphKind
): bool
(* The length of the image the metadata was bound to at parse. A holder that reads with other bytes
   compares it with the length of the image it reads (one comparison per stage, not per query). *)
fun glyph_metadata_image{m:nat}(metadata: !GlyphMetadataOf(m)): int(m)
(* The face of an image with no glyphs and no classes: what a holder answers with when its metadata was
   bound to another image (never a stray read). *)
fun glyph_metadata_hollow{m:nat}(image: int(m), font: int): GlyphMetadataOf(m)
(* The same metadata read with an image of another length m: its classes and properties do not depend on
   the image, so they carry over when it holds no mark-set descriptors; with descriptors (bound to the old
   image) it is the hollow face. Linear in the glyph count; not a per-query call. *)
fun glyph_metadata_retarget{k,m:nat}(
    image: int(m),
    metadata: !GlyphMetadataOf(k)
): GlyphMetadataOf(m)
