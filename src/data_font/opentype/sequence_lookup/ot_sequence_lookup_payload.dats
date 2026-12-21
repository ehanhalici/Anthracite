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
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_work.sats"

fn extended{nb:nat}{kind:int}(
    b: !BufN(nb),
    s: OtSpan,
    glyphs: OtGlyphCount,
    d: GsubSequenceDomain(kind),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubSequenceBoundRead(kind, nb) =
    case+ ot_extension_parse(b, s, OtSubstitution()) of
    | ~ExtensionRejected(e) => SequencesBoundRejected(e)
    | ~ExtensionAccepted(v) =>
        if ot_sequence_action_matches(d, v.action) then
            gsub_sequences_parse_work(b, v.span, glyphs, d, remaining)
        else
            SequencesBoundRejected(ot_error(OtUnsupported(), s))

implement ot_sequence_payload(b, s, a, glyphs, d, remaining) =
    if ot_sequence_action_matches(d, a) then
        gsub_sequences_parse_work(b, s, glyphs, d, remaining)
    else
        case+ a of
        | SubExtension() => extended(b, s, glyphs, d, remaining)
        | SubSingle() => SequencesBoundRejected(ot_error(OtUnsupported(), s))
        | SubMultiple() => SequencesBoundRejected(ot_error(OtUnsupported(), s))
        | SubAlternate() => SequencesBoundRejected(ot_error(OtUnsupported(), s))
        | SubLigature() => SequencesBoundRejected(ot_error(OtUnsupported(), s))
        | SubContext() => SequencesBoundRejected(ot_error(OtUnsupported(), s))
        | SubChained() => SequencesBoundRejected(ot_error(OtUnsupported(), s))
        | SubReverse() => SequencesBoundRejected(ot_error(OtUnsupported(), s))
