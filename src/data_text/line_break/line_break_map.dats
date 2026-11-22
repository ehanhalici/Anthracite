#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_break_map.sats"
#include "data_text/unicode/buf_view.hats"

implement line_breaks_make(count) = LineBreakMap(buf_make(iadd(count,1)),count)
implement line_breaks_put(map,index,decision) = case+ map of
  | @LineBreakMap(b,n) => let val () = field_set(b,index,line_break_code(decision)) in fold@(map) end
implement line_break_at(map,index) = case+ map of
  | @LineBreakMap(b,n) => let
      val k = field_get(b,airlock_below(index,airlock_pos(iadd(n,1)))) prval () = fold@(map)
    in line_break_of(k) end
implement line_break_count(map) = let val+ LineBreakMap(b,n) = map in n end
implement line_breaks_dispose(map) = let val+ ~LineBreakMap(b,n) = map in buf_free(b) end
