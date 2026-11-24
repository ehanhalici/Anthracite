#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_work.sats"
fun extended{nb:nat}{kind:int}(b: !BufN(nb),s: OtSpan,glyphs: int,d: GsubSequenceDomain(kind),
  remaining: &int >> _): GsubSequencesRead(kind) = case+ ot_extension_parse_in(b,s,OtSubstitution()) of
  | ~ExtensionRejected(e) => SequencesRejected(e)
  | ~ExtensionAccepted(v) => if ot_sequence_action_matches(d,v.action)
    then gsub_sequences_parse_work_in(b,v.span,glyphs,d,remaining)
    else SequencesRejected(ot_error(OtUnsupported(),s))
implement ot_sequence_payload_in(b,s,a,glyphs,d,remaining) =
  if ot_sequence_action_matches(d,a) then gsub_sequences_parse_work_in(b,s,glyphs,d,remaining)
  else case+ a of
  | SubExtension() => extended(b,s,glyphs,d,remaining)
  | SubSingle() => SequencesRejected(ot_error(OtUnsupported(),s))
  | SubMultiple() => SequencesRejected(ot_error(OtUnsupported(),s))
  | SubAlternate() => SequencesRejected(ot_error(OtUnsupported(),s))
  | SubLigature() => SequencesRejected(ot_error(OtUnsupported(),s))
  | SubContext() => SequencesRejected(ot_error(OtUnsupported(),s))
  | SubChained() => SequencesRejected(ot_error(OtUnsupported(),s))
  | SubReverse() => SequencesRejected(ot_error(OtUnsupported(),s))
implement ot_sequence_payload(b,s,a,glyphs,d,remaining) = let
  val () = buf_index_borrow(b)
  val r = ot_sequence_payload_in(b,s,a,glyphs,d,remaining)
  val () = buf_unindex_borrow(b)
in r end
