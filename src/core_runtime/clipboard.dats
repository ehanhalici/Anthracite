#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_platform/platform.sats"
staload "core_platform/input.sats"
staload "core_runtime/clipboard.sats"

(* One round trip through our own CLIPBOARD selection. Every way it can end is
   a value, so a failure says why (BUG-043: it used to be one opaque clip=0). *)
datatype ClipOutcome =
    | ClipReceived (* SelectionNotify with data *)
    | ClipRefused (* SelectionNotify without a property: conversion refused *)
    | ClipLost (* another client took the selection (SelectionClear / not owner) *)
    | ClipTimedOut (* no answer before the deadline *)

fun outcome_name(o: ClipOutcome): string =
    case+ o of
    | ClipReceived() => "received"
    | ClipRefused() => "refused"
    | ClipLost() => "lost"
    | ClipTimedOut() => "timed_out"

fun outcome_retry(o: ClipOutcome): bool =
    case+ o of
    | ClipReceived() => false
    | ClipTimedOut() => false
    | ClipRefused() => true
    | ClipLost() => true

(* Time budget per attempt and attempts: unrelated events (motion, expose,
   focus) no longer use up the budget. *)
#define CLIP_ATTEMPT_NS 2000000000L
#define CLIP_WAIT_MS 20
#define CLIP_ATTEMPTS 3

(* The received bytes equal the text: n is at most both lengths, so both reads are proven. *)
fun same_text_from{c,d,n,i:nat | n <= c; n <= d; i <= n} .<n-i>. (
    b: !BufN(c),
    s: !BufN(d),
    n: int(n),
    i: int(i)
): [r:nat | r <= 1] int(r) =
    if i >= n then
        1
    else if bufn_get(b, i) <> bufn_get(s, i) then
        0
    else
        same_text_from(b, s, n, i + 1)

fun clip_match_in{c,d:nat}(b: !BufN(c), s: !BufN(d)): [r:nat | r <= 1] int(r) = let
    val n = bufn_len(b)
    val m = bufn_len(s)
in
    if n = m then same_text_from(b, s, n, 0) else 0
end

fun clip_match{c:nat}(b: !BufN(c), s: &Buf >> _): [r:nat | r <= 1] int(r) = let
    val () = buf_index_var(s)
    val r = clip_match_in(b, s)
    val () = buf_unindex_var(s)
in
    r
end

(* Handles one event: answers requests, reads the pasted bytes; ClipTimedOut = keep waiting.
   matched is 1 when the pasted bytes equal the text. *)
fun take_sel(pf: !Ingress | p: !Plat, ev: Event, data: &Buf >> _, matched: &int >> _): ClipOutcome =
    case+ ev of
    | ~EvSelRequest(req) => let
            val n = buf_len(data)
            val () = ingress_answer_request(pf | p, req, data, n)
        in
            ClipTimedOut()
        end
    | ~EvSelLost() => ClipLost()
    | ~EvPaste(b) => let
            val got = bufn_len(b) > 0
            val () = matched := (if got then clip_match(b, data) else 0)
            val () = bufn_free(b)
        in
            if got then ClipReceived() else ClipRefused()
        end
    | ~EvNone() => ClipTimedOut()
    | ~EvClose() => ClipTimedOut()
    | ~EvExpose() => ClipTimedOut()
    | ~EvResize(_, _) => ClipTimedOut()
    | ~EvKey(k) => let
            val () = key_press_free(k)
        in
            ClipTimedOut()
        end
    | ~EvText(k, b) => let
            val () = key_press_free(k)
            val () = bufn_free(b)
        in
            ClipTimedOut()
        end
    | ~EvButton(_, _) => ClipTimedOut()
    | ~EvMotion(_) => ClipTimedOut()
    | ~EvWheel(_) => ClipTimedOut()
    | ~EvSignalExit() => ClipTimedOut()
    | ~EvRejected(_) => ClipTimedOut()

(* The wait is bounded by the deadline and by a natural step budget (a polled
   wait or one handled event per step); an exhausted budget is a timeout. *)
macdef CLIP_WAIT_STEPS = 1000000

(* plat_wait: events ready (>= 0) or a failed poll (< 0); a failure is logged
   and the step budget bounds the retries. *)
fun clip_wait_logged(p: !Plat, ms: int): void = let
    val ready = plat_wait(p, ms)
in
    if ready < 0 then
        println!("event=plat_wait status=failed result=", ready)
    else
        ()
end

fun clip_wait_steps{k:nat} .<k>. (
    pf: !Ingress | left: int(k),
    p: !Plat,
    data: &Buf >> _,
    matched: &int >> _,
    deadline: lint
): ClipOutcome =
    if left = 0 then
        ClipTimedOut()
    else if ingress_now(pf | ) >= deadline then
        ClipTimedOut()
    else if plat_pending(p) = 0 then let
        val () = clip_wait_logged(p, CLIP_WAIT_MS)
    in
        clip_wait_steps(pf | left - 1, p, data, matched, deadline)
    end else let
        val outcome = take_sel(pf | p, ingress_next_event(pf | p), data, matched)
    in
        case+ outcome of
        | ClipTimedOut() => clip_wait_steps(pf | left - 1, p, data, matched, deadline)
        | ClipReceived() => outcome
        | ClipRefused() => outcome
        | ClipLost() => outcome
    end

fun clip_attempt(pf: !Ingress | p: !Plat, data: &Buf >> _, matched: &int >> _): ClipOutcome = let
    val () = plat_own(p, false)
in
    if not(plat_owns(p, false)) then
        ClipLost()
    else let
        val () = plat_paste(p, false)
    in
        clip_wait_steps(
            pf | CLIP_WAIT_STEPS,
            p,
            data,
            matched,
            ingress_now(pf | ) + CLIP_ATTEMPT_NS
        )
    end
end

fun clip_attempts{k:nat} .<k>. (
    pf: !Ingress | left: int(k),
    p: !Plat,
    data: &Buf >> _,
    matched: &int >> _
): ClipOutcome = let
    val outcome = clip_attempt(pf | p, data, matched)
    val () = println!(
        "event=clipboard_selftest attempt=",
        CLIP_ATTEMPTS - left + 1,
        " outcome=",
        outcome_name(outcome)
    )
in
    if left <= 1 then
        outcome
    else if outcome_retry(outcome) then
        clip_attempts(pf | left - 1, p, data, matched)
    else
        outcome
end

(* One pending event per step; the step budget is the same as the wait's. *)
fun drain_pending_steps{k:nat} .<k>. (pf: !Ingress | left: int(k), p: !Plat): void =
    if left = 0 then
        ()
    else if plat_pending(p) = 0 then
        ()
    else let
        val () = ingress_event_free(ingress_next_event(pf | p))
    in
        drain_pending_steps(pf | left - 1, p)
    end

fun drain_pending(pf: !Ingress | p: !Plat): void = drain_pending_steps(pf | CLIP_WAIT_STEPS, p)

implement clipboard_selftest(pf | p) = let
    var text = buf_make(16)
    val () = buf_push_cstr_range(text, "anthracite", 0, c_strlen("anthracite"))
    var matched: int = 0
    val outcome = clip_attempts(pf | CLIP_ATTEMPTS, p, text, matched)
    val clip_ok: [r:nat | r <= 1] int(r) = (
        case+ outcome of
        | ClipReceived() => if ieq(matched, 1) then 1 else 0
        | ClipRefused() => 0
        | ClipLost() => 0
        | ClipTimedOut() => 0
    )
    val () = buf_free(text)
    val () = drain_pending(pf | p)
in
    clip_ok
end
