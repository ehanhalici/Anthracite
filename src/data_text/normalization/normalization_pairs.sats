staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"

(* The sorted pair table: p pairs of 3 words inside a capacity that covers them, or a
   rejection when the pair rows could not be ordered. *)
datavtype DraftPairs =
      {c,p:nat | 12 * p <= c} DraftPairs of (BufN(c), int(p))
    | DraftPairsRejected of ()

fun normalization_draft_pairs(draft: !NormalizationDraft): DraftPairs
fun normalization_draft_pair_count(draft: !NormalizationDraft): [p:nat] int(p)
