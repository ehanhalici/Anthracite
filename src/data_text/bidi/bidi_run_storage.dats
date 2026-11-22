#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_runs.sats"
#include "data_text/unicode/buf_view.hats"

implement bidi_runs_make(capacity) = let
  val size = imul(capacity,4)
  val active = buf_make(size)
  val mapping = buf_make(size)
  val starts = buf_make(size)
  val ends = buf_make(size)
  val links = buf_make(size)
  val incoming = buf_make(size)
  val before = buf_make(size)
  val after = buf_make(size)
  val levels = buf_make(size)
in BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) end

implement bidi_runs_dispose(runs) = let
  val+ ~BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) = runs
  val () = buf_free(active)
  val () = buf_free(mapping)
  val () = buf_free(starts)
  val () = buf_free(ends)
  val () = buf_free(links)
  val () = buf_free(incoming)
  val () = buf_free(before)
  val () = buf_free(after)
in buf_free(levels) end

implement bidi_run_active(runs,i) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val k = field_get32(active,i) prval () = fold@(runs) in k end
implement bidi_run_set_active(runs,i,value) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val () = field_set32(active,i,value) in fold@(runs) end
implement bidi_run_map(runs,i) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val k = field_get32(mapping,i) prval () = fold@(runs) in k end
implement bidi_run_set_map(runs,i,value) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val () = field_set32(mapping,i,value) in fold@(runs) end
implement bidi_run_start(runs,i) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val k = field_get32(starts,i) prval () = fold@(runs) in k end
implement bidi_run_set_start(runs,i,value) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val () = field_set32(starts,i,value) in fold@(runs) end
implement bidi_run_end(runs,i) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val k = field_get32(ends,i) prval () = fold@(runs) in k end
implement bidi_run_set_end(runs,i,value) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val () = field_set32(ends,i,value) in fold@(runs) end
implement bidi_run_next(runs,i) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val k = field_get32(links,i) prval () = fold@(runs) in k end
implement bidi_run_set_next(runs,i,value) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val () = field_set32(links,i,value) in fold@(runs) end
implement bidi_run_before(runs,i) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val k = field_get32(before,i) prval () = fold@(runs) in k end
implement bidi_run_set_before(runs,i,value) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val () = field_set32(before,i,value) in fold@(runs) end
implement bidi_run_after(runs,i) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val k = field_get32(after,i) prval () = fold@(runs) in k end
implement bidi_run_set_after(runs,i,value) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val () = field_set32(after,i,value) in fold@(runs) end
implement bidi_run_level(runs,i) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val k = field_get32(levels,i) prval () = fold@(runs) in k end
implement bidi_run_set_level(runs,i,value) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val () = field_set32(levels,i,value) in fold@(runs) end
implement bidi_run_incoming(runs,i) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val k = field_get32(incoming,i) prval () = fold@(runs) in igt(k,0) end
implement bidi_run_set_incoming(runs,i) = case+ runs of
  | @BidiRuns(active,mapping,starts,ends,links,incoming,before,after,levels) => let
      val () = field_set32(incoming,i,1) in fold@(runs) end
