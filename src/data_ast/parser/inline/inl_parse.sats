#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "data_ast/document/doc.sats"

(* The deepest nesting of inline constructs that is still scanned for more (MAX_INLINE_DEPTH of
   ast.sats): a construct's content sits one level below it, and at this depth it is plain text. *)
stadef INLINE_DEPTH_MAX = 6

(* The range [st, en) is static: st <= en <= t, so every scan reads proven bytes. *)
fun inl_parse{t,s,e:nat | s <= e; e <= t}(
    d: &DocText(t) >> DocText(t),
    blk_idx: int,
    st: int(s),
    en: int(e)
): void

(* A line of block text: depth 0, where a trailing block id ends the line. *)
fun inl_parse_depth{t,s,e:nat | s <= e; e <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    st: int(s),
    en: int(e),
    depth: int(0),
    last_sib: &NodeRef >> _
): void

(* The content of a construct at depth 1 .. INLINE_DEPTH_MAX: the same scan, no block id. *)
fun inl_parse_nested{t,s,e,dp:nat | s <= e; e <= t; 1 <= dp; dp <= INLINE_DEPTH_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    st: int(s),
    en: int(e),
    depth: int(dp),
    last_sib: &NodeRef >> _
): void
