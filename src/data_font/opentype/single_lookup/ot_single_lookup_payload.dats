#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_work.sats"

fn extended{nb:nat}(b: !BufN(nb), s: OtSpan, glyphs: OtGlyphCount):<1> GsubSingleBoundRead(nb) =
    case+ ot_extension_parse(b, s, OtSubstitution()) of
    | ~ExtensionRejected(e) => SingleBoundRejected(e)
    | ~ExtensionAccepted(v) =>
        case+ v.action of
        | SubSingle() => gsub_single_parse_bound(b, v.span, glyphs)
        | SubMultiple() => SingleBoundRejected(ot_error(OtUnsupported(), s))
        | SubAlternate() => SingleBoundRejected(ot_error(OtUnsupported(), s))
        | SubLigature() => SingleBoundRejected(ot_error(OtUnsupported(), s))
        | SubContext() => SingleBoundRejected(ot_error(OtUnsupported(), s))
        | SubChained() => SingleBoundRejected(ot_error(OtUnsupported(), s))
        | SubExtension() => SingleBoundRejected(ot_error(OtUnsupported(), s))
        | SubReverse() => SingleBoundRejected(ot_error(OtUnsupported(), s))

implement ot_single_payload(b, s, envelope, glyphs) =
    case+ envelope of
    | SingleDirect() => gsub_single_parse_bound(b, s, glyphs)
    | SingleExtended() => extended(b, s, glyphs)
