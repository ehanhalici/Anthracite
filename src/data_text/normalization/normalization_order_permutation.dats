#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_order.sats"

fn slot_at{l:addr}{n,i:nat | i < n}(a: !NormSlots(l, n), i: int(i)):<> NormSlot =
    arrayptr_get_at<NormSlot>(a, g1int2uint_int_size(i))

fn slot_set{l:addr}{n,i:nat | i < n}(a: !NormSlots(l, n), i: int(i), v: NormSlot):<!wrt> void =
    arrayptr_set_at<NormSlot>(a, g1int2uint_int_size(i), v)

fn read_scalar{n,c,k:nat | n <= c; k < n}(
    text: !ScalarTextOf(n),
    classes: !BufN(c),
    k: int(k)
):<> NormalizationOrderScalar =
    @{
        cp = scalar_value_at(text, k),
        start = scalar_start_at(text, k),
        finish = scalar_end_at(text, k),
        ccc = bufn_get(classes, k)
    }

fn write_scalar{n,c,k:nat | n <= c; k < n}(
    text: !ScalarTextOf(n),
    classes: !BufN(c),
    k: int(k),
    scalar: NormalizationOrderScalar
):<!wrt> void = let
    val () = scalar_put_at(text, k, scalar.cp, scalar.start, scalar.finish)
in
    bufn_set(classes, k, scalar.ccc)
end

(* The permutation slot of a position is stored data: it must name a position of [0, z), and the
   cycle must close within its work budget of z + 1 steps (a permutation's cycle has at most z
   positions); otherwise the segment is rejected (false). *)
fun rotate
    {b:nat}
    {n,c,s,z,cur,pn:nat | n <= c; n <= SCALAR_TEXT_LIMIT; s + z <= n; z <= pn; cur < z}
    {lp:addr}
    .<b>.
(
    budget: Budget(b),
    text: !ScalarTextOf(n),
    classes: !BufN(c),
    permutation: !NormSlots(lp, pn),
    s: int(s),
    z: int(z),
    first: NormSlot,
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
            val () = write_scalar(text, classes, s + cur, carried)
        in
            true
        end else if source < z then let
            val next = read_scalar(text, classes, s + source)
            val () = write_scalar(text, classes, s + cur, next)
        in
            rotate(budget_spend(budget), text, classes, permutation, s, z, first, source, carried)
        end else
            false
    end

fn permutation_step
    {n,c,s,z,i,pn:nat | n <= c; n <= SCALAR_TEXT_LIMIT; s + z <= n; z <= pn; i < z}
    {lp:addr}
(
    text: !ScalarTextOf(n),
    classes: !BufN(c),
    permutation: !NormSlots(lp, pn),
    s: int(s),
    z: int(z),
    i: int(i)
):<!wrt> bool =
    if slot_at(permutation, i) = i then
        true
    else let
        val carried = read_scalar(text, classes, s + i)
    in
        rotate(budget_make(z + 1), text, classes, permutation, s, z, i, i, carried)
    end

fun apply
    {n,c,s,z,i,pn:nat | n <= c; n <= SCALAR_TEXT_LIMIT; s + z <= n; z <= pn; i <= z}
    {lp:addr}
    .<z-i>.
(
    text: !ScalarTextOf(n),
    classes: !BufN(c),
    permutation: !NormSlots(lp, pn),
    s: int(s),
    z: int(z),
    i: int(i)
):<!wrt> bool =
    if i >= z then
        true
    else if permutation_step(text, classes, permutation, s, z, i) then
        apply(text, classes, permutation, s, z, i + 1)
    else
        false

implement normalization_order_permute(text, classes, permutation, s, z) =
    apply(text, classes, permutation, s, z, 0)
