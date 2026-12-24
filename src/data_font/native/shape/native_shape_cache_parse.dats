#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* GDEF is the bound face's directory slot, proven inside the image at ingestion: the glyph
   metadata is parsed over the indexed bytes with no span check. *)
fn gdef_child{n:nat}(b: !BufN(n), info: SfntInfo):<1> OtChildOf(n) = let
    val bound = sfnt_info_bind(info, bufn_len(b))
    val slot = sfnt_info_slot(bound, TableGdef())
in
    @{
        kind = (
            if slot.present then
                ChildPresent()
            else
                ChildMissing()
        ): OtChildKind,
        span = @{offset = slot.offset, length = slot.length}
    }
end

fn cache_made{nb,k:nat | k <= nb}(
    b: !BufN(nb),
    info: SfntInfo,
    font: FaceId,
    glyphs: OtGlyphCount,
    m: GlyphMetadataOf(k),
    sub: NativeSubstitutionOf(nb),
    pos: NativePositioningOf(nb),
    dropped: DroppedTablesAny
):<1> NativeShapeCacheRead =
    NativeCacheAccepted(
        NativeShapeCache(
            NativeShapeMetadata(bufn_capacity(b), m),
            sub,
            pos,
            @{font = font, glyphs = glyphs, units = info.units},
            NativePlansEmpty()
        ),
        dropped
    )

fn positions{nb,k:nat | k <= nb}(
    b: !BufN(nb),
    info: SfntInfo,
    font: FaceId,
    glyphs: OtGlyphCount,
    m: GlyphMetadataOf(k),
    sub: NativeSubstitutionOf(nb),
    dropped: DroppedTablesAny
):<1> NativeShapeCacheRead =
    case+ native_shape_pos_cache(b, info, m, font, glyphs) of
    | ~NativePosAccepted(pos) => cache_made(b, info, font, glyphs, m, sub, pos, dropped)
    | ~NativePosRejected(e) => cache_made(
            b,
            info,
            font,
            glyphs,
            m,
            sub,
            NativePosMissing(),
            DroppedTable(FaceTableGpos(), e.reason, dropped)
        )

fn substitutions{nb,k:nat | k <= nb}(
    b: !BufN(nb),
    info: SfntInfo,
    font: FaceId,
    glyphs: OtGlyphCount,
    m: GlyphMetadataOf(k),
    dropped: DroppedTablesAny
):<1> NativeShapeCacheRead =
    case+ native_shape_sub_cache(b, info, m, font, glyphs) of
    | ~NativeSubAccepted(sub) => positions(b, info, font, glyphs, m, sub, dropped)
    | ~NativeSubRejected(e) => positions(
            b,
            info,
            font,
            glyphs,
            m,
            NativeSubMissing(),
            DroppedTable(FaceTableGsub(), e.reason, dropped)
        )

fn classified{nb,k:nat | k <= nb}(
    b: !BufN(nb),
    info: SfntInfo,
    font: FaceId,
    glyphs: OtGlyphCount,
    m: GlyphMetadataOf(k),
    dropped: DroppedTablesAny
):<1> NativeShapeCacheRead =
    substitutions(b, info, font, glyphs, glyph_metadata_unicode_of(m), dropped)

(* The one place the glyph count of a face is read as an OtGlyphCount: a face with no glyphs has no
   shaping cache, and every table of the cache is parsed with the count and its range. A broken GDEF,
   GSUB or GPOS costs the face that table only: its text is drawn without it. *)
implement native_shape_cache_parse(b, info, font) = let
    val gdef = gdef_child(b, info)
    val glyphs = info.glyphs
in
    if glyphs < 1 then
        NativeCacheRejected(ot_error(OtGlyphDomain(), gdef.span))
    else
        case+ glyph_metadata_parse_of(b, gdef, font, glyphs) of
        | ~GlyphMetadataBoundAccepted(m) => classified(b, info, font, glyphs, m, DroppedNone())
        | ~GlyphMetadataBoundRejected(e) => classified(
                b,
                info,
                font,
                glyphs,
                glyph_metadata_unclassified(b, font, glyphs),
                DroppedTable(FaceTableGdef(), e.reason, DroppedNone())
            )
end

implement native_shape_cache_inert(cache) = let
    val+ NativeShapeCache(md, sub, pos, info, plans) = cache
in
    case+ sub of
    | NativeSubMissing() => 0
    | NativeSubTables(table, graph, slot) => ot_substitution_graph_inert(graph)
end

implement native_shape_cache_dispose(cache) = let
    val+ ~NativeShapeCache(md, sub, pos, info, plans) = cache
    val () = native_shape_plans_dispose(plans)
    val () = native_shape_sub_dispose(sub)
    and () = native_shape_pos_dispose(pos)
    val+ ~NativeShapeMetadata(image, m) = md
in
    glyph_metadata_dispose_of(m)
end
