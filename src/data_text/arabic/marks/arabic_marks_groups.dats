#include "data_text/arabic/marks/arabic_marks_internal.hats"
#include "data_text/private/buf_slot.hats"

(* The end of the run of non-zero ccc that starts at index. *)
fun end_of{c,i:nat | i <= c; c <= ARABIC_MARKS_LIMIT} .<c-i>. (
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

fun walk{m,c,i:nat | i <= c; c <= m; c <= ARABIC_MARKS_LIMIT} .<c-i>. (
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarTextOf(c),
    scratch: !ArabicMarkScratchOf(m),
    index: int(i),
    count: int(c)
): void =
    if index >= count then
        ()
    else let
        val info = normalization_info(data, scalar_value_at(source, index))
    in
        if ieq(info.ccc, 0) then
            walk(data, mcm, source, scratch, index + 1, count)
        else let
            val finish = end_of(count, data, source, index + 1)
            val () = arabic_mark_classify(data, mcm, source, scratch, index, finish - index)
        in
            walk(data, mcm, source, scratch, finish, count)
        end
    end

(* A group never exceeds the text, so a scratch of one position per scalar holds any group. *)
implement arabic_mark_groups{c}(data, mcm, source, count) = let
    val [r:int] roles = alloc(count)
    val [a:int] scalars = alloc(4 * count)
    val [b:int] starts = alloc(4 * count)
    val [e:int] ends = alloc(4 * count)
    val scratch: ArabicMarkScratchOf(c) = ArabicMarkScratch(roles, scalars, starts, ends)
    val () = walk(data, mcm, source, scratch, 0, count)
    val+ ~ArabicMarkScratch(roles, scalars, starts, ends) = scratch
    val () = bufn_free(roles)
    and () = bufn_free(scalars)
    and () = bufn_free(starts)
    and () = bufn_free(ends)
in
end
