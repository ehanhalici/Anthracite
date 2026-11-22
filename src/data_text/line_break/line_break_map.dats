#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_break_map.sats"

(* One byte per slot of two flags: bit 0 is a break opportunity, bit 1 a
   mandatory break (written with bit 0). Every byte reads as a boundary. *)
fun stored(boundary: LineBreak): int = case+ boundary of
  | BreakForbidden() => 0 | BreakOptional() => 1 | BreakMandatory() => 3
fun loaded(byte: int): LineBreak =
  if ige(imod(byte,4),2) then BreakMandatory() else if ieq(imod(byte,2),1) then BreakOptional() else BreakForbidden()

implement line_breaks_make{n}(count) = LineBreakMap(bufn_make(count+1),count)

(* The one parse of a slot index 0..count: out of range stops the process. *)
fun slot{n:nat}(map: !LineBreakMapOf(n),index: int): [k:nat | k < n+1] int(k) = let
  val+ LineBreakMap(b,n) = map
in airlock_below(index,n+1) end
implement line_breaks_put(map,index,decision) = let
  val k = slot(map,index)
  val+ LineBreakMap(b,n) = map
in bufn_set(b,k,stored(decision)) end
implement line_break_at(map,index) = let
  val k = slot(map,index)
  val+ LineBreakMap(b,n) = map
in loaded(bufn_get(b,k)) end
implement line_break_count(map) = let val+ LineBreakMap(b,n) = map in n end
implement line_breaks_dispose(map) = let val+ ~LineBreakMap(b,n) = map in bufn_free(b) end
