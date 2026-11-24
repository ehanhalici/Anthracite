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
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "data_font/opentype/context/ot_context.sats"
staload "data_font/opentype/context/ot_context_work.sats"
staload "data_font/opentype/context/ot_context_header.sats"
fun consume{kind:int}(info: OtContextInfo,domain: OtLayoutDomain(kind),
  fields: Buf,result: OtCoverageCacheRead): OtContextRead(kind) = let val ()=buf_free(fields) in
  case+ result of
  | ~CoverageCacheRejected(e) => ContextRejected(e)
  | ~CoverageCacheAccepted(cache) => if ot_cov_cache_count(cache) > 0 then ContextAccepted(OtContextProgram(info,domain,cache))
    else let val ()=ot_cov_cache_dispose(cache) in ContextRejected(ot_error(OtReference(),info.span)) end end
fun coverages{kind:int}{n:nat}(b: !BufN(n),info: OtContextInfo,domain: OtLayoutDomain(kind)): OtContextRead(kind) = let
  var fields: Buf=ot_context_fields(info)
val result=ot_cov_cache_read_n(b,info.span,fields,info.floor,info.glyphs)
in consume(info,domain,fields,result) end
fun validated{kind:int}{n,o,l:nat | o + l <= n}(b: !BufN(n),sp: OtSpanAt(o,l),info: OtContextInfo,domain: OtLayoutDomain(kind)): OtContextRead(kind) =
  case+ ot_context_validate(b,sp,info,domain) of
  | ~Some_vt(e) => ContextRejected(e) | ~None_vt() => coverages(b,info,domain)
implement ot_context_parse_n{kind}{n,o,l}(b,s,glyphs,lookups,domain,mode) =
  case+ ot_context_header_parse(b,s,glyphs,lookups,mode) of
  | ~ContextHeaderRejected(e) => ContextRejected(e)
  | ~ContextHeaderAccepted(info) => validated(b,s,info,domain)
fun parse_bound{kind:int}{n:nat}(b: !BufN(n),s0: OtSpan,glyphs: int,lookups: int,domain: OtLayoutDomain(kind),mode: OtContextMode): OtContextRead(kind) = let
  val s=ot_span_lift(s0)
in if ot_span_in(bufn_len(b),s) then ot_context_parse_n(b,s,glyphs,lookups,domain,mode)
  else ContextRejected(ot_error(OtBounds(),s0)) end
implement ot_context_parse_in(b,s,glyphs,lookups,domain,mode) = parse_bound(b,s,glyphs,lookups,domain,mode)
implement ot_context_parse(b,s,glyphs,lookups,domain,mode) = let
  val () = buf_index_borrow(b)
  val r = ot_context_parse_in(b,s,glyphs,lookups,domain,mode)
  val () = buf_unindex_borrow(b)
in r end
