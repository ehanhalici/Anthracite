#include "data_text/arabic/marks/arabic_marks_internal.hats"

(* Roles are a function of the scalar run, so the counting pass and the scatter
   pass recompute them instead of storing them: no role column, no re-read. *)
fun count_roles{c,n,i:nat | i + n <= c} .<n>. (
    left: int(n),
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarTextOf(c),
    counts: !ArabicRoleCounts,
    index: int(i),
    state: ArabicMarkState
): void =
    if left = 0 then
        ()
    else let
        val cp = scalar_value_at(source, index)
        val info = normalization_info(data, cp)
        val step = arabic_mark_step(state, info.ccc, ieq(property_value(mcm, cp), 1))
        val role = arabic_mark_role_code(step.role)
        val () = bufn_set32(counts, role, iadd(bufn_get32(counts, role), 1))
    in
        count_roles(left - 1, data, mcm, source, counts, index + 1, step.state)
    end

fun zero_counts{i:nat | i <= 4} .<4-i>. (counts: !ArabicRoleCounts, index: int(i)): void =
    if index < 4 then let
        val () = bufn_set32(counts, index, 0)
    in
        zero_counts(counts, index + 1)
    end else
        ()

fun offsets{n:nat}{i:nat | i + n <= 4} .<n>. (
    left: int(n),
    counts: !ArabicRoleCounts,
    index: int(i),
    offset: int
): void =
    if left = 0 then
        ()
    else let
        val count = bufn_get32(counts, index)
        val () = bufn_set32(counts, index, offset)
    in
        offsets(left - 1, counts, index + 1, iadd(offset, count))
    end

fun scatter{p,c,n,i:nat | i + n <= c; 4 * c <= p} .<n>. (
    left: int(n),
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarTextOf(c),
    permutation: !BufN(p),
    counts: !ArabicRoleCounts,
    index: int(i),
    state: ArabicMarkState
): void =
    if left = 0 then
        ()
    else let
        val cp = scalar_value_at(source, index)
        val info = normalization_info(data, cp)
        val step = arabic_mark_step(state, info.ccc, ieq(property_value(mcm, cp), 1))
        val role = arabic_mark_role_code(step.role)
        val position = bufn_get32(counts, role)
        val () = bufn_set32(permutation, index, position)
        and () = bufn_set32(counts, role, iadd(position, 1))
    in
        scatter(left - 1, data, mcm, source, permutation, counts, index + 1, step.state)
    end

implement arabic_mark_classify{p,c,s,f}(
    data,
    mcm,
    source,
    permutation,
    counts,
    start,
    finish,
    count
) = let
    val size = finish - start
    val () = zero_counts(counts, 0)
    val () =
        count_roles(size, data, mcm, source, counts, start, @{ccc = 0, gate = MarkPrefixOpen()})
    val () = offsets(4, counts, 0, start)
in
    scatter(
        size,
        data,
        mcm,
        source,
        permutation,
        counts,
        start,
        @{ccc = 0, gate = MarkPrefixOpen()}
    )
end
