#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_runs.sats"
#include "data_text/unicode/buf_slot.hats"

implement bidi_runs_make{n}(capacity) = let
  val size = 4*capacity
in BidiRuns(alloc(size),alloc(size),alloc(size),alloc(size),alloc(size),alloc(size),alloc(size),alloc(size),alloc(size),capacity) end

implement bidi_runs_dispose(runs) = let
  val+ ~BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val () = bufn_free(active)
  val () = bufn_free(mapping)
  val () = bufn_free(starts)
  val () = bufn_free(ends)
  val () = bufn_free(links)
  val () = bufn_free(incoming)
  val () = bufn_free(before)
  val () = bufn_free(after)
in bufn_free(levels) end

implement bidi_run_active(runs,i) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_get32(active,k) else anth_die_int() end
implement bidi_run_set_active(runs,i,value) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_set32(active,k,value) else anth_die_void() end
implement bidi_run_map(runs,i) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_get32(mapping,k) else anth_die_int() end
implement bidi_run_set_map(runs,i,value) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_set32(mapping,k,value) else anth_die_void() end
implement bidi_run_start(runs,i) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_get32(starts,k) else anth_die_int() end
implement bidi_run_set_start(runs,i,value) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_set32(starts,k,value) else anth_die_void() end
implement bidi_run_end(runs,i) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_get32(ends,k) else anth_die_int() end
implement bidi_run_set_end(runs,i,value) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_set32(ends,k,value) else anth_die_void() end
implement bidi_run_next(runs,i) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_get32(links,k) else anth_die_int() end
implement bidi_run_set_next(runs,i,value) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_set32(links,k,value) else anth_die_void() end
implement bidi_run_before(runs,i) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_get32(before,k) else anth_die_int() end
implement bidi_run_set_before(runs,i,value) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_set32(before,k,value) else anth_die_void() end
implement bidi_run_after(runs,i) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_get32(after,k) else anth_die_int() end
implement bidi_run_set_after(runs,i,value) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_set32(after,k,value) else anth_die_void() end
implement bidi_run_level(runs,i) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_get32(levels,k) else anth_die_int() end
implement bidi_run_set_level(runs,i,value) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_set32(levels,k,value) else anth_die_void() end
implement bidi_run_incoming(runs,i) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then igt(bufn_get32(incoming,k),0) else anth_die_bool() end
implement bidi_run_set_incoming(runs,i) = let
  val+ BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels,n) = runs
  val k = slot_check(i,n)
in if k >= 0 then bufn_set32(incoming,k,1) else anth_die_void() end
