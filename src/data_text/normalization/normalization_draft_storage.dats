#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/checked_ix.hats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_row.sats"

(* The capacities cover n rows and m mapping words by construction (the draft type),
   so a row or word whose index is below its count is read and written proven; an
   index outside the counts sets the invalid flag instead of touching memory. *)
fun read_row{c,n:nat | 36 * n <= c}(
    rows: !BufN(c),
    n: int(n),
    i: int
): @(bool, NormalizationRow) = let
    val k = airlock_int(i)
in
    if k >= 0 then (
        if k < n then
            @(true, normalization_row_read(rows, 9 * k))
        else
            @(false, normalization_default_row(0))
    ) else
        @(false, normalization_default_row(0))
end

fun write_row{c,n:nat | 36 * n <= c}(
    rows: !BufN(c),
    n: int(n),
    i: int,
    row: NormalizationRow
): bool = let
    val k = airlock_int(i)
in
    if k >= 0 then (
        if k < n then let
            val () = normalization_row_write(rows, 9 * k, row)
        in
            true
        end else
            false
    ) else
        false
end

fun read_word{d,m:nat | 4 * m <= d}(
    maps: !BufN(d),
    m: int(m),
    i: int
): @(bool, [v:nat] int(v)) = let
    val k = airlock_int(i)
in
    if k >= 0 then (
        if k < m then
            @(true, checked_nat("normalization_draft_mapping", bufn_get32(maps, k)))
        else
            @(false, 0)
    ) else
        @(false, 0)
end

implement normalization_draft_valid(draft) = let
    val+ NormalizationDraft(rows, maps, n, m, bad) = draft
in
    not(bad)
end

implement normalization_draft_count(draft) = let
    val+ NormalizationDraft(rows, maps, n, m, bad) = draft
in
    n
end

implement normalization_draft_mappings(draft) = let
    val+ NormalizationDraft(rows, maps, n, m, bad) = draft
in
    m
end

implement normalization_draft_row(draft, i) = let
    val @NormalizationDraft(rows, maps, n, m, bad) = draft
    val row = read_row(rows, n, i)
    val () = if not(row.0) then bad := true else ()
    prval () = fold@(draft)
in
    row.1
end

implement normalization_draft_find(draft, cp) = let
    val+ NormalizationDraft(rows, maps, n, m, bad) = draft
in
    normalization_row_search(rows, n, cp)
end

implement normalization_draft_mapping(draft, i) = let
    val @NormalizationDraft(rows, maps, n, m, bad) = draft
    val word = read_word(maps, m, i)
    val () = if not(word.0) then bad := true else ()
    prval () = fold@(draft)
in
    word.1
end

implement normalization_draft_update(draft, i, row) = let
    val @NormalizationDraft(rows, maps, n, m, bad) = draft
    val stored = write_row(rows, n, i, row)
    val () = if not(stored) then bad := true else ()
    prval () = fold@(draft)
in
    ()
end

implement normalization_draft_dispose(draft) = let
    val+ ~NormalizationDraft(rows, maps, n, m, bad) = draft
    val () = bufn_free(rows)
in
    bufn_free(maps)
end
