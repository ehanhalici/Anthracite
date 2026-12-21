#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_order.sats"

fun span_end{c,t,s,i:nat | t <= c; s < i; i <= t; t <= SCALAR_TEXT_LIMIT} .<t-i>. (
    classes: !BufN(c),
    t: int(t),
    s: int(s),
    i: int(i),
    previous: NormCcc,
    ordered: bool
):<1> [f:nat | s < f; f <= t] @(int(f), bool) =
    if i >= t then
        @(i, ordered)
    else let
        val current = bufn_get(classes, i)
    in
        if current = 0 then
            @(i, ordered)
        else
            span_end(classes, t, s, i + 1, current, ordered andalso ile(previous, current))
    end

implement normalization_order_span(classes, t, s) =
    span_end(classes, t, s, s + 1, bufn_get(classes, s), true)

fun needed{c,t,s:nat | t <= c; s <= t; t <= SCALAR_TEXT_LIMIT} .<t-s>. (
    classes: !BufN(c),
    t: int(t),
    s: int(s)
):<1> bool =
    if s >= t then
        false
    else let
        val @(f, ordered) = normalization_order_span(classes, t, s)
    in
        if ordered then needed(classes, t, f) else true
    end

implement normalization_order_needed(classes, t) = needed(classes, t, 0)
