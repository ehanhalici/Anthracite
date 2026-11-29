staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_attach_types.sats"

fun gdef_attach_parse{n:nat}(b: !BufN(n), header: GdefHeaderInfo, glyphs: int): GdefAttachRead
(* Number of AttachList descriptors; never negative, no absent value. *)
fun gdef_attach_count(attach: !GdefAttachList): [n:nat] int(n)
fun gdef_attach_point{n:nat}(b: !BufN(n), attach: !GdefAttachList, glyph: int): GdefAttachPoint
fun gdef_attach_dispose(attach: GdefAttachList): void
fun gdef_carets_parse{n:nat}(b: !BufN(n), header: GdefHeaderInfo, glyphs: int): GdefLigCaretsRead
(* Number of LigCaret descriptors; never negative, no absent value. *)
fun gdef_carets_count(carets: !GdefLigCarets): [n:nat] int(n)
fun gdef_carets_ligature{n:nat}(b: !BufN(n), carets: !GdefLigCarets, glyph: int): GdefLigGlyph
fun gdef_caret_value{n:nat}(
    b: !BufN(n),
    carets: !GdefLigCarets,
    lig: GdefLigGlyph,
    index: int
): GdefCaretValue
fun gdef_carets_dispose(carets: GdefLigCarets): void
