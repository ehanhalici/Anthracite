#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "data_font/opentype/substitution/gsub_reverse.sats"
fun member{n,s:nat | s < n}(b: !Buf,cache: !OtCoverageCache(n,n),slot: int(s),glyph: int): bool = let
  val c=ot_cov_cache_get(cache,slot)
  val result=ot_coverage_index(b,c,glyph)
in result.found end
(* Reads input[s-1-i], i < n, with i+n <= s and 4*s <= c. *)
(* Slots 1..back of the back+look+1 rows. *)
fun backtrack {fuel,i,s,c:nat}{n:nat | i+fuel <= s; 4*s <= c; i+fuel < n} .<fuel>. (fuel: int(fuel),b: !Buf,cache: !OtCoverageCache(n,n),
  input: !BufN(c),start: int(s),i: int(i)): bool =
  if fuel = 0 then true else
    if not(member(b,cache,i+1,bufn_get32(input,start-1-i))) then false
    else backtrack(fuel-1,b,cache,input,start,i+1)
(* Reads input[s+1+i], i < n, inside the c bytes: 4*(s+1+i+n) <= c. *)
fun lookahead {fuel,i,s,c,sl:nat}{n:nat | 4*(s+1+i+fuel) <= c; sl+i+fuel <= n} .<fuel>. (fuel: int(fuel),b: !Buf,cache: !OtCoverageCache(n,n),
  input: !BufN(c),start: int(s),slot: int(sl),i: int(i)): bool =
  if fuel = 0 then true else
    if not(member(b,cache,slot+i,bufn_get32(input,start+1+i))) then false
    else lookahead(fuel-1,b,cache,input,start,slot,i+1)
fun fitted {c,k,s,b,l:nat | s < k; 4*k <= c}(bt: !Buf,info: GsubReverseInfo(b,l),cache: !OtCoverageCache(b+l+1,b+l+1),input: !BufN(c),count: int(k),start: int(s),
  index: int,glyph: int): GsubSingleResult = let
  val miss: GsubSingleResult= @{matched=false,glyph=glyph}
in if info.back > start then miss else if info.look >= count-start then miss
  else if backtrack(info.back,bt,cache,input,start,0) then
    (if lookahead(info.look,bt,cache,input,start,info.back+1,0)
      then @{matched=true,glyph=ot_u16(bt,info.span,iadd(info.output,imul(index,2)))} else miss) else miss end
(* count and start are parsed once against the column: a window that does not fit it is a no-match. *)
implement gsub_reverse_match(b,table,input,count,start) = let
  val k=airlock_int(count) and s=airlock_int(start)
  val miss: GsubSingleResult= @{matched=false,glyph=0}
in if k < 0 then miss else if s < 0 then miss else if s >= k then miss
  else if 4*k <= bufn_capacity(input) then let
    val+ GsubReverse(info,cache)=table
    val glyph=bufn_get32(input,s)
    val first=ot_coverage_index(b,ot_cov_cache_get(cache,0),glyph)
  in if first.found then fitted(b,info,cache,input,k,s,first.index,glyph) else @{matched=false,glyph=glyph} end
  else miss end
implement gsub_reverse_dispose(table) = let val+ ~GsubReverse(info,cache)=table in ot_cov_cache_dispose(cache) end
