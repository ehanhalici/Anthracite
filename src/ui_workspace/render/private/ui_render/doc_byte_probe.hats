(* The byte at p as a proposition: p lies inside the text and its byte is ch.
   An outside position holds no byte, so the answer is false (not a default);
   a caller that needs the byte itself parses with text_ix. *)
fun doc_byte_is{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, ch: int): bool =
    case+ text_ix(doc_text_len(d), p) of
    | @{found = true, at = q} => ieq(doc_byte_at(d, q), ch)
    | @{found = false, at = _} => false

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
