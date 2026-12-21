#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_validation.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_data.sats"

fn pair_after(pair: NormalizationPair, left: UnicodeScalarRead, right: UnicodeScalarRead):<> bool =
    pair.left > left orelse (pair.left = left andalso pair.right > right)

(* Pair k after the pair (left, right); its words are three scalars. *)
fun pairs_read
    {c,r,m,p:nat | 4 * norm_body(r,m,p) <= c; c <= SZ_MAX}
    {lp:addr}
    {k:nat | k <= p}
    .<p-k>.
(
    bytes: !BufN(c),
    decoded: !arrayptr(NormalizationPair, lp, p),
    r: int(r),
    m: int(m),
    p: int(p),
    k: int(k),
    left: UnicodeScalarRead,
    right: UnicodeScalarRead
):<!wrt> bool =
    if k >= p then
        true
    else let
        val at = 8 + 9 * r + m + 3 * k
        val first = normalization_scalar_word(bytes, at)
        val second = normalization_scalar_word(bytes, at + 1)
        val composite = normalization_scalar_word(bytes, at + 2)
    in
        if first < 0 then
            false
        else if second < 0 then
            false
        else if composite < 0 then
            false
        else let
            val pair: NormalizationPair = @{left = first, right = second, composite = composite}
        in
            if pair_after(pair, left, right) then let
                val () = arrayptr_set_at<NormalizationPair>(decoded, g1int2uint_int_size(k), pair)
            in
                pairs_read(bytes, decoded, r, m, p, k + 1, first, second)
            end else
                false
        end
    end

implement normalization_pairs_read(bytes, r, m, p, decoded) =
    pairs_read(bytes, decoded, r, m, p, 0, ~1, ~1)

(* A pair is the mapping of its composite: a canonical row, not excluded, whose two mapping words are
   the pair, the first of class 0. *)
fn pair_valid{m:nat | m <= SZ_MAX}(
    data: !NormalizationDataOf(m),
    pair: NormalizationPair
):<1> bool = let
    val row = normalization_info_of{m}(data, pair.composite)
    val first = normalization_info_of{m}(data, pair.left)
    val offset = row.offset
    val count = row.count
in
    if row.excluded then
        false
    else if not(normalization_is_canonical(row.kind)) then
        false
    else if count != 2 then
        false
    else
        normalization_mapping_at(data, offset) = pair.left
            andalso normalization_mapping_at(data, offset + (count - 1)) = pair.right
            andalso first.ccc = 0
end

fun pairs_match{m:nat | m <= SZ_MAX}{p,k:nat | k <= p; p <= SZ_MAX}{lp:addr} .<p-k>. (
    data: !NormalizationDataOf(m),
    pairs: !arrayptr(NormalizationPair, lp, p),
    p: int(p),
    k: int(k)
):<1> bool =
    if k >= p then
        true
    else if pair_valid(data, arrayptr_get_at<NormalizationPair>(pairs, g1int2uint_int_size(k))) then
        pairs_match(data, pairs, p, k + 1)
    else
        false

(* A row is a composition pair when canonical, not excluded, two mapping words and the first has class 0. *)
fn eligible{m:nat | m <= SZ_MAX}(
    data: !NormalizationDataOf(m),
    row: NormalizationRowOf(m)
):<1> bool = let
    val offset = row.offset
    val count = row.count
in
    if row.excluded then
        false
    else if not(normalization_is_canonical(row.kind)) then
        false
    else if count != 2 then
        false
    else let
        val first = normalization_info_of{m}(data, normalization_mapping_at(data, offset))
    in
        first.ccc = 0
    end
end

fun expected_pairs{m:nat | m <= SZ_MAX}{r,i,t:nat | i <= r; r <= SZ_MAX; t <= i}{lr:addr} .<r-i>. (
    data: !NormalizationDataOf(m),
    rows: !arrayptr(NormalizationRowOf(m), lr, r),
    r: int(r),
    i: int(i),
    total: int(t)
):<1> [e:nat] int(e) =
    if i >= r then
        total
    else let
        val row = arrayptr_get_at<NormalizationRowOf(m)>(rows, g1int2uint_int_size(i))
    in
        if eligible{m}(data, row) then
            expected_pairs{m}{r,i + 1,t + 1}(data, rows, r, i + 1, total + 1)
        else
            expected_pairs{m}{r,i + 1,t}(data, rows, r, i + 1, total)
    end

implement normalization_pairs_valid(data) = let
    val+ NormalizationData{m}{r,p}(rows, _, pairs, _, _, r, _, p, _) = data
in
    if p = expected_pairs{m}{r,0,0}(data, rows, r, 0, 0) then
        pairs_match(data, pairs, p, 0)
    else
        false
end
