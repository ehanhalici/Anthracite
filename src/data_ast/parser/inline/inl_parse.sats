#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "data_ast/document/doc.sats"

(* The deepest nesting of inline constructs that is still scanned for more (MAX_INLINE_DEPTH of
   ast.sats): a construct's content sits one level below it, and at this depth it is plain text. *)
stadef INLINE_DEPTH_MAX = 6

(* A line of block text: depth 0, where a trailing block id ends the line. *)
fun inl_parse_depth{n0,t,s,e:nat | s <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    st: int(s),
    en: int(e),
    depth: int(0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1)
):<1> #[n1:nat | n0 <= n1] void

(* The content of a construct at depth 1 .. INLINE_DEPTH_MAX: the same scan, no block id. *)
fun inl_parse_nested
    {n0,t,s,e,dp:nat | s <= e; e <= t; t <= DOC_TEXT_MAX; 1 <= dp; dp <= INLINE_DEPTH_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    st: int(s),
    en: int(e),
    depth: int(dp),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1)
):<1> #[n1:nat | n0 <= n1] void
