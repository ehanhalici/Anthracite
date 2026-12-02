#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_row.sats"
#include "data_text/normalization/normalization_word.hats"

(* The module's one gate for a row or word index handed in as a plain int: lifted once, then the
   comparisons with 0 and the draft's counts are the whole check (airlock_int states nothing). *)
fn index_gate(x: int):<> [v:int] int(v) = airlock_int(x)

(* The capacities cover n rows and m mapping words by construction (the draft type),
   so a row or word whose index is below its count is read and written proven; an
   index outside the counts sets the invalid flag instead of touching memory. *)
fn read_row{c,n:nat | 36 * n <= c; c <= SZ_MAX}{k:int}(
    rows: !BufN(c),
    n: int(n),
    k: int(k)
): @(bool, NormalizationRow) =
    if k < 0 then
        @(false, normalization_default_row(0))
    else if k < n then
        @(true, normalization_row_read(rows, 9 * k))
    else
        @(false, normalization_default_row(0))

fn write_row{c,n:nat | 36 * n <= c; c <= SZ_MAX}{k:int}(
    rows: !BufN(c),
    n: int(n),
    k: int(k),
    row: NormalizationRow
): bool =
    if k < 0 then
        false
    else if k < n then let
        val () = normalization_row_write(rows, 9 * k, row)
    in
        true
    end else
        false

(* Field f of row k as stored (a 32-bit word: its range is in the type); ~1 when k names no row. *)
fn row_word{c,n:nat | 36 * n <= c; c <= SZ_MAX}{f:nat | f < 9}{k:int}(
    rows: !BufN(c),
    n: int(n),
    k: int(k),
    f: int(f)
): [w:int | w >= ~2147483648] int(w) =
    if k < 0 then
        ~1
    else if k < n then
        norm_raw_word(rows, 9 * k + f)
    else
        ~1

(* The mapping word at k (a scalar value, never negative in a draft the parser makes); ~1 when k
   names no word or the stored word is negative. *)
fn read_word{d,m:nat | 4 * m <= d; d <= SZ_MAX}{k:int}(
    maps: !BufN(d),
    m: int(m),
    k: int(k)
): [v:int | v >= ~1] int(v) =
    if k < 0 then
        ~1
    else if k < m then let
        val v = norm_raw_word(maps, k)
    in
        if v >= 0 then v else ~1
    end else
        ~1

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
    val row = read_row(rows, n, index_gate(i))
    val () = if not(row.0) then bad := true else ()
    prval () = fold@(draft)
in
    row.1
end

implement normalization_draft_offset(draft, i) = let
    val+ NormalizationDraft(rows, maps, n, m, bad) = draft
in
    row_word(rows, n, index_gate(i), 3)
end

implement normalization_draft_span(draft, i) = let
    val+ NormalizationDraft(rows, maps, n, m, bad) = draft
in
    row_word(rows, n, index_gate(i), 4)
end

implement normalization_draft_find(draft, cp) = let
    val+ NormalizationDraft(rows, maps, n, m, bad) = draft
in
    normalization_row_search(rows, n, cp)
end

implement normalization_draft_mapping(draft, i) = let
    val @NormalizationDraft(rows, maps, n, m, bad) = draft
    val word = read_word(maps, m, index_gate(i))
    val () = if word < 0 then bad := true else ()
    prval () = fold@(draft)
in
    if word >= 0 then word else 0
end

implement normalization_draft_update(draft, i, row) = let
    val @NormalizationDraft(rows, maps, n, m, bad) = draft
    val stored = write_row(rows, n, index_gate(i), row)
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
