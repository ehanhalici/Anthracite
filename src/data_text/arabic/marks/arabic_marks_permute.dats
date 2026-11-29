#include "data_text/arabic/marks/arabic_marks_internal.hats"

(* The permutation is a bijection on each group, so cycles close within count
   steps; a word outside [0,count) or a cycle that stays open is reported as false. *)
fun cycle{p,c,n,i,node:nat | node < c; i < c; 4 * c <= p} .<n>. (
    left: int(n),
    source: !ScalarTextOf(c),
    permutation: !BufN(p),
    count: int(c),
    start: int(i),
    node: int(node),
    carry: ArabicMarkUnit
): bool =
    if left = 0 then
        false
    else let
        val target = airlock_int(bufn_get32(permutation, node))
    in
        if target < 0 then
            false
        else if target >= count then
            false
        else let
            val next = arabic_mark_unit(source, target)
            val () = arabic_mark_store(source, target, carry)
            val () = bufn_set32(permutation, node, node)
        in
            if target = start then
                true
            else
                cycle(left - 1, source, permutation, count, start, target, next)
        end
    end

fun walk{p,c,n,i:nat | i + n <= c; 4 * c <= p} .<n>. (
    left: int(n),
    source: !ScalarTextOf(c),
    permutation: !BufN(p),
    count: int(c),
    index: int(i)
): bool =
    if left = 0 then
        true
    else let
        val closed =
            if ieq(bufn_get32(permutation, index), index) then
                true
            else
                cycle(
                    count,
                    source,
                    permutation,
                    count,
                    index,
                    index,
                    arabic_mark_unit(source, index)
                )
    in
        if closed then
            walk(left - 1, source, permutation, count, index + 1)
        else
            false
    end

implement arabic_mark_permute{p,c}(source, permutation, count) =
    walk(count, source, permutation, count, 0)
