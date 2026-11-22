#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_mirror.sats"
fun mirror_exhausted(): int = anth_die_int()

fun search{c,n:nat | 8*n <= c}{f:nat} .<f>. (fuel: int(f), rows: !BufN(c), count: int(n), cp: int, low: natLte(n), high: natLte(n)): int =
  if low >= high then cp else if fuel = 0 then mirror_exhausted() else let
    val mid = airlock_int(low + half(high - low))
  in if mid < 0 then cp else if mid >= count then cp else let val value = bufn_get32(rows, 2*mid) in
    if ilt(cp,value) then search(fuel-1,rows,count,cp,low,mid)
    else if igt(cp,value) then search(fuel-1,rows,count,cp,mid + 1,high)
    else bufn_get32(rows, 2*mid + 1) end end

implement bidi_mirror_codepoint(data,cp,level) =
  if ieq(imod(level,2),0) then cp else let
    val+ BidiMirrors(rows,count) = data
  in search(count + 1,rows,count,cp,0,count) end

implement bidi_mirrors_dispose(data) = let val+ ~BidiMirrors(rows,count) = data in bufn_free(rows) end
