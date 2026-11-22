#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_break_map.sats"
#include "data_text/unicode/buf_slot.hats"

implement line_breaks_make{n}(count) = LineBreakMap(bufn_make(count+1),count)

implement line_breaks_put(map,index,decision) = let
  val+ LineBreakMap(b,n) = map
  val k = slot_check(index,n+1)
in if k >= 0 then bufn_set(b,k,line_break_code(decision)) else anth_die_void() end
implement line_break_at(map,index) = let
  val+ LineBreakMap(b,n) = map
  val k = slot_check(index,n+1)
in if k >= 0 then line_break_of(bufn_get(b,k)) else anth_die_box() end
implement line_break_count(map) = let val+ LineBreakMap(b,n) = map in n end
implement line_breaks_dispose(map) = let val+ ~LineBreakMap(b,n) = map in bufn_free(b) end
