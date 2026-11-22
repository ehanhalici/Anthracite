#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_row.sats"

(* invariant: draft row indices are below normalization_draft_count (callers loop on it) *)
fun draft_row_invalid(): NormalizationRow = let val () = anth_die_void() in normalization_default_row(0) end
(* invariant: capacity covers 36*count bytes (draft built by normalization_source) *)
fun draft_find_invalid(): int = anth_die_int()

(* One check per row: the row's nine words lie inside the capacity; the nine
   accesses are then proven. *)
fun read_row{c:nat}(rows: !BufN(c), i: int): NormalizationRow = let
  val k = airlock_int(i)
in if k >= 0 then (if bufn_capacity(rows) >= 36*k+36 then normalization_row_read(rows,9*k) else draft_row_invalid())
  else draft_row_invalid() end
fun write_row{c:nat}(rows: !BufN(c), i: int, row: NormalizationRow): void = let
  val k = airlock_int(i)
in if k >= 0 then (if bufn_capacity(rows) >= 36*k+36 then normalization_row_write(rows,9*k,row) else anth_die_void())
  else anth_die_void() end
fun find_row{c:nat}(rows: !BufN(c), n: int, cp: int): int = let
  val k = airlock_nat(n)
in if bufn_capacity(rows) >= 36*k then normalization_row_search(rows,k,cp) else draft_find_invalid() end

implement normalization_draft_count(draft) = let val+ NormalizationDraft(rows,maps,n,m) = draft in n end
implement normalization_draft_mappings(draft) = let val+ NormalizationDraft(rows,maps,n,m) = draft in m end
implement normalization_draft_row(draft,i) = let
  val @NormalizationDraft(rows,maps,n,m) = draft
  val () = buf_index_var(rows)
  val row = read_row(rows,i)
  val () = buf_unindex_var(rows)
  prval () = fold@(draft)
in row end
implement normalization_draft_find(draft,cp) = let
  val @NormalizationDraft(rows,maps,n,m) = draft
  val () = buf_index_var(rows)
  val found = find_row(rows,n,cp)
  val () = buf_unindex_var(rows)
  prval () = fold@(draft)
in found end
implement normalization_draft_mapping(draft,i) = let val+ NormalizationDraft(rows,maps,n,m) = draft in buf_get32(maps,i) end
implement normalization_draft_update(draft,i,row) = let
  val @NormalizationDraft(rows,maps,n,m) = draft
  val () = buf_index_var(rows)
  val () = write_row(rows,i,row)
  val () = buf_unindex_var(rows)
  prval () = fold@(draft)
in () end
implement normalization_draft_dispose(draft) = let
  val+ ~NormalizationDraft(rows,maps,n,m) = draft
  val () = buf_free(rows)
in buf_free(maps) end
