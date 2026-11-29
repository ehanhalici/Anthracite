#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_order.sats"

fun counters_clear{i:nat | i <= 256} .<256-i>. (counters: !BufN(1024), i: int(i)): void =
    if i >= 256 then
        ()
    else let
        val () = bufn_set32(counters, i, 0)
    in
        counters_clear(counters, i + 1)
    end

(* A class byte is a proven value below 256: it selects its counter word. *)
fun frequencies{c,s,z,i:nat | s + z <= c; i <= z} .<z-i>. (
    classes: !BufN(c),
    counters: !BufN(1024),
    s: int(s),
    z: int(z),
    i: int(i)
): void =
    if i >= z then
        ()
    else let
        val ccc = bufn_get(classes, s + i)
        val () = bufn_set32(counters, ccc, iadd(bufn_get32(counters, ccc), 1))
    in
        frequencies(classes, counters, s, z, i + 1)
    end

fun prefixes{i:nat | i <= 256} .<256-i>. (counters: !BufN(1024), i: int(i), total: int): void =
    if i >= 256 then
        ()
    else let
        val count = bufn_get32(counters, i)
        val () = bufn_set32(counters, i, total)
    in
        prefixes(counters, i + 1, iadd(total, count))
    end

(* The counting-sort target is a stored prefix sum, so data: it must lie in [0, z)
   to select a permutation word; otherwise the segment is rejected (false). *)
fun scatter{c,p,s,z,i:nat | s + z <= c; 4 * z <= p; i <= z} .<z-i>. (
    classes: !BufN(c),
    permutation: !BufN(p),
    counters: !BufN(1024),
    s: int(s),
    z: int(z),
    i: int(i)
): bool =
    if i >= z then
        true
    else let
        val ccc = bufn_get(classes, s + i)
        val target = airlock_int(bufn_get32(counters, ccc))
    in
        if target < 0 then
            false
        else if target >= z then
            false
        else let
            val () = bufn_set32(permutation, target, i)
            val () = bufn_set32(counters, ccc, target + 1)
        in
            scatter(classes, permutation, counters, s, z, i + 1)
        end
    end

implement normalization_order_segment(cols, classes, permutation, counters, s, z) = let
    val () = counters_clear(counters, 0)
    val () = frequencies(classes, counters, s, z, 0)
    val () = prefixes(counters, 0, 0)
    val placed = scatter(classes, permutation, counters, s, z, 0)
in
    if placed then
        normalization_order_permute(cols, classes, permutation, s, z)
    else
        false
end
