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

(* A class definition child read and bound to the image once. *)
datavtype ClassBound(n:int) =
      ClassBound(n) of OtClassDefBoundOf(n)
    | ClassUnbound(n) of OtError

fn bound_class{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    glyphs: OtGlyphCount
):<1> ClassBound(n) =
    case+ ot_classdef_parse_n(b, span, glyphs) of
    | ~ClassRejected(e) => ClassUnbound(e)
    | ~ClassAccepted(c) =>
        case+ ot_classdef_bind(bufn_capacity(b), c) of
        | ~None_vt() => ClassUnbound(ot_error(OtBounds(), span))
        | ~Some_vt(bound) => ClassBound(bound)

(* The mark attachment child, read after the classes: the font defines it when it is present (a missing
   child is the vacant table, not defined). *)
fn with_attachment{n:nat}(
    b: !BufN(n),
    h: GdefHeaderInfoOf(n),
    glyphs: OtGlyphCount,
    c: OtClassDefBoundOf(n),
    defined: bool
):<1> GdefClassReadOf(n) =
    case+ h.markAttach.kind of
    | ChildMissing() => GdefClassAccepted(@{
            classes = c,
            attachment = ot_classdef_vacant(bufn_capacity(b)),
            defined = defined,
            attachmentDefined = false
        })
    | ChildInvalid() => GdefClassRejected(ot_error(OtBounds(), h.markAttach.span))
    | ChildPresent() =>
        case+ bound_class(b, h.markAttach.span, glyphs) of
        | ~ClassUnbound(e) => GdefClassRejected(e)
        | ~ClassBound(a) => GdefClassAccepted(@{
                classes = c,
                attachment = a,
                defined = defined,
                attachmentDefined = true
            })

(* The classes child: the largest class a glyph may have is 4. *)
fn with_classes{n:nat}(
    b: !BufN(n),
    h: GdefHeaderInfoOf(n),
    glyphs: OtGlyphCount,
    c: OtClassDefBoundOf(n)
):<1> GdefClassReadOf(n) =
    if c.maximum > 4 then
        GdefClassRejected(ot_error(OtGlyphDomain(), c.span))
    else
        with_attachment(b, h, glyphs, c, true)

fn classes_child{n:nat}(
    b: !BufN(n),
    h: GdefHeaderInfoOf(n),
    glyphs: OtGlyphCount
):<1> GdefClassReadOf(n) =
    case+ h.classes.kind of
    | ChildMissing() => with_attachment(b, h, glyphs, ot_classdef_vacant(bufn_capacity(b)), false)
    | ChildInvalid() => GdefClassRejected(ot_error(OtBounds(), h.classes.span))
    | ChildPresent() =>
        case+ bound_class(b, h.classes.span, glyphs) of
        | ~ClassUnbound(e) => GdefClassRejected(e)
        | ~ClassBound(c) => with_classes(b, h, glyphs, c)

implement gdef_classes_parse_n(b, h, glyphs) = classes_child(b, h, glyphs)

fn parse_bound{n:nat}(b: !BufN(n), h: GdefHeaderInfo, glyphs: OtGlyphCount):<1> GdefClassReadOf(n) =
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
