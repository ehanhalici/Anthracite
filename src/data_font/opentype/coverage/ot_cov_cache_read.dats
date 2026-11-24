#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "data_font/opentype/coverage/ot_cov_cache_work.sats"
(* The offset word of the target lies inside the span (field + 2 <= length): a proven read. *)
fun child{n,c,i:nat | 4*i+4 <= c}(b: !BufN(n),s0: OtSpan,fields: !BufN(c),index: int(i),floor: int): OtChild = let
  val s=ot_span_lift(s0)
  val field=airlock_int(bufn_get32(fields,index))
in if not(ot_span_in(bufn_len(b),s)) then @{kind=ChildInvalid(),span= @{offset=0,length=0}}
  else if field < 0 then @{kind=ChildInvalid(),span= @{offset=0,length=0}}
  else if field > s.length - 2 then @{kind=ChildInvalid(),span= @{offset=0,length=0}}
  else ot_optional_child(s0,ot_u16n(b,s,field),floor) end
fun parse_target {n:nat} (b: !BufN(n),s: OtSpan,target: OtChild,glyphs: int,remaining: &int >> _): OtCoverageRead =
  case+ target.kind of
  | ChildMissing() => CoverageRejected(ot_error(OtBounds(),s))
  | ChildInvalid() => CoverageRejected(ot_error(OtBounds(),s))
  | ChildPresent() => ot_cov_cache_parse_child_in(b,target,glyphs,remaining)
fun fill {n,i,c,m:nat | i <= m; 4*m <= c} .<m-i>. (b: !BufN(n),s: OtSpan,fields: !BufN(c),floor: int,
  glyphs: int,cache: OtCoverageCache(m,i),remaining: &int >> _): OtCoverageCacheRead = let
  val count=ot_cov_cache_count(cache)
  val index=ot_cov_cache_filled(cache)
in if index = count then CoverageCacheAccepted(cache) else let
    val target=child(b,s,fields,index,floor)
  in case+ parse_target(b,s,target,glyphs,remaining) of
    | ~CoverageRejected(e) => let val ()=ot_cov_cache_dispose(cache) in CoverageCacheRejected(e) end
    | ~CoverageAccepted(c) => fill(b,s,fields,floor,glyphs,ot_cov_cache_append(cache,c),remaining) end end
implement ot_cov_cache_read_n{n}(b,s,fields,floor,glyphs) =
  if not(ot_span_in(bufn_len(b),ot_span_lift(s))) orelse ine(imod(buf_len(fields),4),0) orelse ilt(floor,0)
    orelse igt(floor,s.length) then CoverageCacheRejected(ot_error(OtBounds(),s))
  else if not(ot_glyph_domain_valid(glyphs)) then CoverageCacheRejected(ot_error(OtGlyphDomain(),s)) else let
    var remaining: int=OT_WORK_BUDGET
    val () = buf_index_var(fields)
    val len=bufn_len(fields)
    val count=len / 4
    val read=fill(b,s,fields,floor,glyphs,ot_cov_cache_make(count),remaining)
    val () = buf_unindex_var(fields)
  in read end
implement ot_cov_cache_read(b,s,fields,floor,glyphs) = let
  val () = buf_index_borrow(b)
  val r = ot_cov_cache_read_n(b,s,fields,floor,glyphs)
  val () = buf_unindex_borrow(b)
in r end
