(* The node shapes the block and the inline parser share. The document only grows here, so every
   reference handed in (n0 nodes) is one of the document handed back (n1 >= n0 nodes). *)

(* A child [st, en) after the child prev; an empty range adds nothing and prev stays the last. *)
fun add_unless_empty{n0,t:nat}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    kind: NodeKind,
    st: DocPos,
    en: DocPos,
    parent: NodeRefOf(n0),
    prev: NodeRefOf(n0),
    flags: NodeFlags
):<1> #[n1:nat | n0 <= n1] NodeRefOf(n1) =
    if en > st then
        doc_node_add(d, kind, st, en, parent, prev, 0, flags)
    else
        prev

(* The last child after an add: the new node, or the one before it when the add was refused. *)
fn child_or{a,p:int | ~1 <= a; ~1 <= p}(
    added: int(a),
    prev: int(p)
):<> [r:int | (a >= 0 && r == a) || (a < 0 && r == p)] int(r) = if added >= 0 then added else prev
