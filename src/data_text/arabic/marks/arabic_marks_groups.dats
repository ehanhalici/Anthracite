#include "data_text/arabic/marks/arabic_marks_internal.hats"

fun end_of{c,i:nat | i <= c} .<c-i>. (
    count: int(c),
    data: !NormalizationData,
    source: !ScalarTextOf(c),
    index: int(i)
): [j:int | i <= j; j <= c] int(j) =
    if index >= count then
        index
    else let
        val info = normalization_info(data, scalar_value_at(source, index))
    in
        if ieq(info.ccc, 0) then
            index
        else
            end_of(count, data, source, index + 1)
    end

fun walk{p,c,i:nat | i <= c; 4 * c <= p} .<c-i>. (
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarTextOf(c),
    permutation: !BufN(p),
    counts: !ArabicRoleCounts,
    index: int(i),
    count: int(c)
): void =
    if index >= count then
        ()
    else let
        val info = normalization_info(data, scalar_value_at(source, index))
    in
        if ieq(info.ccc, 0) then
            walk(data, mcm, source, permutation, counts, index + 1, count)
        else let
            val finish = end_of(count, data, source, index + 1)
            val () =
                arabic_mark_classify(data, mcm, source, permutation, counts, index, finish, count)
        in
            walk(data, mcm, source, permutation, counts, finish, count)
        end
    end

implement arabic_mark_groups{p,c}(data, mcm, source, permutation, counts, count) =
    walk(data, mcm, source, permutation, counts, 0, count)
