#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "search/ix_store.sats"

fun ix_extract_doc{nD1,tD1:nat}(d: !DocOf(nD1, tD1), fid: int, ixs: &Buf >> _, ixp: &Buf >> _, ixb: &Buf >> _): void
fun ix_walk_vault(vault: !Buf, ixf: &IxFiles >> _, ixp: &Buf >> _, trunc: &int >> _): void
fun ix_index_file(path: string, fid: int, ixs: &Buf >> _, ixp: &Buf >> _, ixb: &Buf >> _): void
(* Indexes the stale files within budget_ns: 0 when every file was visited, 1 when the time budget ran out first. *)
fun ix_step_all(vault: !Buf, ixf: &IxFiles >> _, ixs: &Buf >> _, ixp: &Buf >> _, ixb: &Buf >> _, budget_ns: lint): [r:nat | r <= 1] int(r)
