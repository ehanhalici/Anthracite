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
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"

fn extended{nb:nat}(b: !BufN(nb), s: OtSpan, glyphs: OtGlyphCount):<1> GsubLigatureBoundRead(nb) =
    case+ ot_extension_parse(b, s, OtSubstitution()) of
    | ~ExtensionRejected(e) => LigaturesBoundRejected(e)
    | ~ExtensionAccepted(t) =>
        case+ t.action of
        | SubLigature() => gsub_ligatures_parse_bound(b, t.span, glyphs)
        | SubSingle() => LigaturesBoundRejected(ot_error(OtUnsupported(), t.span))
        | SubMultiple() => LigaturesBoundRejected(ot_error(OtUnsupported(), t.span))
        | SubAlternate() => LigaturesBoundRejected(ot_error(OtUnsupported(), t.span))
        | SubContext() => LigaturesBoundRejected(ot_error(OtUnsupported(), t.span))
        | SubChained() => LigaturesBoundRejected(ot_error(OtUnsupported(), t.span))
        | SubExtension() => LigaturesBoundRejected(ot_error(OtUnsupported(), t.span))
        | SubReverse() => LigaturesBoundRejected(ot_error(OtUnsupported(), t.span))

implement ot_ligation_payload(b, s, glyphs, action) =
    case+ action of
    | SubLigature() => gsub_ligatures_parse_bound(b, s, glyphs)
    | SubExtension() => extended(b, s, glyphs)
    | SubSingle() => LigaturesBoundRejected(ot_error(OtUnsupported(), s))
    | SubMultiple() => LigaturesBoundRejected(ot_error(OtUnsupported(), s))
    | SubAlternate() => LigaturesBoundRejected(ot_error(OtUnsupported(), s))
    | SubContext() => LigaturesBoundRejected(ot_error(OtUnsupported(), s))
    | SubChained() => LigaturesBoundRejected(ot_error(OtUnsupported(), s))
    | SubReverse() => LigaturesBoundRejected(ot_error(OtUnsupported(), s))
