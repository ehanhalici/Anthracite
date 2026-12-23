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
staload "data_font/opentype/context/ot_context_header.sats"
#include "foundation/arith_strict.hats"

(* A rule whose words lie outside its span (never a validated one). *)
fn unreadable{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(s: OtSpanAt(o, l)):<> OtContextRuleOf(n) =
    @{held = false, pattern = ot_context_empty_pattern{n,o,l}(s)}

fn plain{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtContextRuleOf(n) =
    if s.length < 4 then
        unreadable{n,o,l}(s)
    else let
        val count = ot_u16_at(b, s, 0)
        and actions = ot_u16_at(b, s, 2)
    in
        if count = 0 then
            @{held = true, pattern = ot_context_empty_pattern{n,o,l}(s)}
        else if 2 + 2 * count > s.length then
            unreadable{n,o,l}(s)
        else
            @{
                held = true,
                pattern = @{
                    span = s,
                    backAt = 0,
                    backCount = 0,
                    inputAt = 4,
                    inputCount = count,
                    lookAt = 0,
                    lookCount = 0,
                    actionsAt = 2 + 2 * count,
                    actionCount = actions
                }
            }
    end

(* The count words of the three runs and of the actions are read in order; each is compared with the
   span once, and the pattern's facts are those comparisons. *)
fun look
    {n,o,l,bc,ic:nat |
        o + l <= n;
        o + l <= SZ_MAX;
        bc <= 65535;
        ic <= 65535;
        4 + 2 * bc + 2 * ic <= l
    }
(b: !BufN(n), s: OtSpanAt(o, l), back: int(bc), inputCount: int(ic)):<1> OtContextRuleOf(n) = let
    val inputAt = 4 + 2 * back
    val lookAt = inputAt + 2 * inputCount
    val lookCount = ot_u16_at(b, s, lookAt - 2)
    val actionsAt = lookAt + 2 * lookCount + 2
in
    if actionsAt > s.length then
        unreadable{n,o,l}(s)
    else let
        val actionCount = ot_u16_at(b, s, actionsAt - 2)
    in
        @{
            held = true,
            pattern = @{
                span = s,
                backAt = 2,
                backCount = back,
                inputAt = inputAt,
                inputCount = inputCount,
                lookAt = lookAt,
                lookCount = lookCount,
                actionsAt = actionsAt,
                actionCount = actionCount
            }
        }
    end
end

fn input{n,o,l,bc:nat | o + l <= n; o + l <= SZ_MAX; bc <= 65535; 4 + 2 * bc <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    back: int(bc)
):<1> OtContextRuleOf(n) = let
    val inputCount = ot_u16_at(b, s, 2 + 2 * back)
in
    if inputCount = 0 then
        @{held = true, pattern = ot_context_empty_pattern{n,o,l}(s)}
    else if 4 + 2 * back + 2 * inputCount > s.length then
        unreadable{n,o,l}(s)
    else
        look(b, s, back, inputCount)
end

fn chained{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtContextRuleOf(n) =
    if s.length < 2 then
        unreadable{n,o,l}(s)
    else let
        val back = ot_u16_at(b, s, 0)
    in
        if 4 + 2 * back > s.length then
            unreadable{n,o,l}(s)
        else
            input(b, s, back)
    end

implement ot_context_rule_info{n,o,l}(b, s, mode) =
    case+ mode of
    | ContextPlain() => plain(b, s)
    | ContextChained() => chained(b, s)
