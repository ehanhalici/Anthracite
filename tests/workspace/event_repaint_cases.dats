#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "core_platform/input.sats"
staload "core_runtime/event_repaint.sats"

extern fun native_event_repaint_cases(): Nat = "ext#native_event_repaint_cases"

fun clean(r: Repaint): bool =
    case+ r of
    | RepaintClean() => true
    | RepaintNeeded() => false

fun expected(k: EvKind): int = if clean(event_repaint(k)) then 0 else 1

implement native_event_repaint_cases() = let
    val ignored = expected(KindNone()) + expected(KindClose()) + expected(KindSelReq())
    val repaint =
        expected(KindExpose())
            + expected(KindResize())
            + expected(KindKey())
            + expected(KindDown())
            + expected(KindUp())
            + expected(KindMotion())
            + expected(KindWheel())
            + expected(KindSelNotify())
    val merged =
        not(clean(repaint_merge(RepaintNeeded(), RepaintClean())))
            andalso not(clean(repaint_merge(RepaintClean(), RepaintNeeded())))
    val errors = test_miss(ignored = 0 andalso repaint = 8 andalso merged)
    val () = println!("event=event_repaint errors=", errors)
in
    errors
end
