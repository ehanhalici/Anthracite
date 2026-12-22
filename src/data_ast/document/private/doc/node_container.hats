(* The containers around a node: the list item or quote its line opens. A parent precedes its
   children in the node table, so the walk towards the root ends. *)

fun ancestor_list_line{n,t:nat}{i:nat | i < n} .<i>. (
    d: !DocOf(n, t),
    i: int(i),
    line: DocLine
):<1> bool = let
    val p = doc_node_parent_at(d, i)
in
    if p < 0 then
        false
    else if p < i then
        (is_kind(doc_node_kind_at(d, p), KLi)
            andalso ieq(doc_line_of(d, doc_node_start_at(d, p)), line))
            orelse ancestor_list_line(d, p, line)
    else
        false
end

fun ancestor_quoted{n,t:nat}{i:nat | i < n} .<i>. (d: !DocOf(n, t), i: int(i)):<1> bool = let
    val p = doc_node_parent_at(d, i)
in
    if p < 0 then
        false
    else if p < i then
        is_kind(doc_node_kind_at(d, p), KQuote)
            orelse is_kind(doc_node_kind_at(d, p), KCallout)
            orelse ancestor_quoted(d, p)
    else
        false
end

implement doc_node_on_list_line(d, i) =
    case+ node_ix(doc_node_count(d), i) of
    | @{found = false, at = _} => false
    | @{found = true, at = nx} => let
            val line = doc_line_of(d, doc_node_start_at(d, nx))
        in
            ancestor_list_line(d, nx, line)
        end

implement doc_node_in_quote(d, i) =
    case+ node_ix(doc_node_count(d), i) of
    | @{found = false, at = _} => false
    | @{found = true, at = nx} => ancestor_quoted(d, nx)
