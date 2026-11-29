#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"
staload "data_text/normalization/normalization_order.sats"
staload "data_text/normalization/normalization_data.sats"
staload "data_text/normalization/normalization_errors.sats"

fun classes_fill{n,c,i:nat | n <= c; i <= n} .<n-i>. (
    n: int(n),
    data: !NormalizationData,
    cols: !ScalarCols(n),
    classes: !BufN(c),
    i: int(i)
): void =
    if i >= n then
        ()
    else let
        val+ ScalarCols(values, starts, ends) = cols
        val row = normalization_info(data, bufn_get32(values, i))
        val () = bufn_set(classes, i, row.ccc)
    in
        classes_fill(n, data, cols, classes, i + 1)
    end

(* One check per out-of-order segment: its size must fit the permutation; any
   inconsistent segment rejects the whole text (false). *)
fun order_all{n,c,p,s:nat | n <= c; s <= n} .<n-s>. (
    n: int(n),
    cols: !ScalarCols(n),
    classes: !BufN(c),
    permutation: !BufN(p),
    counters: !BufN(1024),
    s: int(s)
): bool =
    if s >= n then
        true
    else let
        val @(f, ordered) = normalization_order_span(classes, n, s)
        val sorted =
            if ordered then
                true
            else (
                if bufn_capacity(permutation) >= 4 * (f - s) then
                    normalization_order_segment(cols, classes, permutation, counters, s, f - s)
                else
                    false
            )
    in
        if sorted then
            order_all(n, cols, classes, permutation, counters, f)
        else
            false
    end

fun sort_needed{n,c,mx:nat | n <= c}(
    n: int(n),
    cols: !ScalarCols(n),
    classes: !BufN(c),
    mx: int(mx)
): bool =
    if mx = 0 then
        true
    else let
        val permutation = bufn_make(4 * mx + 4)
        val counters = bufn_make(1024)
        val sorted = order_all(n, cols, classes, permutation, counters, 0)
        val () = bufn_free(permutation)
    in
        let
            val () = bufn_free(counters)
        in
            sorted
        end
    end

fun released{n:nat}(cols: ScalarCols(n)): void = let
    val+ ~ScalarCols(values, starts, ends) = cols
    val () = bufn_free(values)
    and () = bufn_free(starts)
in
    bufn_free(ends)
end

implement normalization_order(data, text) = let
    val+ ~NormalText(cols, n, errors) = text
    val classes = bufn_make(n + 1)
    val () = classes_fill(n, data, cols, classes, 0)
    val maximum = normalization_order_maximum(classes, n)
    val sorted = sort_needed(n, cols, classes, maximum)
    val () = bufn_free(classes)
in
    if sorted then
        OrderedText(NormalText(cols, n, errors))
    else let
        val () = released(cols)
    in
        OrderRejected(NormInternal(n))
    end
end
