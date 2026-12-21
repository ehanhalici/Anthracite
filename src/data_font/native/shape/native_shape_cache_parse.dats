#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* GDEF is the bound face's directory slot, proven inside the image at ingestion: the glyph
   metadata is parsed over the indexed bytes with no span check. *)
fn metadata{n:nat}(b: !BufN(n), info: SfntInfo, font: FaceId):<1> GlyphMetadataBoundRead(n) = let
    val bound = sfnt_info_bind(info, bufn_len(b))
    val slot = sfnt_info_slot(bound, TableGdef())
    val gdef: OtChildOf(n) = @{
        kind = (
            if slot.present then
                ChildPresent()
            else
                ChildMissing()
        ): OtChildKind,
        span = @{offset = slot.offset, length = slot.length}
    }
in
    glyph_metadata_parse_of(b, gdef, font, info.glyphs)
end

fn positions{nb,k:nat | k <= nb}(
    b: !BufN(nb),
    info: SfntInfo,
    font: FaceId,
    m: GlyphMetadataOf(k),
    sub: NativeSubstitutionOf(nb)
):<1> NativeShapeCacheRead =
    case+ native_shape_pos_cache(b, info, m, font) of
    | ~NativePosRejected(e) => let
            val () = native_shape_sub_dispose(sub)
            and () = glyph_metadata_dispose_of(m)
        in
            NativeCacheRejected(e)
        end
    | ~NativePosAccepted(pos) => NativeCacheAccepted(NativeShapeCache(
            NativeShapeMetadata(bufn_capacity(b), m),
            sub,
            pos,
            @{font = font, glyphs = info.glyphs, units = info.units},
            NativePlansEmpty()
        ))

fn substitutions{nb,k:nat | k <= nb}(
    b: !BufN(nb),
    info: SfntInfo,
    font: FaceId,
    m: GlyphMetadataOf(k)
):<1> NativeShapeCacheRead =
    case+ native_shape_sub_cache(b, info, m, font) of
    | ~NativeSubRejected(e) => let
            val () = glyph_metadata_dispose_of(m)
        in
            NativeCacheRejected(e)
        end
    | ~NativeSubAccepted(sub) => positions(b, info, font, m, sub)

implement native_shape_cache_parse(b, info, font) =
    case+ metadata(b, info, font) of
    | ~GlyphMetadataBoundRejected(e) => NativeCacheRejected(e)
    | ~GlyphMetadataBoundAccepted(m) => substitutions(b, info, font, glyph_metadata_unicode_of(m))

implement native_shape_cache_dispose(cache) = let
    val+ ~NativeShapeCache(md, sub, pos, info, plans) = cache
    val () = native_shape_plans_dispose(plans)
    val () = native_shape_sub_dispose(sub)
    and () = native_shape_pos_dispose(pos)
    val+ ~NativeShapeMetadata(image, m) = md
in
    glyph_metadata_dispose_of(m)
end
