#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fun graph{nb:nat}(b: !BufN(nb), t: OtLayoutTable(2, 0), font: int, glyphs: int): NativePosRead =
    case+ ot_position_graph_parse(b, t, font, glyphs) of
    | ~PositionGraphAccepted(g) => NativePosAccepted(NativePosTables(t, g))
    | ~PositionGraphRejected(e) => let
            val () = ot_layout_dispose(t)
        in
            NativePosRejected(e)
        end

(* The table root is the bound face's directory slot, proven inside the image at ingestion:
   the layout is parsed over the indexed bytes with no span check. A hidden directory or an
   absent table is the missing layout. *)
fun layout{n:nat}(b: !BufN(n), info: SfntInfo, m: !GlyphMetadata): Option_vt(OtLayoutRead(2)) = let
    val bound = sfnt_info_bind(info, bufn_len(b))
    val slot = sfnt_info_slot(bound, TableGpos())
in
    if slot.present then
        Some_vt(ot_layout_parse_n(
            b,
            @{offset = slot.offset, length = slot.length},
            OtPositioning(),
            glyph_metadata_capabilities(m)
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
            | ~LayoutRejected(e) => NativePosRejected(e)
            | ~LayoutAccepted(t) => graph(b, t, font, info.glyphs)
        )
end

implement native_shape_pos_dispose(t) =
    case+ t of
    | ~NativePosMissing() => ()
    | ~NativePosTables(table, g) => let
            val () = ot_position_graph_dispose(g)
        in
            ot_layout_dispose(table)
        end
