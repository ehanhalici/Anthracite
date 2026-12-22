(* The kind of the node a link (parent, child, sibling) names; KNone for no node. *)
fn link_kind{nD1,tD1:nat}(d: !DocOf(nD1, tD1), link: NodeRefOf(nD1)):<!ntm> NodeKind =
    if link < 0 then
        KNone
    else
        doc_node_kind_at(d, link)

fn parent_kind{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)):<1> NodeKind =
    link_kind(d, doc_node_parent_at(d, i))
