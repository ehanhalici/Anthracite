staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"

typedef GlyphMarkStep = @{
    status = GlyphPositionStatus,
    matched = bool
}

(* node is the parent node id, or -1 when no parent was found; nothing below -1 exists. *)
typedef GlyphMarkParent = @{
    status = GlyphPositionStatus,
    node = GlyphLinkId
}

fun glyph_position_is_mark{gm:nat}(metadata: !GlyphMetadataOf(gm), core: &GlyphCore):<> bool
fun glyph_position_mark_flags(flags: OtLookupFlags):<> OtLookupFlags
fun glyph_position_mark_cross{n:nat}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    cache: !GlyphPositionCache(n),
    node: GlyphNode(n)
):<1> GlyphCoordinate
fun glyph_position_mark_affinity{n:nat}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: GlyphNode(n),
    parent: GlyphNode(n)
):<1> bool
(* The component index of the mark within the ligature base of count components: the last one by default, -1 when the
   base has no components or the stored component is negative (rejected with a log line). *)
fun glyph_position_mark_component{n,c:nat}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: GlyphNode(n),
    parent: GlyphNode(n),
    count: int(c)
):<1> [r:int | r >= ~1; r < c] int(r)
fun glyph_position_mark_base_accept{n:nat}{gm:nat}(
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    core: &GlyphCore,
    previous: GlyphLink(n)
):<1> bool
fun glyph_position_mark_matrix_step{nb:nat}{m:nat | m <= nb}{n:nat}{kind:int}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposMarkMatrixOf(kind, m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    cache: !GlyphPositionCache(n),
    node: GlyphNode(n),
    parent: GlyphLinkId
):<1> GlyphMarkStep
fun glyph_position_mark_ligature_step{nb:nat}{m:nat | m <= nb}{n:nat}(
    b: !BufN(nb),
    t: !GposMarkLigatureOf(m),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScaleIn,
    cache: !GlyphPositionCache(n),
    node: GlyphNode(n),
    parent: GlyphLinkId
):<1> GlyphMarkStep
