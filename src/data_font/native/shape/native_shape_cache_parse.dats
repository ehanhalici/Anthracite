#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* GDEF is the bound face's directory slot, proven inside the image at ingestion: the glyph
   metadata is parsed over the indexed bytes with no span check. *)
fun metadata{n:nat}(b: !BufN(n), info: SfntInfo, font: int): GlyphMetadataRead = let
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
    glyph_metadata_parse_n(b, gdef, font, info.glyphs)
end

fun positions{nb:nat}(
    b: !BufN(nb),
    info: SfntInfo,
    font: int,
    m: GlyphMetadata,
    sub: NativeSubstitution
): NativeShapeCacheRead =
    case+ native_shape_pos_cache(b, info, m, font) of
    | ~NativePosRejected(e) => let
            val () = native_shape_sub_dispose(sub)
            and () = glyph_metadata_dispose(m)
        in
            NativeCacheRejected(e)
        end
    | ~NativePosAccepted(pos) => NativeCacheAccepted(NativeShapeCache(
            m,
            sub,
            pos,
            @{font = font, glyphs = info.glyphs, units = info.units},
            NativePlansEmpty()
        ))

fun substitutions{nb:nat}(
    b: !BufN(nb),
    info: SfntInfo,
    font: int,
    m: GlyphMetadata
): NativeShapeCacheRead =
    case+ native_shape_sub_cache(b, info, m, font) of
    | ~NativeSubRejected(e) => let
            val () = glyph_metadata_dispose(m)
        in
            NativeCacheRejected(e)
        end
    | ~NativeSubAccepted(sub) => positions(b, info, font, m, sub)

implement native_shape_cache_parse(b, info, font) =
    case+ metadata(b, info, font) of
    | ~GlyphMetadataRejected(e) => NativeCacheRejected(e)
    | ~GlyphMetadataAccepted(m) => substitutions(b, info, font, glyph_metadata_unicode(m))

implement native_shape_cache_dispose(cache) = let
    val+ ~NativeShapeCache(m, sub, pos, info, plans) = cache
    val () = native_shape_plans_dispose(plans)
    val () = native_shape_sub_dispose(sub)
    and () = native_shape_pos_dispose(pos)
in
    glyph_metadata_dispose(m)
end
