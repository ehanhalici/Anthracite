#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_order.sats"

fn slot_at{l:addr}{n,i:nat | i < n}(a: !NormSlots(l, n), i: int(i)):<> NormSlot =
    arrayptr_get_at<NormSlot>(a, g1int2uint_int_size(i))

fn slot_set{l:addr}{n,i:nat | i < n}(a: !NormSlots(l, n), i: int(i), v: NormSlot):<!wrt> void =
    arrayptr_set_at<NormSlot>(a, g1int2uint_int_size(i), v)

fn read_scalar{n,c,k:nat | n <= c; k < n}(
    cols: !ScalarCols(n),
    classes: !BufN(c),
    k: int(k)
):<> NormalizationOrderScalar = let
    val+ ScalarCols(values, starts, ends) = cols
in
    @{
        cp = bufn_get32(values, k),
        start = bufn_get32(starts, k),
        finish = bufn_get32(ends, k),
        ccc = bufn_get(classes, k)
    }
end

fn write_scalar{n,c,k:nat | n <= c; k < n}(
    cols: !ScalarCols(n),
    classes: !BufN(c),
    k: int(k),
    scalar: NormalizationOrderScalar
):<!wrt> void = let
    val+ ScalarCols(values, starts, ends) = cols
    val () = bufn_set32(values, k, scalar.cp)
    val () = bufn_set32(starts, k, scalar.start)
    val () = bufn_set32(ends, k, scalar.finish)
in
    bufn_set(classes, k, scalar.ccc)
end

(* The permutation slot of a position is stored data: it must name a position of [0, z), and the
   cycle must close within its work budget of z + 1 steps (a permutation's cycle has at most z
   positions); otherwise the segment is rejected (false). *)
fun rotate
    {b:nat}
    {n,c,s,z,cur,pn:nat | n <= c; s + z <= n; z <= pn; cur < z; n <= NORMALIZATION_TEXT_BOUND}
    {lp:addr}
    .<b>.
(
    budget: Budget(b),
    cols: !ScalarCols(n),
    classes: !BufN(c),
    permutation: !NormSlots(lp, pn),
    s: int(s),
    z: int(z),
    first: int,
    cur: int(cur),
    carried: NormalizationOrderScalar
):<!wrt> bool =
    if budget_left(budget) = 0 then
        false
    else let
        val source = slot_at(permutation, cur)
        val () = slot_set(permutation, cur, cur)
    in
        if source = first then let
            val () = write_scalar(cols, classes, s + cur, carried)
        in
            true
        end else if source < z then let
            val next = read_scalar(cols, classes, s + source)
            val () = write_scalar(cols, classes, s + cur, next)
        in
            rotate(budget_spend(budget), cols, classes, permutation, s, z, first, source, carried)
        end else
            false
    end

fn permutation_step
    {n,c,s,z,i,pn:nat | n <= c; s + z <= n; z <= pn; i < z; n <= NORMALIZATION_TEXT_BOUND}
    {lp:addr}
(
    cols: !ScalarCols(n),
    classes: !BufN(c),
    permutation: !NormSlots(lp, pn),
    s: int(s),
    z: int(z),
    i: int(i)
):<!wrt> bool =
    if slot_at(permutation, i) = i then
        true
    else let
        val carried = read_scalar(cols, classes, s + i)
    in
        rotate(budget_make(z + 1), cols, classes, permutation, s, z, i, i, carried)
    end

fun apply
    {n,c,s,z,i,pn:nat | n <= c; s + z <= n; z <= pn; i <= z; n <= NORMALIZATION_TEXT_BOUND}
    {lp:addr}
    .<z-i>.
(
    cols: !ScalarCols(n),
    classes: !BufN(c),
    permutation: !NormSlots(lp, pn),
    s: int(s),
    z: int(z),
    i: int(i)
):<!wrt> bool =
    if i >= z then
        true
    else if permutation_step(cols, classes, permutation, s, z, i) then
        apply(cols, classes, permutation, s, z, i + 1)
    else
        false

implement normalization_order_permute(cols, classes, permutation, s, z) =
    apply(cols, classes, permutation, s, z, 0)
