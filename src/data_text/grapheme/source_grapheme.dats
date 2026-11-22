#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/grapheme/grapheme.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/grapheme/source_grapheme.sats"
(* invariant: the query arguments describe a readable span with 0 <= at <= length *)
fun exhausted(): int = anth_die_int()
fun failed(): SourceBoundaries = let val n=exhausted()
in @{previous=n,lower=n,upper=n,next=n} end
fun finish(at: int,pos: int,lower: int,previous: int): SourceBoundaries =
  if ieq(at,lower) then @{previous=previous,lower=lower,upper=lower,next=pos}
  else @{previous=lower,lower=lower,upper=pos,next=pos}
(* Every decoded step lies in (pos, n]: n - pos is the metric. *)
fun walk{n,pos:nat | pos <= n} .<n-pos>. (n: int(n),db: !UnicodeDb,b: !Buf,at: int,
  pos: int(pos),state: GraphemeState,lower: int,previous: int): SourceBoundaries =
  if pos >= n then finish(at,n,if ieq(at,n) then n else lower,if ieq(at,n) then lower else previous)
  else let
    val decoded=utf8_advance(b,n,pos)
    val step=grapheme_step(db,state,decoded.value)
  in if step.boundary andalso igt(pos,at) then finish(at,pos,lower,previous)
    else walk(n,db,b,at,decoded.next,step.state,
      if step.boundary then pos else lower,if step.boundary then lower else previous) end
implement source_grapheme_query(db,b,n,at) =
  if ilt(n,0) orelse igt(n,buf_cap(b)) orelse ilt(at,0) orelse igt(at,n) then failed()
  else walk(airlock_nat(n),db,b,at,0,grapheme_initial(),0,0)
