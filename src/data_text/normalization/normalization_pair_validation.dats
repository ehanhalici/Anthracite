#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_validation.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_data.sats"

(* Mapping word index holds the scalar expected; false outside the mapping table. *)
fun mapping_is(data: !NormalizationData, index: int, expected: int): bool = let
    val word = normalization_mapping_at(data, index)
in
    word.0 andalso ieq(word.1, expected)
end

fun pair_valid(data: !NormalizationData, left: int, right: int, cp: int): bool = let
    val row = normalization_info(data, cp)
    val first = normalization_info(data, left)
in
    normalization_scalar_valid(left)
        andalso normalization_scalar_valid(right)
        andalso normalization_scalar_valid(cp)
        andalso normalization_is_canonical(row.kind)
        andalso not(row.excluded)
        andalso ieq(row.count, 2)
        andalso mapping_is(data, row.offset, left)
        andalso mapping_is(data, iadd(row.offset, 1), right)
        andalso ieq(first.ccc, 0)
end

fun pairs{n:nat} .<n>. (
    n: int(n),
    data: !NormalizationData,
    i: int,
    previous_left: int,
    previous_right: int
): bool =
    if n = 0 then
        true
    else let
        val pair = normalization_pair_at(data, i)
        val left = pair.1.left
        val right = pair.1.right
        val increasing =
            igt(left, previous_left)
                orelse (ieq(left, previous_left) andalso igt(right, previous_right))
    in
        pair.0
            andalso increasing
            andalso pair_valid(data, left, right, pair.1.composite)
            andalso pairs(n - 1, data, iadd(i, 1), left, right)
    end

(* A row is a composition pair when canonical, not excluded, two mapping words and the first has class 0;
   false when the first word is outside the mapping table. *)
fun eligible(data: !NormalizationData, row: NormalizationRow): bool =
    if not(normalization_is_canonical(row.kind)) orelse row.excluded orelse ine(row.count, 2) then
        false
    else let
        val word = normalization_mapping_at(data, row.offset)
        val first = normalization_info(data, word.1)
    in
        word.0 andalso ieq(first.ccc, 0)
    end

fun expected_pairs{n:nat} .<n>. (n: int(n), data: !NormalizationData, i: int, total: int): int =
    if n = 0 then
        total
    else let
        val row = normalization_row_at(data, i)
        val count =
            if row.0 andalso eligible(data, row.1) then
                1
            else
                0
    in
        expected_pairs(n - 1, data, iadd(i, 1), iadd(total, count))
    end

implement normalization_pairs_valid(data) = let
    val h = normalization_header(data)
    val r = normalization_row_total(data)
    val p = normalization_pair_total(data)
in
    ieq(h.pairs, expected_pairs(r, data, 0, 0)) andalso pairs(p, data, 0, ~1, ~1)
end
