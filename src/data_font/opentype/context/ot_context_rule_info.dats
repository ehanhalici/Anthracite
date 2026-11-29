#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context_pattern.sats"

(* A pattern whose counts lie outside its span (never a validated one) is logged and read as
   having no input, which no match can satisfy. *)
fun unreadable(s: OtSpan): OtContextPattern = let
    val () = println!("event=context_rule status=rejected reason=pattern_outside_span")
in
    @{
        span = s,
        backAt = 0,
        backCount = 0,
        inputAt = 0,
        inputCount = 0,
        lookAt = 0,
        lookCount = 0,
        actionsAt = 0,
        actionCount = 0
    }
end

fun plain{n,o,l:nat | o + l <= n}(b: !BufN(n), s: OtSpanAt(o, l)): OtContextPattern = let
    val cw = ot_u16_row(b, s, 0)
    and aw = ot_u16_row(b, s, 2)
    val count = cw.value
    val actions = iadd(4, imul(isub(count, 1), 2))
in
    if not(cw.ok) then
        unreadable(s)
    else if not(aw.ok) then
        unreadable(s)
    else
        @{
            span = s,
            backAt = 0,
            backCount = 0,
            inputAt = 4,
            inputCount = count,
            lookAt = 0,
            lookCount = 0,
            actionsAt = actions,
            actionCount = aw.value
        }
end

fun chained{n,o,l:nat | o + l <= n}(b: !BufN(n), s: OtSpanAt(o, l)): OtContextPattern = let
    val bw = ot_u16_row(b, s, 0)
    val back = bw.value
    val inputAt = iadd(4, imul(back, 2))
    val iw = ot_u16_row(b, s, isub(inputAt, 2))
    val inputCount = iw.value
    val lookAt = iadd(iadd(inputAt, imul(isub(inputCount, 1), 2)), 2)
    val lw = ot_u16_row(b, s, isub(lookAt, 2))
    val lookCount = lw.value
    val actionsAt = iadd(iadd(lookAt, imul(lookCount, 2)), 2)
    val aw = ot_u16_row(b, s, isub(actionsAt, 2))
in
    if not(bw.ok) then
        unreadable(s)
    else if not(iw.ok) then
        unreadable(s)
    else if not(lw.ok) then
        unreadable(s)
    else if not(aw.ok) then
        unreadable(s)
    else
        @{
            span = s,
            backAt = 2,
            backCount = back,
            inputAt = inputAt,
            inputCount = inputCount,
            lookAt = lookAt,
            lookCount = lookCount,
            actionsAt = actionsAt,
            actionCount = aw.value
        }
end

implement ot_context_rule_info{n,o,l}(b, s, mode) =
    case+ mode of
    | ContextPlain() => plain(b, s)
    | ContextChained() => chained(b, s)
