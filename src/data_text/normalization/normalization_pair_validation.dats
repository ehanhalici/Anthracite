#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_validation.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_data.sats"

(* Mapping word index holds the scalar expected; false outside the mapping table. *)
fn mapping_is{k:int}(data: !NormalizationData, index: int(k), expected: int):<1> bool = let
    val word = normalization_mapping_read(data, index)
in
    word >= 0 andalso ieq(word, expected)
end

fn pair_valid(data: !NormalizationData, left: I32, right: I32, cp: I32):<1> bool = let
    val row = normalization_info_of(data, cp)
    val first = normalization_info_of(data, left)
in
    normalization_scalar_valid(left)
        andalso normalization_scalar_valid(right)
        andalso normalization_scalar_valid(cp)
        andalso normalization_is_canonical(row.kind)
        andalso not(row.excluded)
        andalso ieq(row.count, 2)
        andalso mapping_is(data, row.offset, left)
        andalso mapping_is(data, row.offset + 1, right)
        andalso ieq(first.ccc, 0)
end

fun pairs{n,i:nat | i + n <= SZ_MAX} .<n>. (
    n: int(n),
    data: !NormalizationData,
    i: int(i),
    previous_left: int,
    previous_right: int
):<1> bool =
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
            andalso pairs(n - 1, data, i + 1, left, right)
    end

(* A row is a composition pair when canonical, not excluded, two mapping words and the first has class 0;
   false when the first word is outside the mapping table. *)
fn eligible(data: !NormalizationData, row: NormalizationRow):<1> bool =
    if not(normalization_is_canonical(row.kind)) orelse row.excluded orelse ine(row.count, 2) then
        false
    else let
        val word = normalization_mapping_read(data, row.offset)
    in
        if word >= 0 then let
            val first = normalization_info_of(data, word)
        in
            ieq(first.ccc, 0)
        end else
            false
    end

fun expected_pairs{n,i,t:nat | i + n <= SZ_MAX; t <= i} .<n>. (
    n: int(n),
    data: !NormalizationData,
    i: int(i),
    total: int(t)
):<1> [e:nat] int(e) =
    if n = 0 then
        total
    else let
        val row = normalization_row_at(data, i)
    in
        if row.0 andalso eligible(data, row.1) then
            expected_pairs(n - 1, data, i + 1, total + 1)
        else
            expected_pairs(n - 1, data, i + 1, total)
    end

implement normalization_pairs_valid(data) = let
    val h = normalization_header(data)
    val r = normalization_row_total(data)
    val p = normalization_pair_total(data)
in
    h.pairs = expected_pairs(r, data, 0, 0) andalso pairs(p, data, 0, ~1, ~1)
end
