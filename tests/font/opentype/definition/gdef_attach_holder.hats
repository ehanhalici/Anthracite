#include "./../../../support/test_compare.hats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/definition/gdef_attach_types.sats"
staload "data_font/opentype/definition/gdef_attach.sats"
#include "font/opentype/tables/opentype_doors.hats"

(* Test holders of the faces that checked the image the list was bound to: the list was bound to the first
   m bytes of its image, so an image shorter than that cannot be read through its descriptors (every glyph is
   a miss). *)
fun gdef_attach_point{n,m:nat}(
    b: !BufN(n),
    attach: !GdefAttachListOf(m),
    glyph: int
): GdefAttachPoint = let
    val g = ot_glyph_domain_of(glyph)
in
    if not(ieq(g, glyph)) then
        @{span = @{offset = 0, length = 0}, count = 0}
    else if gdef_attach_image(attach) <= bufn_len(b) then let
        val p = gdef_attach_point_at{n,m}(b, attach, g)
    in
        @{span = p.span, count = p.count}
    end else
        @{span = @{offset = 0, length = 0}, count = 0}
end

fun gdef_carets_ligature{n,m:nat}(
    b: !BufN(n),
    carets: !GdefLigCaretsOf(m),
    glyph: int
): GdefLigGlyph = let
    val g = ot_glyph_domain_of(glyph)
in
    if not(ieq(g, glyph)) then
        @{span = @{offset = 0, length = 0}, carets = 0}
    else if gdef_carets_image(carets) <= bufn_len(b) then let
        val lig = gdef_carets_ligature_at{n,m}(b, carets, g)
    in
        @{span = lig.span, carets = lig.carets}
    end else
        @{span = @{offset = 0, length = 0}, carets = 0}
end

fun gdef_caret_invalid(): GdefCaretValue =
    @{kind = CaretInvalid(), value = 0, device = @{offset = 0, length = 0}}

(* A descriptor and an index of plain numbers: the descriptor is bound to the image of the carets once per
   call (outside it is logged and answers CaretInvalid). *)
fun gdef_caret_value{n,m:nat}(
    b: !BufN(n),
    carets: !GdefLigCaretsOf(m),
    lig: GdefLigGlyph,
    index: int
): GdefCaretValue = let
    val image = gdef_carets_image(carets)
    val @{span = s, carets = k} = lig
in
    if image <= bufn_len(b) then (
        if ot_span_in(image, s) then
            gdef_caret_value_at{n,m}(b, carets, @{span = s, carets = k}, airlock_int(index))
        else let
            val () = println!("event=gdef_carets status=rejected reason=descriptor_outside_image")
        in
            gdef_caret_invalid()
        end
    ) else
        gdef_caret_invalid()
end
