#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_bracket_data.sats"

fun bracket_invalid(): BracketKind = anth_die_box()
fun bracket_exhausted(): int = anth_die_int()

implement bidi_bracket_kind_of(code) = case+ code of
  | 0 => NoBracket() | 1 => OpenBracket() | 2 => CloseBracket() | _ => bracket_invalid()
implement bidi_bracket_kind_code(kind) = case+ kind of
  | NoBracket() => 0 | OpenBracket() => 1 | CloseBracket() => 2
implement bidi_bracket_is_open(kind) = case+ kind of
  | NoBracket() => false | OpenBracket() => true | CloseBracket() => false
implement bidi_bracket_is_close(kind) = case+ kind of
  | NoBracket() => false | OpenBracket() => false | CloseBracket() => true
implement bidi_bracket_canonical(cp) = if ieq(cp,9002) then 12297 else cp

fun row_word{c,n:nat | 12*n <= c}{r:nat | r < n}{f:nat | f < 3}(rows: !BufN(c), count: int(n), r: int(r), field: int(f)): int =
  bufn_get32(rows, 3*r + field)
(* Row of cp by binary search, ~1 when absent. *)
fun find{c,n:nat | 12*n <= c}{f:nat} .<f>. (fuel: int(f), rows: !BufN(c), count: int(n), cp: int, low: natLte(n), high: natLte(n)): int =
  if low >= high then ~1 else if fuel = 0 then bracket_exhausted() else let
    val mid = airlock_int(low + half(high - low))
  in if mid < 0 then ~1 else if mid >= count then ~1 else let val value = row_word(rows, count, mid, 0) in
    if ilt(cp,value) then find(fuel-1,rows,count,cp,low,mid)
    else if igt(cp,value) then find(fuel-1,rows,count,cp,mid + 1,high) else mid end end

implement bidi_bracket_index(data,cp) = let val+ BidiBrackets(rows,count)=data
in find(count + 1,rows,count,cp,0,count) end
implement bidi_bracket_info(data,cp) = let
  val+ BidiBrackets(rows,count) = data
  val index = airlock_int(find(count + 1,rows,count,cp,0,count))
in if index < 0 then @{kind=NoBracket(),paired=cp} else if index >= count then @{kind=NoBracket(),paired=cp}
  else @{kind=bidi_bracket_kind_of(row_word(rows,count,index,2)),paired=row_word(rows,count,index,1)} end

implement bidi_brackets_dispose(data) = let val+ ~BidiBrackets(rows,count) = data in bufn_free(rows) end
