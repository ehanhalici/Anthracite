#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "data_ast/document/doc.sats"

(* The range [st, en) is static: st <= en <= t, so every scan reads proven bytes. *)
fun inl_parse{t,s,e:nat | s <= e; e <= t}(
    d: &DocText(t) >> DocText(t),
    blk_idx: int,
    st: int(s),
    en: int(e)
): void

fun inl_parse_depth{t,s,e:nat | s <= e; e <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    st: int(s),
    en: int(e),
    depth: int,
    last_sib: &NodeRef >> _
): void
