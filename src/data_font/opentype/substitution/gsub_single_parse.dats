#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "data_font/opentype/substitution/gsub_single_work.sats"
fun signed16_of(raw: int): int = if ige(raw,WORD16_SIGN_BIT) then isub(raw,WORD16_MODULUS) else raw
fun delta {n,o,l:nat | o + l <= n; 6 <= l}(b: !BufN(n),s: OtSpanAt(o,l),c: OtCoverageInfo,glyphs: int): GsubSingleRead = let
  val d=signed16_of(ot_u16n(b,s,4))
in if not(gsub_delta_valid(b,c,d,glyphs)) then SingleRejected(ot_error(OtGlyphDomain(),s))
  else SingleAccepted(GsubSingle(@{span=s,coverage=c,encoding=GsubDelta(),delta=d,count=c.total,glyphs=glyphs})) end
fun array {n,o,l,c0:nat | o + l <= n; 6 + 2*c0 <= l}(b: !BufN(n),s: OtSpanAt(o,l),c: OtCoverageInfo,glyphs: int,count: int(c0)): GsubSingleRead =
  if ine(c.total,count) then SingleRejected(ot_error(OtCoverageIndex(),s))
  else if not(gsub_array_valid(b,s,count,glyphs)) then SingleRejected(ot_error(OtGlyphDomain(),s))
  else SingleAccepted(GsubSingle(@{span=s,coverage=c,encoding=GsubArray(),delta=0,count=count,glyphs=glyphs}))
fun covered_delta {n,o,l:nat | o + l <= n; 6 <= l}(b: !BufN(n),s: OtSpanAt(o,l),child: OtChildOf(n),glyphs: int): GsubSingleRead =
  case+ child.kind of
  | ChildMissing() => SingleRejected(ot_error(OtBounds(),s))
  | ChildInvalid() => SingleRejected(ot_error(OtBounds(),s))
  | ChildPresent() => (case+ ot_coverage_parse_n(b,child.span,glyphs) of
    | ~CoverageRejected(e) => SingleRejected(e)
    | ~CoverageAccepted(c) => delta(b,s,c,glyphs))
fun covered_array {n,o,l,c0:nat | o + l <= n; 6 + 2*c0 <= l}(b: !BufN(n),s: OtSpanAt(o,l),child: OtChildOf(n),glyphs: int,count: int(c0)): GsubSingleRead =
  case+ child.kind of
  | ChildMissing() => SingleRejected(ot_error(OtBounds(),s))
  | ChildInvalid() => SingleRejected(ot_error(OtBounds(),s))
  | ChildPresent() => (case+ ot_coverage_parse_n(b,child.span,glyphs) of
    | ~CoverageRejected(e) => SingleRejected(e)
    | ~CoverageAccepted(c) => array(b,s,c,glyphs,count))
fun format_of {n,o,l:nat | o + l <= n; 6 <= l}(b: !BufN(n),s: OtSpanAt(o,l),glyphs: int): GsubSingleRead = case+ ot_u16n(b,s,0) of
  | 1 => covered_delta(b,s,ot_child_n{n,o,l}(s,ot_u16n(b,s,2),6),glyphs)
  | 2 => let val count=ot_u16n(b,s,4) in
    if 6 + 2*count > s.length then SingleRejected(ot_error(OtBounds(),s))
    else covered_array(b,s,ot_child_n{n,o,l}(s,ot_u16n(b,s,2),6+2*count),glyphs,count) end
  | _ => SingleRejected(ot_error(OtFormat(),s))
fun parse_at {n,o,l:nat | o + l <= n}(b: !BufN(n),s: OtSpanAt(o,l),glyphs: int): GsubSingleRead =
  if s.length < 6 then SingleRejected(ot_error(OtBounds(),s))
  else if not(ot_glyph_domain_valid(glyphs)) then SingleRejected(ot_error(OtGlyphDomain(),s))
  else format_of(b,s,glyphs)
fun parse_bound {n:nat}(b: !BufN(n),s0: OtSpan,glyphs: int): GsubSingleRead = let val s=ot_span_lift(s0) in
  if ot_span_in(bufn_len(b),s) then parse_at(b,s,glyphs) else SingleRejected(ot_error(OtBounds(),s0)) end
implement gsub_single_parse_in(b,s,glyphs) = parse_bound(b,s,glyphs)
implement gsub_single_parse(b,s,glyphs) = let
  val () = buf_index_borrow(b)
  val r = gsub_single_parse_in(b,s,glyphs)
  val () = buf_unindex_borrow(b)
in r end
