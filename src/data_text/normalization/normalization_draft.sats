staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"

(* The row column holds n rows of 9 words and the mapping column m words inside their
   capacities (fixed when the draft is made), so every in-range access is proven. An
   access outside [0, n) / [0, m) is not followed: it sets the last field (the draft
   is invalid), the read answers a default and normalization_draft_valid reports it;
   the graph, exclusion and write steps then reject the draft. *)
datavtype NormalizationDraft =
    {c,d,n,m:nat | 36 * n <= c; 4 * m <= d} NormalizationDraft of (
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
fun normalization_draft_count(draft: !NormalizationDraft): [n:nat] int(n)
fun normalization_draft_mappings(draft: !NormalizationDraft): [m:nat] int(m)
fun normalization_draft_row(draft: !NormalizationDraft, i: int): NormalizationRow
(* Row index of scalar cp; ~1 when the draft has no row for it. *)
fun normalization_draft_find(draft: !NormalizationDraft, cp: int): [r:int | r >= ~1] int(r)
(* The mapping word at i (a scalar value); an index outside the mappings reads 0 and sets the invalid flag. *)
fun normalization_draft_mapping(draft: !NormalizationDraft, i: int): [v:nat] int(v)
fun normalization_draft_update(draft: !NormalizationDraft, i: int, row: NormalizationRow): void
fun normalization_draft_dispose(draft: NormalizationDraft): void
