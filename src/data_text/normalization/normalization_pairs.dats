#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/unicode/unicode_sort.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_pairs.sats"

fun composable(row: NormalizationRow): bool =
    normalization_is_canonical(row.kind) andalso ieq(row.count, 2) andalso not(row.excluded)

fun pair_count{n,t:nat} .<n>. (
    n: int(n),
    draft: !NormalizationDraft,
    i: int,
    total: int(t)
): [p:nat] int(p) =
    if n = 0 then
        total
    else if composable(normalization_draft_row(draft, i)) then
        pair_count(n - 1, draft, iadd(i, 1), total + 1)
    else
        pair_count(n - 1, draft, iadd(i, 1), total)

implement normalization_draft_pair_count(draft) =
    pair_count(normalization_draft_count(draft), draft, 0, 0)

(* The output holds 12 bytes for every draft row, so the t-th composable row
   (t <= i < n) is stored at a proven offset; the result is the pair count. *)
fun emit{c,n,i,t:nat | 12 * n <= c; i <= n; t <= i} .<n-i>. (
    n: int(n),
    draft: !NormalizationDraft,
    output: !BufN(c),
    i: int(i),
    t: int(t)
): [r:nat | r <= n] int(r) =
    if i >= n then
        t
    else let
        val row = normalization_draft_row(draft, i)
    in
        if composable(row) then let
            val () = bufn_set32(output, 3 * t, normalization_draft_mapping(draft, row.offset))
            val () = bufn_set32(
                output,
                3 * t + 1,
                normalization_draft_mapping(draft, iadd(row.offset, 1))
            )
            val () = bufn_set32(output, 3 * t + 2, row.cp)
        in
            emit(n, draft, output, i + 1, t + 1)
        end else
            emit(n, draft, output, i + 1, t)
    end

implement normalization_draft_pairs(draft) = let
    val n = normalization_draft_count(draft)
    val output = bufn_make(12 * n + 4)
    val count = emit(n, draft, output, 0, 0)
in
    if unicode_rows_sort(output, count, 3, 1) then (
        if unicode_rows_sort(output, count, 3, 0) then
            DraftPairs(output, count)
        else let
            val () = bufn_free(output)
        in
            DraftPairsRejected()
        end
    ) else let
        val () = bufn_free(output)
    in
        DraftPairsRejected()
    end
end
