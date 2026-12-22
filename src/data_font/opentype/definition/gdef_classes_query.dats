#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_classes.sats"

implement gdef_glyph_kind_of(code) =
    case+ code of
    | 0 => GlyphUnclassified()
    | 1 => GlyphBase()
    | 2 => GlyphLigature()
    | 3 => GlyphMark()
    | 4 => GlyphComponent()
    | _ => GlyphUnclassified()

implement gdef_glyph_kind_n{n,m}(b, m, gid) =
    if m.defined then
        gdef_glyph_kind_of(ot_classdef_value_bound_at{n,m}(b, m.classes, gid))
    else
        GlyphUnclassified()

implement gdef_mark_attachment_n{n,m}(b, m, gid) =
    if m.attachmentDefined then
        ot_classdef_value_bound_at{n,m}(b, m.attachment, gid)
    else
        0
