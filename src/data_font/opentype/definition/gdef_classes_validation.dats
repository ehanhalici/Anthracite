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

(* The mark attachment child, read after the classes: the font defines it when it is present (a missing
   child is the empty table, not defined). Nothing is boxed beside the parse result itself. *)
fun with_attachment{n:nat}(
    b: !BufN(n),
    h: GdefHeaderInfoOf(n),
    glyphs: int,
    c: OtClassInfo,
    defined: bool
): GdefClassRead =
    case+ h.markAttach.kind of
    | ChildMissing() => GdefClassAccepted(@{
            classes = c,
            attachment = empty(),
            defined = defined,
            attachmentDefined = false
        })
    | ChildInvalid() => GdefClassRejected(ot_error(OtBounds(), h.markAttach.span))
    | ChildPresent() => (
            case+ ot_classdef_parse_n(b, h.markAttach.span, glyphs) of
            | ~ClassRejected(e) => GdefClassRejected(e)
            | ~ClassAccepted(a) => GdefClassAccepted(@{
                    classes = c,
                    attachment = a,
                    defined = defined,
                    attachmentDefined = true
                })
        )

(* The classes child: the largest class a glyph may have is 4. *)
fun with_classes{n:nat}(
    b: !BufN(n),
    h: GdefHeaderInfoOf(n),
    glyphs: int,
    c: OtClassInfo,
    defined: bool
): GdefClassRead =
    if igt(c.maximum, 4) then
        GdefClassRejected(ot_error(OtGlyphDomain(), c.span))
    else
        with_attachment(b, h, glyphs, c, defined)

fun classes_child{n:nat}(b: !BufN(n), h: GdefHeaderInfoOf(n), glyphs: int): GdefClassRead =
    case+ h.classes.kind of
    | ChildMissing() => with_classes(b, h, glyphs, empty(), false)
    | ChildInvalid() => GdefClassRejected(ot_error(OtBounds(), h.classes.span))
    | ChildPresent() => (
            case+ ot_classdef_parse_n(b, h.classes.span, glyphs) of
            | ~ClassRejected(e) => GdefClassRejected(e)
            | ~ClassAccepted(c) => with_classes(b, h, glyphs, c, true)
        )

implement gdef_classes_parse_n(b, h, glyphs) =
    if not(ot_glyph_domain_valid(glyphs)) then
        GdefClassRejected(ot_error(OtGlyphDomain(), h.span))
    else
        classes_child(b, h, glyphs)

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
