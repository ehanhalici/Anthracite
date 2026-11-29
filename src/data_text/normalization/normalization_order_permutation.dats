#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_order.sats"

fun read_scalar{n,c,k:nat | n <= c; k < n}(
    cols: !ScalarCols(n),
    classes: !BufN(c),
    k: int(k)
): NormalizationOrderScalar = let
    val+ ScalarCols(values, starts, ends) = cols
in
    @{
        cp = bufn_get32(values, k),
        start = bufn_get32(starts, k),
        finish = bufn_get32(ends, k),
        ccc = bufn_get(classes, k)
    }
end

fun write_scalar{n,c,k:nat | n <= c; k < n}(
    cols: !ScalarCols(n),
    classes: !BufN(c),
    k: int(k),
    scalar: NormalizationOrderScalar
): void = let
    val+ ScalarCols(values, starts, ends) = cols
    val () = bufn_set32(values, k, scalar.cp)
    val () = bufn_set32(starts, k, scalar.start)
    val () = bufn_set32(ends, k, scalar.finish)
in
    bufn_set(classes, k, scalar.ccc)
end

(* The permutation word of a slot is stored data: it must name a slot of [0, z) and
   the cycle must close within z+1 steps, otherwise the segment is rejected (false). *)
fun rotate{f:nat}{n,c,p,s,z,cur:nat | n <= c; s + z <= n; 4 * z <= p; cur < z} .<f>. (
    fuel: int(f),
    cols: !ScalarCols(n),
    classes: !BufN(c),
    permutation: !BufN(p),
    s: int(s),
    z: int(z),
    first: int,
    cur: int(cur),
    carried: NormalizationOrderScalar
): bool =
    if fuel = 0 then
        false
    else let
        val source = airlock_int(bufn_get32(permutation, cur))
        val () = bufn_set32(permutation, cur, cur)
    in
        if ieq(source, first) then let
            val () = write_scalar(cols, classes, s + cur, carried)
        in
            true
        end else if source >= 0 then (
            if source < z then let
                val next = read_scalar(cols, classes, s + source)
                val () = write_scalar(cols, classes, s + cur, next)
            in
                rotate(fuel - 1, cols, classes, permutation, s, z, first, source, carried)
            end else
                false
        ) else
            false
    end

fun permutation_step{n,c,p,s,z,i:nat | n <= c; s + z <= n; 4 * z <= p; i < z}(
    cols: !ScalarCols(n),
    classes: !BufN(c),
    permutation: !BufN(p),
    s: int(s),
    z: int(z),
    i: int(i)
): bool =
    if ieq(bufn_get32(permutation, i), i) then
        true
    else let
        val carried = read_scalar(cols, classes, s + i)
    in
        rotate(z + 1, cols, classes, permutation, s, z, i, i, carried)
    end

fun apply{n,c,p,s,z,i:nat | n <= c; s + z <= n; 4 * z <= p; i <= z} .<z-i>. (
    cols: !ScalarCols(n),
    classes: !BufN(c),
    permutation: !BufN(p),
    s: int(s),
    z: int(z),
    i: int(i)
): bool =
    if i >= z then
        true
    else let
        val closed = permutation_step(cols, classes, permutation, s, z, i)
    in
        if closed then
            apply(cols, classes, permutation, s, z, i + 1)
        else
            false
    end

implement normalization_order_permute(cols, classes, permutation, s, z) =
    apply(cols, classes, permutation, s, z, 0)
