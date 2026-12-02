staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_attach_types.sats"

(* The descriptors and the coverage are bound to the image length once, here; an AttachList whose coverage
   lists more glyphs than the table has descriptors is rejected (OtCoverageIndex). *)
fun gdef_attach_parse{n:nat}(b: !BufN(n), header: GdefHeaderInfo, glyphs: int): GdefAttachRead
(* Number of AttachList descriptors; never negative, no absent value. *)
fun gdef_attach_count{m:nat}(attach: !GdefAttachListOf(m)): [n:nat] int(n)
(* The length of the image the list was bound to. *)
fun gdef_attach_image{m:nat}(attach: !GdefAttachListOf(m)): [m <= SZ_MAX] int(m)
(* The point descriptor of a glyph (the vacant one when the table does not list it): every read is a proven
   read of an image of nb >= m bytes. *)
fun gdef_attach_point_at{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    attach: !GdefAttachListOf(m),
    glyph: int
): GdefAttachPointOf(m)
(* The same for a list whose image the caller does not hold: read with an image shorter than the one the
   list was bound to, every glyph is a miss (the vacant descriptor). Prefer gdef_attach_point_at. *)
fun gdef_attach_point{n,m:nat}(
    b: !BufN(n),
    attach: !GdefAttachListOf(m),
    glyph: int
): GdefAttachPoint
fun gdef_attach_dispose{m:nat}(attach: GdefAttachListOf(m)): void
(* The same for the LigCaretList: descriptors and coverage bound once, a coverage with more glyphs than
   descriptors rejected. *)
fun gdef_carets_parse{n:nat}(b: !BufN(n), header: GdefHeaderInfo, glyphs: int): GdefLigCaretsRead
(* Number of LigCaret descriptors; never negative, no absent value. *)
fun gdef_carets_count{m:nat}(carets: !GdefLigCaretsOf(m)): [n:nat] int(n)
(* The length of the image the carets were bound to. *)
fun gdef_carets_image{m:nat}(carets: !GdefLigCaretsOf(m)): [m <= SZ_MAX] int(m)
fun gdef_carets_ligature_at{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    carets: !GdefLigCaretsOf(m),
    glyph: int
): GdefLigGlyphOf(m)
(* The same for carets whose image the caller does not hold: a shorter image answers the vacant ligature
   glyph. Prefer gdef_carets_ligature_at. *)
fun gdef_carets_ligature{n,m:nat}(
    b: !BufN(n),
    carets: !GdefLigCaretsOf(m),
    glyph: int
): GdefLigGlyph
(* The caret of a ligature glyph at an index the caller holds as a number of its own: CaretInvalid
   outside 0..carets-1. *)
fun gdef_caret_value_at{nb,m:nat | m <= nb}{i:int}(
    b: !BufN(nb),
    carets: !GdefLigCaretsOf(m),
    lig: GdefLigGlyphOf(m),
    index: int(i)
): GdefCaretValue
(* The same for a descriptor and an index the caller holds as plain numbers: the descriptor is checked
   against the image once per call (outside it is logged and answers CaretInvalid). Prefer
   gdef_caret_value_at. *)
fun gdef_caret_value{n,m:nat}(
    b: !BufN(n),
    carets: !GdefLigCaretsOf(m),
    lig: GdefLigGlyph,
    index: int
): GdefCaretValue
fun gdef_carets_dispose{m:nat}(carets: GdefLigCaretsOf(m)): void
