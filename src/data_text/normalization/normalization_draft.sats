staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/normalization/normalization_types.sats"

(* The row column holds n rows of 9 words and the mapping column m words inside their
   capacities (at most SZ_MAX bytes, fixed when the draft is made), so every in-range access is proven. An
   access outside [0, n) / [0, m) is not followed: it sets the last field (the draft
   is invalid), the read answers a default and normalization_draft_valid reports it;
   the graph, exclusion and write steps then reject the draft. *)
datavtype NormalizationDraft =
    {c,d,n,m:nat | 36 * n <= c; 4 * m <= d; c <= SZ_MAX; d <= SZ_MAX} NormalizationDraft of (
        BufN(c),
        BufN(d),
        int(n),
        int(m),
        bool
    )

datavtype NormalizationDraftLoad =
      DraftLoaded of NormalizationDraft
    | DraftRejected of NormalizationError

typedef DraftCounts = @{
    rows = int,
    mappings = int,
    valid = bool
}

fun normalization_draft_valid(draft: !NormalizationDraft): bool
fun normalization_draft_count(draft: !NormalizationDraft): [n:nat | 36 * n <= SZ_MAX] int(n)
fun normalization_draft_mappings(draft: !NormalizationDraft): [m:nat | 4 * m <= SZ_MAX] int(m)
fun normalization_draft_row(draft: !NormalizationDraft, i: int): NormalizationRow
(* Row i's mapping span as stored: its offset and its word count (32-bit words, so the range is
   in the type); ~1 when i names no row. A negative value is no span. *)
fun normalization_draft_offset(draft: !NormalizationDraft, i: int): [w:int | w >= I32_MIN] int(w)
fun normalization_draft_span(draft: !NormalizationDraft, i: int): [w:int | w >= I32_MIN] int(w)
(* Row index of scalar cp; ~1 when the draft has no row for it. *)
fun normalization_draft_find(draft: !NormalizationDraft, cp: int): [r:int | r >= ~1] int(r)
(* The mapping word at i (a scalar value); an index outside the mappings, or a negative stored
   word, reads 0 and sets the invalid flag. *)
fun normalization_draft_mapping(draft: !NormalizationDraft, i: int): [v:nat] int(v)
fun normalization_draft_update(draft: !NormalizationDraft, i: int, row: NormalizationRow): void
fun normalization_draft_dispose(draft: NormalizationDraft): void
