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
#include "foundation/arith_strict.hats"

fn actions{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    mode: OtContextMode
):<1> OtContextPatternRead(n) = let
    val rule = ot_context_rule_info(b, s, mode)
    val p = rule.pattern
in
    if not(rule.held) then
        PatternRejected(ot_error(OtBounds(), s))
    else if p.actionsAt + 4 * p.actionCount > s.length then
        PatternRejected(ot_error(OtBounds(), s))
    else
        PatternAccepted(p)
end

fn plain{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtContextPatternRead(n) =
    if s.length < 4 then
        PatternRejected(ot_error(OtBounds(), s))
    else let
        val count = ot_u16_at(b, s, 0)
    in
        if count = 0 then
            PatternRejected(ot_error(OtFormat(), s))
        else if 2 + 2 * count > s.length then
            PatternRejected(ot_error(OtBounds(), s))
        else
            actions(b, s, ContextPlain())
    end

(* The look count word is at lookAt - 2 and its run starts two bytes further than the walk reads it
   (the validation stays as strict as the format 2 header it replaced). *)
fn lookahead{n,o,l,la:nat | o + l <= n; o + l <= SZ_MAX; 2 <= la; la <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    at: int(la)
):<1> OtContextPatternRead(n) = let
    val count = ot_u16_at(b, s, at - 2)
in
    if at + 2 + 2 * count > s.length then
        PatternRejected(ot_error(OtBounds(), s))
    else
        actions(b, s, ContextChained())
end

fn input{n,o,l,at:nat | o + l <= n; o + l <= SZ_MAX; 2 <= at; at <= l; at <= 140000}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    at: int(at)
):<1> OtContextPatternRead(n) = let
    val count = ot_u16_at(b, s, at - 2)
in
    if count = 0 then
        PatternRejected(ot_error(OtFormat(), s))
    else if at + 2 * count > s.length then
        PatternRejected(ot_error(OtBounds(), s))
    else
        lookahead(b, s, at + 2 * count)
end

fn chained{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtContextPatternRead(n) =
    if s.length < 2 then
        PatternRejected(ot_error(OtBounds(), s))
    else let
        val count = ot_u16_at(b, s, 0)
    in
        if 4 + 2 * count > s.length then
            PatternRejected(ot_error(OtBounds(), s))
        else
            input(b, s, 4 + 2 * count)
    end

implement ot_context_rule_parse{n,o,l}(b, s, mode) =
    case+ mode of
    | ContextPlain() => plain(b, s)
    | ContextChained() => chained(b, s)
