staload "core_platform/input.sats"

macdef EVENT_DRAIN_BATCH_LIMIT = 64

datatype Repaint =
      RepaintNeeded
    | RepaintClean

fun event_repaint(k: EvKind):<> Repaint
fun repaint_merge(a: Repaint, b: Repaint):<> Repaint
fun event_batch_has_budget{b,p:nat}(batch_left: int(b), pending: int(p)):<1> bool(b > 0 && p > 0)
