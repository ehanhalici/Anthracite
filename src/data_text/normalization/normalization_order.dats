#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"
staload "data_text/normalization/normalization_order.sats"
staload "data_text/normalization/normalization_data.sats"
staload "data_text/normalization/normalization_errors.sats"

fun classes_fill{n,c,i:nat | n <= c; i <= n; n <= NORMALIZATION_TEXT_BOUND} .<n-i>. (
    n: int(n),
    data: !NormalizationData,
    cols: !ScalarCols(n),
    classes: !BufN(c),
    i: int(i)
):<1> void =
    if i >= n then
        ()
    else let
        val+ ScalarCols(values, starts, ends) = cols
        val entry = normalization_entry_of(data, bufn_get32(values, i))
        val () = bufn_set(classes, i, entry.ccc)
    in
        classes_fill(n, data, cols, classes, i + 1)
    end

(* Every out-of-order span [s, f) is sorted; the permutation covers all n scalars, so any span
   fits it. Any inconsistent segment rejects the whole text (false). *)
fun order_all{n,c,s:nat | n <= c; s <= n; n <= NORMALIZATION_TEXT_BOUND}{lp,lc:addr} .<n-s>. (
    n: int(n),
    cols: !ScalarCols(n),
    classes: !BufN(c),
    permutation: !NormSlots(lp, n),
    counters: !NormSlots(lc, 256),
    s: int(s)
):<1> bool =
    if s >= n then
        true
    else let
        val @(f, ordered) = normalization_order_span(classes, n, s)
    in
        if ordered then
            order_all(n, cols, classes, permutation, counters, f)
        else if normalization_order_segment(cols, classes, permutation, counters, s, f - s) then
            order_all(n, cols, classes, permutation, counters, f)
        else
            false
    end

(* The permutation and counters are made only when some span is out of order. *)
fn sort_needed{n,c:nat | n <= c; n <= NORMALIZATION_TEXT_BOUND}(
    n: int(n),
    cols: !ScalarCols(n),
    classes: !BufN(c)
):<1> bool =
    if not(normalization_order_needed(classes, n)) then
        true
    else let
        val size = g1int2uint_int_size(n)
        val permutation = mem_array_make_elt<NormSlot>(size, 0)
        val counters = mem_array_make_elt<NormSlot>(g1int2uint_int_size(256), 0)
        val sorted = order_all(n, cols, classes, permutation, counters, 0)
        val () = mem_array_free<NormSlot>(permutation, size)
        val () = mem_array_free<NormSlot>(counters, g1int2uint_int_size(256))
    in
        sorted
    end

fn released{n:nat}(cols: ScalarCols(n)):<1> void = let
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
    val sorted = sort_needed(n, cols, classes)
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
