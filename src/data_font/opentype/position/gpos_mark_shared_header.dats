#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/position/gpos_mark_shared_work.sats"
implement gpos_mark_coverage(b,s,field,glyphs) = let
  val w=ot_word16(b,s,field)
  val child=ot_optional_child(s,w.value,12)
in if not(w.ok) then CoverageRejected(ot_error(OtBounds(),s)) else case+ child.kind of
  | ChildMissing() => CoverageRejected(ot_error(OtBounds(),s))
  | ChildInvalid() => CoverageRejected(ot_error(OtBounds(),s))
  | ChildPresent() => ot_coverage_parse(b,child.span,glyphs) end
fun targets{a:nat}(b: !Buf,s: OtSpan,glyphs: Nat,marks: OtCoverageInfoOf(a)): GposMarkHeaderRead =
  case+ gpos_mark_coverage(b,s,4,glyphs) of
  | ~CoverageRejected(e) => MarkHeaderRejected(e)
  | ~CoverageAccepted(c) => gpos_mark_arrays(b,s,marks,c,glyphs)
implement gpos_mark_header(b,s,glyphs) =
  if not(ot_span_valid(b,s)) orelse ilt(s.length,12) then MarkHeaderRejected(ot_error(OtBounds(),s))
  else if not(ot_glyph_domain_valid(glyphs)) then MarkHeaderRejected(ot_error(OtGlyphDomain(),s))
  else let val fmt=ot_word16(b,s,0) and classes=ot_word16(b,s,6) in
  if not(fmt.ok) then MarkHeaderRejected(ot_error(OtBounds(),s))
  else if not(classes.ok) then MarkHeaderRejected(ot_error(OtBounds(),s))
  else if ine(fmt.value,1) orelse ieq(classes.value,0) then MarkHeaderRejected(ot_error(OtFormat(),s))
  else case+ nat_ix(glyphs) of
    | ~None_vt() => let val ()=println!("event=gpos_mark_header status=rejected reason=negative_glyphs")
      in MarkHeaderRejected(ot_error(OtGlyphDomain(),s)) end
    | ~Some_vt(g) => case+ gpos_mark_coverage(b,s,2,g) of
      | ~CoverageRejected(e) => MarkHeaderRejected(e) | ~CoverageAccepted(c) => targets(b,s,g,c) end
