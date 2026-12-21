(* The top-level node after the top-level node i: every step moves at least one node forward. *)
fn next_top{n,t,i:nat | i < n; n <= DOC_NODE_MAX}(
    d: !DocOf(n, t),
    i: int(i)
):<1> [k:int | i < k; k <= n] int(k) = let
    val sub = doc_node_subend_at(d, i)
in
    if sub > i then sub else i + 1
end

(* The last top-level node from the top-level node i on, or last when i is the end of the table. *)
fun last_top_from{n,t,i:nat | i <= n; n <= DOC_NODE_MAX} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    last: NodeRefOf(n)
):<1> NodeRefOf(n) =
    if i < n then
        last_top_from(d, n, next_top(d, i), i)
    else
        last

(* The top-level node an offset falls in or before, and the top-level node before that one. *)
typedef TopAt(n:int) = @{
    prev = NodeRefOf(n),
    at = NodeRefOf(n)
}

fun find_top_from{n,t,i:nat | i <= n; n <= DOC_NODE_MAX} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    off: DocPos,
    i: int(i),
    prev: NodeRefOf(n)
):<1> TopAt(n) =
    if i >= n then
        @{prev = prev, at = ~1}
    else if off <= doc_node_end_at(d, i) then
        @{prev = prev, at = i}
    else
        find_top_from(d, n, off, next_top(d, i), i)

fun find_top{n,t:nat}(d: !DocOf(n, t), off: DocPos):<1> TopAt(n) = let
    val n = doc_node_count(d)
in
    find_top_from(d, n, off, 0, ~1)
end

(* The next sibling of the top-level node i (none: nothing to link) is the node k, none when the
   table ends before it. *)
fun link_next_top{n,t,k:nat}(d: !DocOf(n, t), i: NodeRef, k: int(k)):<!ntm,!wrt> void = let
    val n = doc_node_count(d)
in
    if i < 0 then
        ()
    else if i >= n then
        ()
    else if k < n then
        doc_node_set_next_sib_at(d, i, k)
    else
        doc_node_set_next_sib_at(d, i, ~1)
end

(* The old nodes from the one the parse met again (none: the parse reached the end of the text) go
   after the parsed ones [head_end, ..). *)
fun splice_tail{n0,t:nat}{o,h:nat | o <= DOC_NODE_MAX; h <= n0}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    old: !OldNodes(o),
    total: int(o),
    head_end: int(h),
    delta: EditDelta,
    matched_old: NodeRefOf(o)
):<1> #[n1:nat | n0 <= n1] void =
    if matched_old >= 0 then let
        val tail = doc_node_count(d)
        val last_new_top = last_top_from(d, tail, head_end, ~1)
        val idxdelta = tail - matched_old
        val () = copy_nodes(d, old, matched_old, total, delta, idxdelta)
    in
        link_next_top(d, last_new_top, tail)
    end else
        ()

(* p0 is a line start or a stored node start; one gate narrows it to a position in [0, t]. One
   beyond the text is rejected visibly (ParseTextRange), parses nothing and leaves the span 0. *)
fun parse_span_from{n0,t:nat | t <= DOC_TEXT_MAX}{o:nat | o <= DOC_NODE_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    p0: DocPos,
    old: !OldNodes(o),
    total: int(o),
    delta: EditDelta,
    minpos: DocPos,
    matched_old: &NodeRefOf(o) >> _
):<1> #[n1:nat | n0 <= n1] Sz = let
    val tl = doc_text_len(d)
in
    if p0 <= tl then let
        val q = parse_lines_at(d, tl, p0, old, total, delta, minpos, matched_old)
    in
        q - p0
    end else let
        val () = println!("event=parse status=failed reason=text_range from=", p0, " text=", tl)
        val () = doc_parse_reject(d, ParseTextRange)
    in
        0
    end
end

(* The node c_top = k < n is the top-level node the edit falls in and p_top the one before it: the
   first k old nodes go back as they are, the text from c_top on is parsed again until it meets an
   old top-level node past the edit, and the old nodes from there on follow. *)
fun ast_reparse_do{t,n,k:nat | k < n; t <= DOC_TEXT_MAX}{a,o,w:nat | a + w <= t; o <= SZ_MAX}(
    d: &DocOf(n, t) >> DocText(t),
    at: int(a),
    oldlen: int(o),
    newlen: int(w),
    p_top: NodeRefOf(n),
    c_top: int(k)
):<1> void = let
    val at_line = doc_line_of(d, at)
    val at_ls = doc_line_start(d, at_line)
    val p0 = min(at_ls, doc_node_start_at(d, c_top))
    val delta = newlen - oldlen
    val total = doc_node_count(d)
    val old = doc_nodes_take(d)
    val () = copy_nodes(d, old, 0, c_top, 0, 0)
    val head_end = doc_node_count(d)
    var matched_old: NodeRef
    val () = matched_old := ~1
    val span = parse_span_from(d, p0, old, total, delta, at + newlen, matched_old)
    val () = splice_tail(d, old, total, head_end, delta, matched_old)
    val () = link_next_top(d, p_top, head_end)
    val () = old_nodes_free(old)
    val () = doc_set_span(d, span)
    val () = doc_set_span_from(d, p0)
in
    parse_report(d)
end

(* A text line followed by an underline is one block (a setext heading), so an
   edit in the line after a block can change that block: the parse starts one
   top-level node earlier, when there is one. *)
fun step_back_top{n,t:nat}(d: !DocOf(n, t), top: TopAt(n)):<1> TopAt(n) = let
    val before = top.prev
in
    if before >= 0 then let
        val back = doc_node_start_at(d, before)
    in
        find_top(d, back)
    end else
        top
end

(* The incremental reparse of a parsed Markdown document after an edit; an edit after the last node
   is parsed in full. *)
fun reparse_edit{t:nat | t <= DOC_TEXT_MAX}{a,o,w:nat | a + w <= t; o <= SZ_MAX}(
    d: &DocText(t) >> DocText(t),
    at: int(a),
    oldlen: int(o),
    newlen: int(w)
):<1> void = let
    val found = find_top(d, at)
in
    if found.at < 0 then
        ast_parse_all(d)
    else let
        val top = step_back_top(d, found)
        val c_top = top.at
    in
        if c_top >= 0 then
            ast_reparse_do(d, at, oldlen, newlen, top.prev, c_top)
        else
            ast_parse_all(d)
    end
end

implement ast_reparse_v2(d, at, oldlen, newlen) = let
    prval () = doc_bounds(d)
#ifdef ANTHRACITE_PHASE_PROBE
#then
    val t0 = performance_mark()
#endif
    val is_md = doc_is_md(d)
    val () =
        if is_off(is_md) then
            (doc_clear_nodes(d); doc_set_span(d, 0))
        else if doc_node_count(d) <= 0 then
            ast_parse_all(d)
        else
            reparse_edit(d, at, oldlen, newlen)
#ifdef ANTHRACITE_PHASE_PROBE
#then
    val () = performance_mark_end(PERF_PHASE_AST_REPARSE, t0)
#endif
in
    ()
end
