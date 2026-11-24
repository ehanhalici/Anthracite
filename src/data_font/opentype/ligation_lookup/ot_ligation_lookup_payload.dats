#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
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
fun extended{nb:nat}(b: !BufN(nb),s: OtSpan,glyphs: int): GsubLigaturesRead = case+ ot_extension_parse_in(b,s,OtSubstitution()) of
  | ~ExtensionRejected(e) => LigaturesRejected(e) | ~ExtensionAccepted(t) => case+ t.action of
    | SubLigature() => gsub_ligatures_parse_in(b,t.span,glyphs)
    | SubSingle() => LigaturesRejected(ot_error(OtUnsupported(),t.span))
    | SubMultiple() => LigaturesRejected(ot_error(OtUnsupported(),t.span))
    | SubAlternate() => LigaturesRejected(ot_error(OtUnsupported(),t.span))
    | SubContext() => LigaturesRejected(ot_error(OtUnsupported(),t.span))
    | SubChained() => LigaturesRejected(ot_error(OtUnsupported(),t.span))
    | SubExtension() => LigaturesRejected(ot_error(OtUnsupported(),t.span))
    | SubReverse() => LigaturesRejected(ot_error(OtUnsupported(),t.span))
implement ot_ligation_payload_in(b,s,glyphs,action) = case+ action of
  | SubLigature() => gsub_ligatures_parse_in(b,s,glyphs) | SubExtension() => extended(b,s,glyphs)
  | SubSingle() => LigaturesRejected(ot_error(OtUnsupported(),s))
  | SubMultiple() => LigaturesRejected(ot_error(OtUnsupported(),s))
  | SubAlternate() => LigaturesRejected(ot_error(OtUnsupported(),s))
  | SubContext() => LigaturesRejected(ot_error(OtUnsupported(),s))
  | SubChained() => LigaturesRejected(ot_error(OtUnsupported(),s))
  | SubReverse() => LigaturesRejected(ot_error(OtUnsupported(),s))
implement ot_ligation_payload(b,s,glyphs,action) = let
  val () = buf_index_borrow(b)
  val r = ot_ligation_payload_in(b,s,glyphs,action)
  val () = buf_unindex_borrow(b)
in r end
