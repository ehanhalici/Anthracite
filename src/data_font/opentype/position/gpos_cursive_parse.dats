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
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_cursive.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/position/gpos_cursive_work.sats"
fun anchors{t:nat}(b: !Buf,s: OtSpan,c: OtCoverageInfoOf(t),count: int,floor: int,glyphs: Nat): GposCursiveRead = let
in case+ nat_ix(count) of
  | ~None_vt() => let val ()=println!("event=gpos_cursive status=rejected reason=negative_count")
    in CursiveRejected(ot_error(OtBounds(),s)) end
  | ~Some_vt(k) => if c.total = k then let
    var fields: Buf=gpos_cursive_fields(k)
    val read=ot_anchor_cache_read(b,s,fields,floor,AnchorOptional())
    val ()=buf_free(fields)
  in case+ read of | ~AnchorCacheRejected(e) => CursiveRejected(e)
    | ~AnchorCacheAccepted(cache) =>
      if ot_anchor_cache_count(cache) = c.total+c.total then CursiveAccepted(GposCursive(c,glyphs,cache))
      else let val ()=ot_anchor_cache_dispose(cache) in CursiveRejected(ot_error(OtReference(),s)) end end
  else CursiveRejected(ot_error(OtCoverageIndex(),s)) end
fun coverage(b: !Buf,s: OtSpan,count: int,glyphs: Nat): GposCursiveRead = let
  val floor=iadd(6,imul(count,4))
  val w=ot_word16(b,s,2)
  val child=ot_optional_child(s,w.value,floor)
in if not(w.ok) then CursiveRejected(ot_error(OtBounds(),s)) else case+ child.kind of
  | ChildMissing() => CursiveRejected(ot_error(OtBounds(),s))
  | ChildInvalid() => CursiveRejected(ot_error(OtBounds(),s))
  | ChildPresent() => case+ ot_coverage_parse(b,child.span,glyphs) of
    | ~CoverageRejected(e) => CursiveRejected(e) | ~CoverageAccepted(c) => anchors(b,s,c,count,floor,glyphs) end
implement gpos_cursive_parse(b,s,glyphs) =
  if not(ot_span_valid(b,s)) orelse ilt(s.length,6) then CursiveRejected(ot_error(OtBounds(),s))
  else if not(ot_glyph_domain_valid(glyphs)) then CursiveRejected(ot_error(OtGlyphDomain(),s))
  else let val fmt=ot_word16(b,s,0) and cw=ot_word16(b,s,4) in
    if not(fmt.ok) then CursiveRejected(ot_error(OtBounds(),s))
    else if not(cw.ok) then CursiveRejected(ot_error(OtBounds(),s))
    else if ine(fmt.value,1) then CursiveRejected(ot_error(OtFormat(),s)) else let val count=cw.value in
    if not(ot_rows_fit(s,6,count,4)) then CursiveRejected(ot_error(OtBounds(),s))
    else case+ nat_ix(glyphs) of
      | ~None_vt() => let val ()=println!("event=gpos_cursive status=rejected reason=negative_glyphs")
        in CursiveRejected(ot_error(OtGlyphDomain(),s)) end
      | ~Some_vt(g) => coverage(b,s,count,g) end end
