#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "core_platform/platform.sats"
staload "core_platform/x11.sats"
staload "core_runtime/clipboard.sats"

fun plat_read_buf{c:nat}(p: !Plat, ev: &event, dst: !Buf, cap: int(c)): [n:nat | n <= c] int(n) =
  plat_read(p, ev, buf_ptr(dst), cap)

(* One round trip through our own CLIPBOARD selection. Every way it can end is
   a value, so a failure says why (BUG-043: it used to be one opaque clip=0). *)
datatype ClipOutcome =
  | ClipReceived   (* SelectionNotify with data *)
  | ClipRefused    (* SelectionNotify without a property: conversion refused *)
  | ClipLost       (* another client took the selection (SelectionClear / not owner) *)
  | ClipTimedOut   (* no answer before the deadline *)

fun outcome_name(o: ClipOutcome): string = case+ o of
  | ClipReceived() => "received" | ClipRefused() => "refused"
  | ClipLost() => "lost" | ClipTimedOut() => "timed_out"
fun outcome_retry(o: ClipOutcome): bool = case+ o of
  | ClipReceived() => false | ClipTimedOut() => false
  | ClipRefused() => true | ClipLost() => true

(* Time budget per attempt and attempts: unrelated events (motion, expose,
   focus) no longer use up the budget. *)
#define CLIP_ATTEMPT_NS 2000000000L
#define CLIP_WAIT_MS 20
#define CLIP_ATTEMPTS 3

(* Handles one event: answers requests, reads the notify; ClipTimedOut = keep waiting. *)
fun take_sel(p: !Plat, ev: &event, data: ptr, n: int, dst: !Buf): ClipOutcome = let
  val k = event_of(ev_kind(ev))
in
  if is_ev(k, EvSelReq) then let val () = plat_reply(p, ev, data, n) in ClipTimedOut() end
  else if is_ev(k, EvSelClear) then ClipLost()
  else if is_ev(k, EvSelNotify) then let
    val nr = plat_read_buf(p, ev, dst, buf_cap(dst))
    val ok = buf_set_len_checked(dst, if nr > 0 then nr else 0)
  in if nr > 0 andalso ok then ClipReceived() else ClipRefused() end
  else ClipTimedOut()
end

(* The wait is bounded by the deadline and by a natural step budget (a polled
   wait or one handled event per step); an exhausted budget is a timeout. *)
macdef CLIP_WAIT_STEPS = 1000000
(* plat_wait: events ready (>= 0) or a failed poll (< 0); a failure is logged
   and the step budget bounds the retries. *)
fun clip_wait_logged(p: !Plat, ms: int): void = let
  val ready = plat_wait(p, ms)
in if ready < 0 then println!("event=plat_wait status=failed result=", ready) else () end

fun clip_wait_steps {k:nat} .<k>. (left: int(k), p: !Plat, data: ptr, n: int,
  dst: !Buf, deadline: lint): ClipOutcome =
  if left = 0 then ClipTimedOut()
  else if mono_ns() >= deadline then ClipTimedOut()
  else if plat_pending(p) = 0 then let val () = clip_wait_logged(p, CLIP_WAIT_MS) in
    clip_wait_steps(left - 1, p, data, n, dst, deadline) end
  else let
    var ev: event
    val () = plat_next(p, ev)
    val outcome = take_sel(p, ev, data, n, dst)
  in case+ outcome of
    | ClipTimedOut() => clip_wait_steps(left - 1, p, data, n, dst, deadline)
    | ClipReceived() => outcome | ClipRefused() => outcome | ClipLost() => outcome end

fun clip_attempt(p: !Plat, data: ptr, n: int, dst: !Buf): ClipOutcome = let
  val () = plat_own(p, false)
in if not(plat_owns(p, false)) then ClipLost() else let
    val () = plat_paste(p, false)
  in clip_wait_steps(CLIP_WAIT_STEPS, p, data, n, dst, mono_ns() + CLIP_ATTEMPT_NS) end end

fun clip_attempts{k:nat} .<k>. (left: int(k), p: !Plat, data: ptr, n: int, dst: !Buf): ClipOutcome = let
  val outcome = clip_attempt(p, data, n, dst)
  val () = println!("event=clipboard_selftest attempt=", CLIP_ATTEMPTS - left + 1, " outcome=", outcome_name(outcome))
in if left <= 1 then outcome else if outcome_retry(outcome) then clip_attempts(left - 1, p, data, n, dst) else outcome end

(* The received bytes (n of them, inside the capacity c) equal the text. *)
fun same_text_from {c,n,i:nat | n <= c; i <= n} .<n-i>. (b: !BufN(c), n: int(n), s: string, i: int(i)): [r:nat | r <= 1] int(r) =
  if i >= n then 1
  else if bufn_get(b, i) <> c_str_byte(s, i) then 0
  else same_text_from(b, n, s, i + 1)

fun clip_match {c:nat} (b: !BufN(c), s: string): [r:nat | r <= 1] int(r) = let
  val len = bufn_len(b)
  val m = airlock_int(c_strlen(s))
in if m = len then same_text_from(b, len, s, 0) else 0 end

fun clip_result {c:nat} (received: bool, b: !BufN(c), s: string): [r:nat | r <= 1] int(r) =
  if received then clip_match(b, s) else 0

(* One pending event per step; the step budget is the same as the wait's. *)
fun drain_pending_steps {k:nat} .<k>. (left: int(k), p: !Plat): void =
  if left = 0 then ()
  else if plat_pending(p) = 0 then ()
  else let
    var ev: event
    val () = plat_next(p, ev)
  in
    drain_pending_steps(left - 1, p)
  end

fun drain_pending(p: !Plat): void =
  drain_pending_steps(CLIP_WAIT_STEPS, p)

implement clipboard_selftest(p) = let
  val text = "anthracite"
  val dst = buf_make(64)
  val outcome = clip_attempts(CLIP_ATTEMPTS, p, c_str_ptr(text), c_strlen(text), dst)
  val received = (case+ outcome of | ClipReceived() => true | ClipRefused() => false
    | ClipLost() => false | ClipTimedOut() => false): bool
  val indexed = buf_index_open(dst)
  val clip_ok = clip_result(received, indexed, text)
  val () = bufn_free(indexed)
  val () = drain_pending(p)
in
  clip_ok
end
