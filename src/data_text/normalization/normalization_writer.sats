staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"

(* The normalization blob of draft (the bytes a tool writes to disk), or None_vt for a rejected or invalid draft. *)
fun normalization_draft_encode(draft: !NormalizationDraft):<1> Option_vt(Buf)
