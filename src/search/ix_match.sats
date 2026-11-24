#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "search/ix_store.sats"
staload "data_ast/document/doc.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"

datatype SearchScope = ScopeVault | ScopeDoc

fun ix_match_search(q: !Buf, vault: !Buf, tabs: !Tabs, ixf: !IxFiles, ixs: !Buf, ixp: !Buf, ixb: &Buf >> _,
                    hits: &Buf >> _, hmeta: &Buf >> _, hjump: &Buf >> _, hn: &int >> _,
                    nfiles_hit: &int >> _, is_partial: &int >> _): void

(* The document position of the first match of q from from_pos (dir > 0 forwards,
   otherwise backwards), or ~1 when there is none. *)
fun ix_doc_find{nD1,tD1:nat}(d: !DocOf(nD1, tD1), q: !Buf, from_pos: int, dir: int): [r:int | r >= ~1] int(r)
fun doc_reveal{nD1,tD1:nat}(d: !DocOf(nD1, tD1), off: int): void
