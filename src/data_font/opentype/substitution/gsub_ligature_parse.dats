#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
fun accepted {n:nat}(b: !BufN(n),info: GsubLigatureInfo): GsubLigaturesRead = let
  var remaining: int=OT_WORK_BUDGET
in if ine(info.count,info.coverage.total) then LigaturesRejected(ot_error(OtCoverageIndex(),info.span))
  else case+ gsub_ligatures_validate_in(b,info,remaining) of
    | ~Some_vt(e) => LigaturesRejected(e) | ~None_vt() => let
      val cached: GsubLigatureInfo= @{span=info.span,coverage=info.coverage,count=info.count,glyphs=info.glyphs,
        maximum=gsub_ligature_maximum_in(b,info)}
    in LigaturesAccepted(GsubLigatures(cached)) end end
fun covered {n,o,l,c:nat | o + l <= n; 6 + 2*c <= l}(b: !BufN(n),s: OtSpanAt(o,l),glyphs: int,count: int(c)): GsubLigaturesRead = let
  val child=ot_child_n{n,o,l}(s,ot_u16n(b,s,2),6+2*count)
in case+ child.kind of
  | ChildMissing() => LigaturesRejected(ot_error(OtBounds(),s))
  | ChildInvalid() => LigaturesRejected(ot_error(OtBounds(),s))
  | ChildPresent() => case+ ot_coverage_parse_n(b,child.span,glyphs) of
    | ~CoverageRejected(e) => LigaturesRejected(e)
    | ~CoverageAccepted(c) => accepted(b,@{span=s,coverage=c,count=count,glyphs=glyphs,maximum=0}) end
fun parse_at {n,o,l:nat | o + l <= n}(b: !BufN(n),s: OtSpanAt(o,l),glyphs: int): GsubLigaturesRead =
  if s.length < 6 then LigaturesRejected(ot_error(OtBounds(),s))
  else if not(ot_glyph_domain_valid(glyphs)) then LigaturesRejected(ot_error(OtGlyphDomain(),s))
  else if ot_u16n(b,s,0) != 1 then LigaturesRejected(ot_error(OtFormat(),s)) else let val count=ot_u16n(b,s,4) in
    if 6 + 2*count > s.length then LigaturesRejected(ot_error(OtBounds(),s))
    else covered(b,s,glyphs,count) end
fun parse_bound {n:nat}(b: !BufN(n),s0: OtSpan,glyphs: int): GsubLigaturesRead = let val s=ot_span_lift(s0) in
  if ot_span_in(bufn_len(b),s) then parse_at(b,s,glyphs) else LigaturesRejected(ot_error(OtBounds(),s0)) end
implement gsub_ligatures_parse_in(b,s,glyphs) = parse_bound(b,s,glyphs)
implement gsub_ligatures_parse(b,s,glyphs) = let
  val () = buf_index_borrow(b)
  val r = gsub_ligatures_parse_in(b,s,glyphs)
  val () = buf_unindex_borrow(b)
in r end
