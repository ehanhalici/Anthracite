#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fun graph{nb:nat}(
    b: !BufN(nb),
    t: OtLayoutTableOf(2, nb),
    font: int,
    glyphs: int
): NativePosRead(nb) =
    case+ ot_position_graph_parse_bound{nb,nb}(b, t, font, glyphs) of
    | ~PositionGraphBoundAccepted(g) => NativePosAccepted(NativePosTables(t, g))
    | ~PositionGraphBoundRejected(e) => let
            val () = ot_layout_dispose_of(t)
        in
            NativePosRejected(e)
        end

(* The table root is the bound face's directory slot, proven inside the image at ingestion:
   the layout is parsed over the indexed bytes with no span check. A hidden directory or an
   absent table is the missing layout. *)
fun layout{n,k:nat}(
    b: !BufN(n),
    info: SfntInfo,
    m: !GlyphMetadataOf(k)
): Option_vt(OtLayoutBoundRead(2, n)) = let
    val bound = sfnt_info_bind(info, bufn_len(b))
    val slot = sfnt_info_slot(bound, TableGpos())
in
    if slot.present then
        Some_vt(ot_layout_parse_n(
            b,
            @{offset = slot.offset, length = slot.length},
            OtPositioning(),
            glyph_metadata_capabilities_of(m)
        ))
    else
        None_vt()
end

implement native_shape_pos_cache(b, info, m, font) = let
    val read = layout(b, info, m)
in
    case+ read of
    | ~None_vt() => NativePosAccepted(NativePosMissing())
    | ~Some_vt(r) => (
            case+ r of
            | ~LayoutBoundRejected(e) => NativePosRejected(e)
            | ~LayoutBoundAccepted(t) => graph(b, t, font, info.glyphs)
        )
end

implement native_shape_pos_dispose(t) =
    case+ t of
    | ~NativePosMissing() => ()
    | ~NativePosTables(table, g) => let
            val () = ot_position_graph_dispose_of(g)
        in
            ot_layout_dispose_of(table)
        end
