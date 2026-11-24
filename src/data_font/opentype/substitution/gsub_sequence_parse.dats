#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
fun accepted{kind:int}{n:nat}(b: !BufN(n),info: GsubSequenceInfo,domain: GsubSequenceDomain(kind),
  remaining: &int >> _): GsubSequencesRead(kind) =
  if ine(info.count,info.coverage.total) then SequencesRejected(ot_error(OtCoverageIndex(),info.span))
  else case+ gsub_sequences_validate_in(b,info,domain,remaining) of
    | ~Some_vt(e) => SequencesRejected(e) | ~None_vt() => SequencesAccepted(GsubSequences(info))
fun covered{kind:int}{n,o,l,c:nat | o + l <= n; 6 + 2*c <= l}(b: !BufN(n),s: OtSpanAt(o,l),glyphs: int,count: int(c),
  domain: GsubSequenceDomain(kind),remaining: &int >> _): GsubSequencesRead(kind) = let
  val child=ot_child_n{n,o,l}(s,ot_u16n(b,s,2),6+2*count)
in case+ child.kind of
  | ChildMissing() => SequencesRejected(ot_error(OtBounds(),s))
  | ChildInvalid() => SequencesRejected(ot_error(OtBounds(),s))
  | ChildPresent() => case+ ot_coverage_parse_n(b,child.span,glyphs) of
    | ~CoverageRejected(e) => SequencesRejected(e)
    | ~CoverageAccepted(c) => accepted(b,@{span=s,coverage=c,count=count,glyphs=glyphs},domain,remaining) end
fun parse_at{kind:int}{n,o,l:nat | o + l <= n}(b: !BufN(n),s: OtSpanAt(o,l),glyphs: int,
  domain: GsubSequenceDomain(kind),remaining: &int >> _): GsubSequencesRead(kind) =
  if s.length < 6 then SequencesRejected(ot_error(OtBounds(),s))
  else if not(ot_glyph_domain_valid(glyphs)) then SequencesRejected(ot_error(OtGlyphDomain(),s))
  else if ot_u16n(b,s,0) != 1 then SequencesRejected(ot_error(OtFormat(),s)) else let
    val count=ot_u16n(b,s,4)
  in if 6 + 2*count > s.length then SequencesRejected(ot_error(OtBounds(),s))
    else if not(ot_layout_charge(remaining,iadd(count,1))) then SequencesRejected(ot_error(OtCapacity(),s))
    else covered(b,s,glyphs,count,domain,remaining) end
fun parse_bound{kind:int}{n:nat}(b: !BufN(n),s0: OtSpan,glyphs: int,domain: GsubSequenceDomain(kind),
  remaining: &int >> _): GsubSequencesRead(kind) = let val s=ot_span_lift(s0) in
  if ot_span_in(bufn_len(b),s) then parse_at(b,s,glyphs,domain,remaining)
  else SequencesRejected(ot_error(OtBounds(),s0)) end
implement gsub_sequences_parse_work_in(b,s,glyphs,domain,remaining) = parse_bound(b,s,glyphs,domain,remaining)
implement gsub_sequences_parse_work(b,s,glyphs,domain,remaining) = let
  val () = buf_index_borrow(b)
  val r = gsub_sequences_parse_work_in(b,s,glyphs,domain,remaining)
  val () = buf_unindex_borrow(b)
in r end
implement gsub_sequences_parse_in(b,s,glyphs,domain) = let var remaining: int=OT_WORK_BUDGET in
  gsub_sequences_parse_work_in(b,s,glyphs,domain,remaining) end
implement gsub_sequences_parse(b,s,glyphs,domain) = let
  val () = buf_index_borrow(b)
  val r = gsub_sequences_parse_in(b,s,glyphs,domain)
  val () = buf_unindex_borrow(b)
in r end
