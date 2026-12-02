#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_classes.sats"

staload "data_font/opentype/definition/gdef_header.sats"

fun empty(): OtClassInfo =
    @{span = @{offset = 0, length = 0}, encoding = OtList(), count = 0, first = 0, maximum = 0}

(* A class definition child, read once: the table when it is there, with the fact that the font defines it
   (a missing child is the empty table, not defined). An invalid child is rejected here, so everything
   after this holds a child that is missing or present. *)
datavtype ClassPart =
      ClassPartAccepted of (OtClassInfo, bool)
    | ClassPartRejected of OtError

fun parse_present{n,o,l:nat | o + l <= n}(b: !BufN(n), s: OtSpanAt(o, l), glyphs: int): ClassPart =
    case+ ot_classdef_parse_n(b, s, glyphs) of
    | ~ClassRejected(e) => ClassPartRejected(e)
    | ~ClassAccepted(c) => ClassPartAccepted(c, true)

fun parse_child{n:nat}(b: !BufN(n), child: OtChildOf(n), glyphs: int): ClassPart =
    case+ child.kind of
    | ChildMissing() => ClassPartAccepted(empty(), false)
    | ChildPresent() => parse_present(b, child.span, glyphs)
    | ChildInvalid() => ClassPartRejected(ot_error(OtBounds(), child.span))

fun with_attachment{n:nat}(
    b: !BufN(n),
    h: GdefHeaderInfoOf(n),
    glyphs: int,
    c: OtClassInfo,
    defined: bool
): GdefClassRead =
    case+ parse_child(b, h.markAttach, glyphs) of
    | ~ClassPartRejected(e) => GdefClassRejected(e)
    | ~ClassPartAccepted(a, attachmentDefined) => GdefClassAccepted(@{
            classes = c,
            attachment = a,
            defined = defined,
            attachmentDefined = attachmentDefined
        })

implement gdef_classes_parse_n(b, h, glyphs) =
    if not(ot_glyph_domain_valid(glyphs)) then
        GdefClassRejected(ot_error(OtGlyphDomain(), h.span))
    else
        case+ parse_child(b, h.classes, glyphs) of
        | ~ClassPartRejected(e) => GdefClassRejected(e)
        | ~ClassPartAccepted(c, defined) =>
            if igt(c.maximum, 4) then
                GdefClassRejected(ot_error(OtGlyphDomain(), c.span))
            else
                with_attachment(b, h, glyphs, c, defined)

fun parse_bound{n:nat}(b: !BufN(n), h: GdefHeaderInfo, glyphs: int): GdefClassRead =
    if not(ot_glyph_domain_valid(glyphs)) then
        GdefClassRejected(ot_error(OtGlyphDomain(), h.span))
    else
        case+ gdef_header_bind{n}(b, h) of
        | ~None_vt() => GdefClassRejected(ot_error(OtBounds(), h.span))
        | ~Some_vt(bound) => gdef_classes_parse_n(b, bound, glyphs)

implement gdef_classes_parse(b, h, glyphs) = let
    val () = buf_index_borrow(b)
    val r = parse_bound(b, h, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end
