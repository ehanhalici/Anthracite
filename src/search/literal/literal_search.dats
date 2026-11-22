#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "data_text/source/text_source.sats"
staload "search/literal/literal_search.sats"
staload "search/literal/literal_work.sats"
(* The query holds m bytes inside its capacity q and the failure table 4*m
   bytes inside f (both checked once when the pattern is built); a state is
   a position in the query, so state < m is the only fact the reads need. *)
fun next_state{q,m,f,n:nat | m <= q; 4*m <= f} .<n>. (fuel: int(n),query: !BufN(q),failure: !BufN(f),m: int(m),state: int,byte: int): int = let
  val s = airlock_int(state)
in
  if s < 0 then 0 else if s >= m then 0
  else if ieq(bufn_get(query,s),byte) then s + 1 else if s <= 0 then 0
  else if fuel = 0 then 0
  else next_state(fuel-1,query,failure,m,bufn_get32(failure,s-1),byte)
end
fun build_failure{q,m,f,i:nat | m <= q; 4*m <= f; i <= m} .<m-i>. (query: !BufN(q),failure: !BufN(f),m: int(m),i: int(i),state: int): void =
  if i >= m then () else let
    val next=next_state(m+1,query,failure,m,state,bufn_get(query,i))
    val ()=bufn_set32(failure,i,next)
  in build_failure(query,failure,m,i+1,next) end
fun pattern_fail{q:nat}(table: LiteralTable,query: BufN(q)): LiteralPattern = let
  val ()=anth_die_drop(table) val ()=anth_die_drop(query) in anth_die_box() end
fun pattern_built{q,m:nat | m <= q}(table: LiteralTable,query: BufN(q),m: int(m)): LiteralPattern = let
  val failure=bufn_make(4*m+4)
  val ()=(if m >= 1 then build_failure(query,failure,m,1,0) else ())
in LiteralPattern(table,query,m,failure) end
fun pattern_open{q:nat}(table: LiteralTable,query: BufN(q),length: int): LiteralPattern = let
  val m=airlock_int(length)
in if m >= 0 then (if m <= bufn_capacity(query) then pattern_built(table,query,m) else pattern_fail(table,query))
  else pattern_fail(table,query) end
fun fold_query(table: !LiteralTable,source: !Buf,query: &Buf >> _,starts: &Buf >> _,ends: &Buf >> _): void =
  let val+ LiteralTable(tb,e)=table in literal_fold(tb,e,source,query,starts,ends) end
fun pattern(table: LiteralTable,source: !Buf): LiteralPattern = let
  var query=buf_make(0) var starts=buf_make(0) var ends=buf_make(0)
  val ()=fold_query(table,source,query,starts,ends) val length=buf_len(query)
  val ()=buf_free(starts) val ()=buf_free(ends)
in pattern_open(table,buf_index_open(query),length) end
implement literal_pattern_open(query,path) =
  if igt(buf_len(query),LITERAL_QUERY_LIMIT_BYTES) orelse igt(fs_size(path),SEARCH_CASE_LIMIT_BYTES) then None_vt() else case+ text_file_read(path) of
  | ~TextFileError(code) => None_vt() | ~TextFile(raw) => (case+ literal_case_open(raw) of
    | ~None_vt() => None_vt() | ~Some_vt(table) => Some_vt(pattern(table,query)))
implement literal_pattern_free(p) = let val+ ~LiteralPattern(table,query,m,failure)=p
  val+ ~LiteralTable(tb,e)=table
  val ()=bufn_free(tb) val ()=bufn_free(query) in bufn_free(failure) end
implement literal_pattern_release(p) = case+ p of | ~None_vt() => () | ~Some_vt(pattern) => literal_pattern_free(pattern)
(* Matches fill the ranges buffer: l result slots (8*l bytes) fit its capacity
   r, checked once; every slot written below is cnt < l. *)
fun scan{q,m,f,tc,sc,ec,rc,n,l,i,cnt:nat | m <= q; 4*m <= f; n <= tc; 4*n <= sc; 4*n <= ec; 8*l <= rc; i <= n; cnt <= l} .<n-i>. (
  query: !BufN(q),failure: !BufN(f),m: int(m),text: !BufN(tc),starts: !BufN(sc),ends: !BufN(ec),n: int(n),
  ranges: !BufN(rc),l: int(l),i: int(i),state: int,cnt: int(cnt)): int =
  if i >= n then cnt else if cnt >= l then cnt else let
    val next=next_state(m+1,query,failure,m,state,bufn_get(text,i))
  in if ieq(next,m) then (
      if m >= 1 then (
        if i + 1 - m >= 0 then let
          val ()=bufn_set32(ranges,2*cnt,bufn_get32(starts,i+1-m))
          val ()=bufn_set32(ranges,2*cnt+1,bufn_get32(ends,i))
        in scan(query,failure,m,text,starts,ends,n,ranges,l,i+1,bufn_get32(failure,m-1),cnt+1) end
        else anth_die_int())
      else anth_die_int())
    else scan(query,failure,m,text,starts,ends,n,ranges,l,i+1,next,cnt) end
fun collect_run{q,m,f,tc,sc,ec,rc:nat | m <= q; 4*m <= f}(
  query: !BufN(q),failure: !BufN(f),m: int(m),text: !BufN(tc),starts: !BufN(sc),ends: !BufN(ec),tlen: int,
  ranges: !BufN(rc),limit: int): int = let
  val n=airlock_int(tlen) val l=airlock_int(limit)
in if n < 0 then anth_die_int() else if l < 0 then anth_die_int()
  else if n > bufn_capacity(text) then anth_die_int()
  else if 4*n > bufn_capacity(starts) then anth_die_int()
  else if 4*n > bufn_capacity(ends) then anth_die_int()
  else if 8*l > bufn_capacity(ranges) then anth_die_int()
  else scan(query,failure,m,text,starts,ends,n,ranges,l,0,0,0) end
fun collect_open{q,m,f:nat | m <= q; 4*m <= f}(
  query: !BufN(q),failure: !BufN(f),m: int(m),text: &Buf >> _,starts: &Buf >> _,ends: &Buf >> _,
  ranges: &Buf >> _,limit: int): int = let
  val tlen=buf_len(text)
  val ()=buf_index_var(text) val ()=buf_index_var(starts) val ()=buf_index_var(ends) val ()=buf_index_var(ranges)
  val count=collect_run(query,failure,m,text,starts,ends,tlen,ranges,limit)
  val ()=buf_unindex_var(text) val ()=buf_unindex_var(starts) val ()=buf_unindex_var(ends) val ()=buf_unindex_var(ranges)
in count end
fun collect_any{q,m,f:nat | m <= q; 4*m <= f}(
  query: !BufN(q),failure: !BufN(f),m: int(m),text: &Buf >> _,starts: &Buf >> _,ends: &Buf >> _,
  ranges: &Buf >> _,limit: int): int =
  if m = 0 then 0 else collect_open(query,failure,m,text,starts,ends,ranges,limit)
fun collect_folded(p: !LiteralPattern,source: !Buf,ranges: &Buf >> _,limit: int): int = let
  val+ LiteralPattern(table,query,m,failure)=p
  var text=buf_make(0) var starts=buf_make(0) var ends=buf_make(0)
  val ()=fold_query(table,source,text,starts,ends)
  val ()=buf_ensure(ranges,imul(imul(limit,LITERAL_RANGE_WORDS),WORD32_BYTES))
  val count=collect_any(query,failure,m,text,starts,ends,ranges,limit)
  val ()=buf_set_len(ranges,imul(imul(count,LITERAL_RANGE_WORDS),WORD32_BYTES))
  val ()=buf_free(text) val ()=buf_free(starts) val ()=buf_free(ends)
in count end
implement literal_collect(p,source,ranges,limit) = let val ()=buf_set_len(ranges,0)
in if igt(buf_len(source),LITERAL_SOURCE_LIMIT_BYTES) orelse ilt(limit,0) orelse igt(limit,LITERAL_MATCH_LIMIT) then ~1
  else collect_folded(p,source,ranges,limit) end
