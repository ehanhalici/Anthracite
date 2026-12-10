(* The kind of the node a stored link (parent, child, sibling) names. A link is
   a plain int read from a node: -1 means "no node" and anything outside the
   count is no node of d either, so both read KNone; a link that names a node
   reads that node's kind. *)
fun link_kind{nD1,tD1:nat}(d: !DocOf(nD1, tD1), link: int): NodeKind =
    case+ node_ix(doc_node_count(d), link) of
    | @{found = true, at = x} => doc_node_kind_at(d, x)
    | @{found = false, at = _} => KNone

fun parent_kind{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)): NodeKind =
    link_kind(d, doc_node_parent_at(d, i))
