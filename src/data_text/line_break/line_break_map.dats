#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_break_map.sats"

implement line_breaks_make{n}(count) = LineBreakMap(bufn_make(count+1),count)

(* The one parse of a slot index 0..count: out of range stops the process. *)
fun slot{n:nat}(map: !LineBreakMapOf(n),index: int): [k:nat | k < n+1] int(k) = let
  val+ LineBreakMap(b,n) = map
in airlock_below(index,n+1) end
implement line_breaks_put(map,index,decision) = let
  val k = slot(map,index)
  val+ LineBreakMap(b,n) = map
in bufn_set(b,k,line_break_code(decision)) end
implement line_break_at(map,index) = let
  val k = slot(map,index)
  val+ LineBreakMap(b,n) = map
in line_break_of(bufn_get(b,k)) end
implement line_break_count(map) = let val+ LineBreakMap(b,n) = map in n end
implement line_breaks_dispose(map) = let val+ ~LineBreakMap(b,n) = map in bufn_free(b) end
