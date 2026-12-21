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

fn slot_at{l:addr}{n,i:nat | i < n}(a: !NormSlots(l, n), i: int(i)):<> NormSlot =
    arrayptr_get_at<NormSlot>(a, g1int2uint_int_size(i))

fn slot_set{l:addr}{n,i:nat | i < n}(a: !NormSlots(l, n), i: int(i), v: NormSlot):<!wrt> void =
    arrayptr_set_at<NormSlot>(a, g1int2uint_int_size(i), v)

fun counters_clear{l:addr}{i:nat | i <= 256} .<256-i>. (
    counters: !NormSlots(l, 256),
    i: int(i)
):<!wrt> void =
    if i >= 256 then
        ()
    else let
        val () = slot_set(counters, i, 0)
    in
        counters_clear(counters, i + 1)
    end

(* A class byte is a proven value below 256: it selects its counter. A counter counts the
   segment's scalars of its class, so it stays below z; the type does not hold that sum, so a
   counter at z rejects the segment (false) instead of growing past it. *)
fun frequencies{c,s,z,i:nat | s + z <= c; i <= z; s + z <= SCALAR_TEXT_LIMIT}{l:addr} .<z-i>. (
    classes: !BufN(c),
    counters: !NormSlots(l, 256),
    s: int(s),
    z: int(z),
    i: int(i)
):<!wrt> bool =
    if i >= z then
        true
    else let
        val ccc = bufn_get(classes, s + i)
        val count = slot_at(counters, ccc)
    in
        if count < z then let
            val () = slot_set(counters, ccc, count + 1)
        in
            frequencies(classes, counters, s, z, i + 1)
        end else
            false
    end

(* The counters become their classes' first positions: running sums of counts, each at most z;
   a sum past z rejects the segment (false). *)
fun prefixes{z,t:nat | t <= z; z <= SCALAR_TEXT_LIMIT}{l:addr}{i:nat | i <= 256} .<256-i>. (
    counters: !NormSlots(l, 256),
    z: int(z),
    i: int(i),
    total: int(t)
):<!wrt> bool =
    if i >= 256 then
        true
    else let
        val count = slot_at(counters, i)
        val () = slot_set(counters, i, total)
    in
        if count > z - total then
            false
        else
            prefixes(counters, z, i + 1, total + count)
    end

(* The counting-sort target is a stored running sum: it must lie in [0, z) to select a
   permutation slot; otherwise the segment is rejected (false). *)
fun scatter
    {c,s,z,i,pn:nat | s + z <= c; z <= pn; i <= z; s + z <= SCALAR_TEXT_LIMIT}
    {lp,lc:addr}
    .<z-i>.
(
    classes: !BufN(c),
    permutation: !NormSlots(lp, pn),
    counters: !NormSlots(lc, 256),
    s: int(s),
    z: int(z),
    i: int(i)
):<!wrt> bool =
    if i >= z then
        true
    else let
        val ccc = bufn_get(classes, s + i)
        val target = slot_at(counters, ccc)
    in
        if target >= z then
            false
        else let
            val () = slot_set(permutation, target, i)
            val () = slot_set(counters, ccc, target + 1)
        in
            scatter(classes, permutation, counters, s, z, i + 1)
        end
    end

implement normalization_order_segment(text, classes, permutation, counters, s, z) = let
    val () = counters_clear(counters, 0)
in
    if not(frequencies(classes, counters, s, z, 0)) then
        false
    else if not(prefixes(counters, z, 0, 0)) then
        false
    else if scatter(classes, permutation, counters, s, z, 0) then
        normalization_order_permute(text, classes, permutation, s, z)
    else
        false
end
