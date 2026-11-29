#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "search/ix_store.sats"

(* 1 when every check passed, 0 otherwise. The check of the indexed search on a fixture file
   is the shell's (ui_workspace/application/search_effects.sats app_ix_selftest). *)
fun ix_selftest(): [r:nat | r <= 1] int(r)
(* A one-file index of text under path, in memory (the shell wrote the file). *)
fun ix_test_index(
    path: !Buf,
    text: string,
    ixf: &IxFiles >> _,
    ixs: &Buf >> _,
    ixp: &Buf >> _,
    ixb: &Buf >> _
): void
