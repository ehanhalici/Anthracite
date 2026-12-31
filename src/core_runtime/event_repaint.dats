#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "win/input.sats"
staload "core_runtime/event_repaint.sats"

implement event_repaint(k) =
    case+ k of
    | KindNone() => RepaintClean()
    | KindClose() => RepaintClean()
    | KindSelReq() => RepaintClean()
    | KindSelClear() => RepaintClean()
    | KindExpose() => RepaintNeeded()
    | KindResize() => RepaintNeeded()
    | KindKey() => RepaintNeeded()
    | KindDown() => RepaintNeeded()
    | KindUp() => RepaintNeeded()
    | KindMotion() => RepaintNeeded()
    | KindWheel() => RepaintNeeded()
    | KindSelNotify() => RepaintNeeded()
    | KindSystem() => RepaintNeeded()

implement repaint_merge(a, b) =
    case+ a of
    | RepaintNeeded() => RepaintNeeded()
    | RepaintClean() => b

implement event_batch_has_budget(batch_left, pending) =
    if batch_left > 0 then pending > 0 else false
