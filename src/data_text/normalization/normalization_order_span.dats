#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_order.sats"

fun span_end{c,t,s,i:nat | t <= c; s < i; i <= t} .<t-i>. (
    classes: !BufN(c),
    t: int(t),
    s: int(s),
    i: int(i),
    previous: int,
    ordered: bool
): [f:nat | s < f; f <= t] @(int(f), bool) =
    if i >= t then
        @(i, ordered)
    else let
        val current = bufn_get(classes, i)
    in
        if ieq(current, 0) then
            @(i, ordered)
        else
            span_end(classes, t, s, i + 1, current, ordered andalso ile(previous, current))
    end

implement normalization_order_span(classes, t, s) =
    span_end(classes, t, s, s + 1, bufn_get(classes, s), true)

fun maximum{c,t,s,z:nat | t <= c; s <= t; z <= t} .<t-s>. (
    classes: !BufN(c),
    t: int(t),
    s: int(s),
    size: int(z)
): [m:nat | m <= t] int(m) =
    if s >= t then
        size
    else let
        val @(f, ordered) = normalization_order_span(classes, t, s)
    in
        if ordered then
            maximum(classes, t, f, size)
        else if f - s > size then
            maximum(classes, t, f, f - s)
        else
            maximum(classes, t, f, size)
    end

implement normalization_order_maximum(classes, t) = maximum(classes, t, 0, 0)
