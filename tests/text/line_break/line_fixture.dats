#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
staload "data_text/utf8/utf8.sats"
staload "text/line_break/line_fixture.sats"

fun fixture_exhausted(): int = anth_die_int()

fun mark{e,k:nat | k < e}(source: !Buf,p: int,expected: !BufN(e),index: int(k)): void = let
  val marker = buf_get(source,iadd(p,1))
in if ine(buf_get(source,p),195) orelse not(ieq(marker,183) orelse ieq(marker,151))
  then let val code=fixture_exhausted() in seen_int(code) end
  else bufn_set(expected,index,if ieq(marker,183) then 1 else 0) end

fun parse {a,b,c,e,fuel,k:nat | 4*(fuel+k) <= a; 4*(fuel+k) <= b; 4*(fuel+k) <= c; fuel+k <= e} .<fuel>. (fuel: int(fuel),source: !Buf,pos: int,en: int,
  cps: !BufN(a),starts: !BufN(b),ends: !BufN(c),expected: !BufN(e),count: int(k)): int =
  if fuel = 0 then fixture_exhausted() else let
    val p = text_skip_space(source,pos,en)
    val () = mark(source,p,expected,count)
    var next: int = text_skip_space(source,iadd(p,2),en)
    val token_start = next
  in if ige(next,en) orelse ieq(buf_get(source,next),35) then count else let
    val cp = text_hex(source,next,en)
    val () = bufn_set32(cps,count,cp)
    val () = bufn_set32(starts,count,token_start)
    val () = bufn_set32(ends,count,next)
  in parse(fuel-1,source,next,en,cps,starts,ends,expected,count+1) end end

implement line_fixture_parse(source,start,en) = let
  val capacity = iadd(isub(en,start),1)
  val [m:int] cap = airlock_pos(imax(capacity,1))
  val cps = bufn_make(4*cap)
  val starts = bufn_make(4*cap)
  val ends = bufn_make(4*cap)
  val expected = bufn_make(cap)
  val count = parse(cap,source,start,en,cps,starts,ends,expected,0)
in LineFixture(ScalarText(buf_index_close(cps),buf_index_close(starts),buf_index_close(ends),count,0),buf_index_close(expected)) end
