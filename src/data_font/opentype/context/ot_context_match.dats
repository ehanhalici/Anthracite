#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/context/ot_context.sats"
staload "data_font/opentype/context/ot_context_match_work.sats"
fun unbound{kind:int}(domain: OtLayoutDomain(kind)): OtContextMatch(kind) = let
  val ()=println!("event=context_match status=rejected reason=program_outside_image") in ot_context_missing(domain) end
fun sets{kind:int}{nb,o,l:nat | o + l <= nb}{n:pos}{c,k,s:nat | s < k; 4*k <= c}(b: !BufN(nb),sp: OtSpanAt(o,l),info: OtContextInfo,domain: OtLayoutDomain(kind),
  cache: !OtCoverageCache(n,n),input: !BufN(c),count: int(k),start: int(s),inputLimit: int): OtContextMatch(kind) = let
  val glyph=bufn_get32(input,start)
  val found=ot_coverage_index_n(b,ot_cov_cache_get(cache,0),glyph)
in if not(found.found) then ot_context_missing(domain) else case+ info.encoding of
  | ContextGlyphs() => ot_context_sets_match(b,sp,info,domain,input,count,start,inputLimit,found.index,LiteralGlyph())
  | ContextClasses() => ot_context_sets_match(b,sp,info,domain,input,count,start,inputLimit,
      ot_classdef_value_n(b,info.inputClass,glyph),LiteralClass())
  | ContextCoverages() => ot_context_direct_match(b,info,domain,cache,input,count,start,inputLimit) end
fun limited{kind:int}{nb,o,l:nat | o + l <= nb}{n:pos}{c,k,s:nat | s < k; 4*k <= c}(b: !BufN(nb),sp: OtSpanAt(o,l),info: OtContextInfo,domain: OtLayoutDomain(kind),
  cache: !OtCoverageCache(n,n),input: !BufN(c),count: int(k),start: int(s),inputLimit: int): OtContextMatch(kind) =
  if ilt(inputLimit,0) orelse igt(inputLimit,count-start) then ot_context_missing(domain) else (case+ info.encoding of
  | ContextGlyphs() => sets(b,sp,info,domain,cache,input,count,start,inputLimit)
  | ContextClasses() => sets(b,sp,info,domain,cache,input,count,start,inputLimit)
  | ContextCoverages() => ot_context_direct_match(b,info,domain,cache,input,count,start,inputLimit) )
(* count and start are parsed once against the column: a window that does not fit it is a no-match.
   The program's stored span is bound to the image once per match. *)
implement ot_context_match_bounded_n(b,program,input,count,start,inputLimit) = let val+ OtContextProgram(info,domain,cache)=program
  val k=airlock_int(count) and s=airlock_int(start)
  val sp=ot_span_lift(info.span)
in if k < 0 then ot_context_missing(domain) else if s < 0 then ot_context_missing(domain)
  else if s >= k then ot_context_missing(domain)
  else if 4*k <= bufn_capacity(input) then
    (if ot_span_in(bufn_len(b),sp) then limited(b,sp,info,domain,cache,input,k,s,inputLimit) else unbound(domain))
  else ot_context_missing(domain) end
implement ot_context_match_n(b,program,input,count,start) =
  ot_context_match_bounded_n(b,program,input,count,start,isub(count,start))
implement ot_context_match_bounded(b,program,input,count,start,inputLimit) = let
  val () = buf_index_borrow(b)
  val r = ot_context_match_bounded_n(b,program,input,count,start,inputLimit)
  val () = buf_unindex_borrow(b)
in r end
implement ot_context_match(b,program,input,count,start) =
  ot_context_match_bounded(b,program,input,count,start,isub(count,start))
