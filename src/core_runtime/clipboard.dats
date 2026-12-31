#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "foundation/instant.sats"
#include "foundation/doc_pixel_ops.hats"
staload "win/win.sats"
staload "win/input.sats"
staload "win/system_news.sats"
staload "core_runtime/platform_wait.sats"
staload "core_runtime/clipboard.sats"

(* One round trip through our own CLIPBOARD selection. Every way it can end is
   a value, so a failure says why (BUG-043: it used to be one opaque clip=0). *)
datatype ClipOutcome =
    | ClipReceived (* SelectionNotify with data: our text *)
    | ClipReceivedOther (* SelectionNotify with data that is not our text *)
    | ClipRefused (* SelectionNotify without a property: conversion refused *)
    | ClipLost (* another client took the selection (SelectionClear / not owner) *)
    | ClipTimedOut (* no answer before the deadline *)

fn outcome_name(o: ClipOutcome):<> string =
    case+ o of
    | ClipReceived() => "received"
    | ClipReceivedOther() => "received"
    | ClipRefused() => "refused"
    | ClipLost() => "lost"
    | ClipTimedOut() => "timed_out"

fn outcome_retry(o: ClipOutcome):<> bool =
    case+ o of
    | ClipReceived() => false
    | ClipReceivedOther() => false
    | ClipTimedOut() => false
    | ClipRefused() => true
    | ClipLost() => true

(* Time budget per attempt and attempts: unrelated events (motion, expose,
   focus) no longer use up the budget. *)
#define CLIP_ATTEMPT_NS 2000000000LL
#define CLIP_WAIT_MS 20
#define CLIP_ATTEMPTS 3

(* The received bytes equal the text: n is at most both lengths, so both reads are proven. *)
fun same_text_from{c,d,n,i:nat | n <= c; n <= d; i <= n; n <= SZ_MAX} .<n-i>. (
    b: !BufN(c),
    s: !BufN(d),
    n: int(n),
    i: int(i)
):<> bool =
    if i >= n then
        true
    else if bufn_get(b, i) <> bufn_get(s, i) then
        false
    else
        same_text_from(b, s, n, i + 1)

fn clip_match_in{c,d:nat}(b: !BufN(c), s: !BufN(d)):<> bool = let
    val n = bufn_len(b)
    val m = bufn_len(s)
in
    if n = m then
        same_text_from(b, s, n, 0)
    else
        false
end

fn clip_match{c:nat}(b: !BufN(c), s: &Buf >> _):<> bool = let
    val () = buf_index_var(s)
    val r = clip_match_in(b, s)
    val () = buf_unindex_var(s)
in
    r
end

(* Handles one event: answers requests, reads the pasted bytes; ClipTimedOut = keep waiting. *)
fn take_sel(pf: !Ingress | p: !Plat, ev: Event, data: &Buf >> _):<1> ClipOutcome =
    case+ ev of
    | ~EvSelRequest(req) => let
            val () = ingress_answer_request(pf | p, req, data)
        in
            ClipTimedOut()
        end
    | ~EvSelLost() => ClipLost()
    | ~EvPaste(b) => let
            val outcome = (
                if bufn_len(b) = 0 then
                    ClipRefused()
                else if clip_match(b, data) then
                    ClipReceived()
                else
                    ClipReceivedOther()
            ): ClipOutcome
            val () = bufn_free(b)
        in
            outcome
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
    | ~EvSystem(news) => let
            val () = system_news_free(news)
        in
            ClipTimedOut()
        end
    | ~EvSignalExit() => ClipTimedOut()
    | ~EvRejected(_) => ClipTimedOut()

(* The wait is bounded by the deadline and by a natural step budget (a polled
   wait or one handled event per step); an exhausted budget is a timeout. *)
macdef CLIP_WAIT_STEPS = 1000000

fun clip_wait_steps{k:nat} .<k>. (
    pf: !Ingress | left: int(k),
    p: !Plat,
    data: &Buf >> _,
    deadline: Deadline
):<1> ClipOutcome =
    if left = 0 then
        ClipTimedOut()
    else if ingress_now(pf | ) >= deadline then
        ClipTimedOut()
    else if ingress_pending(pf | p) = 0 then let
        val () = platform_wait_logged(pf | p, CLIP_WAIT_MS)
    in
        clip_wait_steps(pf | left - 1, p, data, deadline)
    end else let
        val outcome = take_sel(pf | p, ingress_next_event(pf | p), data)
    in
        case+ outcome of
        | ClipTimedOut() => clip_wait_steps(pf | left - 1, p, data, deadline)
        | ClipReceived() => outcome
        | ClipReceivedOther() => outcome
        | ClipRefused() => outcome
        | ClipLost() => outcome
    end

fn clip_attempt(pf: !Ingress | p: !Plat, data: &Buf >> _):<1> ClipOutcome = let
    val () = plat_own(p, SelClipboard())
in
    if not(plat_owns(p, SelClipboard())) then
        ClipLost()
    else let
        val () = plat_paste(p, SelClipboard())
    in
        clip_wait_steps(pf | CLIP_WAIT_STEPS, p, data, ingress_now(pf | ) + CLIP_ATTEMPT_NS)
    end
end

fun clip_attempts{k:nat} .<k>. (
    pf: !Ingress | left: int(k),
    p: !Plat,
    data: &Buf >> _
):<1> ClipOutcome = let
    val outcome = clip_attempt(pf | p, data)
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
        clip_attempts(pf | left - 1, p, data)
    else
        outcome
end

implement clipboard_selftest(pf | p) = let
    var text = buf_make(16)
    val () = buf_push_cstr(text, "anthracite")
    val outcome = clip_attempts(pf | CLIP_ATTEMPTS, p, text)
    val clip_ok: [r:nat | r <= 1] int(r) = (
        case+ outcome of
        | ClipReceived() => 1
        | ClipReceivedOther() => 0
        | ClipRefused() => 0
        | ClipLost() => 0
        | ClipTimedOut() => 0
    )
    val () = buf_free(text)
    val () = platform_drain(pf | CLIP_WAIT_STEPS, p)
in
    clip_ok
end
