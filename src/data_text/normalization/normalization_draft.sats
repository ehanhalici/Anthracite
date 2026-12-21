staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"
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

fun normalization_draft_valid(draft: !NormalizationDraft):<> bool
fn normalization_draft_count(draft: !NormalizationDraft):<> [n:nat | 36 * n <= SZ_MAX] int(n)
fn normalization_draft_mappings(draft: !NormalizationDraft):<> [m:nat | 4 * m <= SZ_MAX] int(m)
(* Row i, read through the row gate; the default row, with the draft marked invalid, when i names
   no row or the stored words are no row (outside the range of a field). *)
fun normalization_draft_row{k:int}(draft: !NormalizationDraft, i: int(k)):<!wrt> NormalizationRow
(* Row index of scalar cp; ~1 when the draft has no row for it. *)
fn normalization_draft_find(
    draft: !NormalizationDraft,
    cp: UnicodeScalar
):<1> [r:int | r >= ~1] int(r)
(* The mapping word at i; an index outside the mappings, or a stored word that is no scalar, reads 0 and sets the invalid flag. *)
fun normalization_draft_mapping{k:int}(draft: !NormalizationDraft, i: int(k)):<!wrt> UnicodeScalar
fun normalization_draft_update{k:int}(
    draft: !NormalizationDraft,
    i: int(k),
    row: NormalizationRow
):<!wrt> void
fun normalization_draft_dispose(draft: NormalizationDraft):<1> void
