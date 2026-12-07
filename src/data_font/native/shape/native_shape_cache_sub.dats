#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fun graph{nb:nat}(b: !BufN(nb), t: OtLayoutTable(1, 0), font: int, glyphs: int): NativeSubRead(nb) =
    case+ ot_substitution_graph_parse_bound(b, t, font, glyphs) of
    | ~SubstitutionGraphBoundAccepted(g) =>
        NativeSubAccepted(NativeSubTables(t, g, glyph_substitution_slot_open_of(g)))
    | ~SubstitutionGraphBoundRejected(e) => let
            val () = ot_layout_dispose(t)
        in
            NativeSubRejected(e)
        end

(* The table root is the bound face's directory slot, proven inside the image at ingestion:
   the layout is parsed over the indexed bytes with no span check. A hidden directory or an
   absent table is the missing layout. *)
fun layout{n,k:nat}(
    b: !BufN(n),
    info: SfntInfo,
    m: !GlyphMetadataOf(k)
): Option_vt(OtLayoutRead(1)) = let
    val bound = sfnt_info_bind(info, bufn_len(b))
    val slot = sfnt_info_slot(bound, TableGsub())
in
    if slot.present then
        Some_vt(ot_layout_parse_n(
            b,
            @{offset = slot.offset, length = slot.length},
            OtSubstitution(),
            glyph_metadata_capabilities_of(m)
        ))
    else
        None_vt()
end

implement native_shape_sub_cache(b, info, m, font) = let
    val read = layout(b, info, m)
in
    case+ read of
    | ~None_vt() => NativeSubAccepted(NativeSubMissing())
    | ~Some_vt(r) => (
            case+ r of
            | ~LayoutRejected(e) => NativeSubRejected(e)
            | ~LayoutAccepted(t) => graph(b, t, font, info.glyphs)
        )
end

implement native_shape_sub_dispose(t) =
    case+ t of
    | ~NativeSubMissing() => ()
    | ~NativeSubTables(table, g, slot) => let
            val () = glyph_substitution_slot_dispose(slot)
            val () = ot_substitution_graph_dispose_of(g)
        in
            ot_layout_dispose(table)
        end
