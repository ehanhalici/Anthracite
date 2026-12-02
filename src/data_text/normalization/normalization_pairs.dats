#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/unicode/unicode_sort.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_pairs.sats"

fun composable(row: NormalizationRow): bool =
    normalization_is_canonical(row.kind) andalso ieq(row.count, 2) andalso not(row.excluded)

fun pair_count{n,i,t:nat | i <= n; t <= i; 36 * n <= SZ_MAX} .<n-i>. (
    n: int(n),
    draft: !NormalizationDraft,
    i: int(i),
    total: int(t)
): [p:nat] int(p) =
    if i >= n then
        total
    else if composable(normalization_draft_row(draft, i)) then
        pair_count(n, draft, i + 1, total + 1)
    else
        pair_count(n, draft, i + 1, total)

implement normalization_draft_pair_count(draft) =
    pair_count(normalization_draft_count(draft), draft, 0, 0)

(* The second mapping word of row i's span (offset + 1); a span whose offset is not a natural
   below the largest int has none: it reads 0 and sets the draft's invalid flag, as an offset
   outside the mappings does. *)
fn second_word{i:nat}(draft: !NormalizationDraft, i: int(i)): [v:nat] int(v) = let
    val offset = normalization_draft_offset(draft, i)
in
    if offset < 0 then
        normalization_draft_mapping(draft, offset)
    else if offset >= 2147483647 then
        normalization_draft_mapping(draft, ~1)
    else
        normalization_draft_mapping(draft, offset + 1)
end

(* The output holds 12 bytes for every draft row, so the t-th composable row
   (t <= i < n) is stored at a proven offset; the result is the pair count. *)
fun emit{c,n,i,t:nat | 12 * n <= c; i <= n; t <= i; 36 * n <= SZ_MAX} .<n-i>. (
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
            val () = bufn_set32(output, 3 * t + 1, second_word(draft, i))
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
