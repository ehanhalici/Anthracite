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

fun plat_read_buf(p: !Plat, ev: &event, dst: !Buf, cap: int): int =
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
    val () = buf_set_len(dst, if nr > 0 then nr else 0)
  in if nr > 0 then ClipReceived() else ClipRefused() end
  else ClipTimedOut()
end

fun clip_wait_fuel_exhausted(): ClipOutcome = let val () = anth_die_void() in ClipTimedOut() end

fun clip_wait_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), p: !Plat, data: ptr, n: int,
  dst: !Buf, deadline: lint): ClipOutcome =
  if not(recursion_fuel_available(recfuel)) then clip_wait_fuel_exhausted()
  else if mono_ns() >= deadline then ClipTimedOut()
  else if plat_pending(p) = 0 then let val () = seen_int(plat_wait(p, CLIP_WAIT_MS)) in
    clip_wait_with_fuel(recfuel - 1, p, data, n, dst, deadline) end
  else let
    var ev: event
    val () = plat_next(p, ev)
    val outcome = take_sel(p, ev, data, n, dst)
  in case+ outcome of
    | ClipTimedOut() => clip_wait_with_fuel(recfuel - 1, p, data, n, dst, deadline)
    | ClipReceived() => outcome | ClipRefused() => outcome | ClipLost() => outcome end

fun clip_attempt(p: !Plat, data: ptr, n: int, dst: !Buf): ClipOutcome = let
  val () = plat_own(p, false)
in if not(plat_owns(p, false)) then ClipLost() else let
    val () = plat_paste(p, false)
  in clip_wait_with_fuel(airlock_nat(MAX_REC_FUEL), p, data, n, dst, mono_ns() + CLIP_ATTEMPT_NS) end end

fun clip_attempts{k:nat} .<k>. (left: int(k), p: !Plat, data: ptr, n: int, dst: !Buf): ClipOutcome = let
  val outcome = clip_attempt(p, data, n, dst)
  val () = println!("event=clipboard_selftest attempt=", CLIP_ATTEMPTS - left + 1, " outcome=", outcome_name(outcome))
in if left <= 1 then outcome else if outcome_retry(outcome) then clip_attempts(left - 1, p, data, n, dst) else outcome end

fun same_text_fuel_exhausted(b: !Buf, s: string, i: int): int = anth_die_int()

fun same_text_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), b: !Buf, s: string, i: int): int =
  if recursion_fuel_available(recfuel) then (
    if i >= c_strlen(s) then 1
    else if buf_get(b, i) <> c_str_byte(s, i) then 0
    else same_text_with_fuel(recfuel - 1, b, s, i + 1)
  ) else same_text_fuel_exhausted(b, s, i)

fun same_text(b: !Buf, s: string, i: int): int =
  same_text_with_fuel(airlock_nat(MAX_REC_FUEL), b, s, i)

fun clip_match(b: !Buf, s: string, n: int): int =
  if buf_len(b) <> n then 0 else same_text(b, s, 0)

fun drain_pending_fuel_exhausted(p: !Plat): void = anth_die_void()

fun drain_pending_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), p: !Plat): void =
  if recursion_fuel_available(recfuel) then (
    if plat_pending(p) = 0 then ()
    else let
      var ev: event
      val () = plat_next(p, ev)
    in
      drain_pending_with_fuel(recfuel - 1, p)
    end
  ) else drain_pending_fuel_exhausted(p)

fun drain_pending(p: !Plat): void =
  drain_pending_with_fuel(airlock_nat(MAX_REC_FUEL), p)

implement clipboard_selftest(p) = let
  val text = "anthracite"
  val dst = buf_make(64)
  val outcome = clip_attempts(CLIP_ATTEMPTS, p, c_str_ptr(text), c_strlen(text), dst)
  val received = (case+ outcome of | ClipReceived() => true | ClipRefused() => false
    | ClipLost() => false | ClipTimedOut() => false): bool
  val clip_ok = if received then clip_match(dst, text, buf_len(dst)) else 0
  val () = buf_free(dst)
  val () = drain_pending(p)
in
  clip_ok
end
