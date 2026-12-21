(* The first node of old [lo, hi) that starts at pos or after, hi when none does. Starts never fall
   along a table (ast_verify's first rule), and hi - lo shrinks each step. *)
fun old_node_from{o:nat | o <= DOC_NODE_MAX}{lo,hi:nat | lo <= hi; hi <= o} .<hi-lo>. (
    old: !OldNodes(o),
    pos: EditPos,
    lo: int(lo),
    hi: int(hi)
):<1> [r:nat | lo <= r; r <= hi] int(r) =
    if lo >= hi then
        lo
    else let
        val mid = lo + (hi - lo) / 2
        val row = old_node_at(old, mid)
    in
        if row.start < pos then
            old_node_from(old, pos, mid + 1, hi)
        else
            old_node_from(old, pos, lo, mid)
    end

(* The top-level old node that started at pos, or ~1. Nodes that start together are an ancestor and
   its first descendants, and the ancestor comes first in the table. *)
fun old_top_at{o:nat | o <= DOC_NODE_MAX}(
    old: !OldNodes(o),
    total: int(o),
    pos: EditPos
):<1> NodeRefOf(o) = let
    val i = old_node_from(old, pos, 0, total)
in
    if i < total then let
        val row = old_node_at(old, i)
    in
        if row.start <> pos then
            ~1
        else if row.parent >= 0 then
            ~1
        else
            i
    end else
        ~1
end

(* The old top-level node the line at cur was: past the edited bytes (minpos), the text at cur stood
   at cur - delta before the edit. *)
fun check_resync_hit{o:nat | o <= DOC_NODE_MAX}(
    old: !OldNodes(o),
    total: int(o),
    cur: DocPos,
    minpos: DocPos,
    delta: EditDelta
):<1> NodeRefOf(o) =
    if cur >= minpos then
        old_top_at(old, total, cur - delta)
    else
        ~1

(* One line per step; the dispatch returns the start of the next line with the
   proof cur < q <= t (blk_end), so t - cur falls and no run-time progress
   check remains. A parse that failed (node limit) ends the loop at the line it
   stopped on; the reason is in doc_parse_status. *)
fun parse_lines_at
    {n0,t:nat | t <= DOC_TEXT_MAX}
    {o:nat | o <= DOC_NODE_MAX}
    {cur:nat | cur <= t}
    .<t-cur>.
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    tl: int(t),
    cur: int(cur),
    old: !OldNodes(o),
    total: int(o),
    delta: EditDelta,
    minpos: DocPos,
    matched_old: &NodeRefOf(o) >> _
):<1> #[n1:nat | n0 <= n1] [q:nat | cur <= q; q <= t] int(q) =
    if cur >= tl then
        cur
    else if is_parse_stopped(doc_parse_status(d)) then
        cur
    else let
        val le = line_end_at(d, cur, cur, tl)
        val nxt = line_next_lt(d, cur, tl)
        var cols: IndentCols = 0
        val p = indent_cols(d, cur, le, cols)
    in
        if p < le then let
            val b = doc_byte_at(d, p)
            val hit = check_resync_hit(old, total, cur, minpos, delta)
        in
            if hit >= 0 then
                (matched_old := hit; cur)
            else let
                val np = dispatch_line(d, cur, le, nxt, tl, p, b)
            in
                parse_lines_at(d, tl, np, old, total, delta, minpos, matched_old)
            end
        end else
            parse_lines_at(d, tl, nxt, old, total, delta, minpos, matched_old)
    end

(* A parse that stopped early keeps the text intact and the nodes built so far;
   the reason is in the document (doc_parse_status) and in the log. *)
fun parse_report{n,t:nat}(d: !DocOf(n, t)):<1> void =
    case+ doc_parse_status(d) of
    | ParseOk() => ()
    | ParseNodeLimit() => println!("event=parse status=failed reason=node_limit")
    | ParseTextRange() => println!("event=parse status=failed reason=text_range")

implement ast_parse_all(d) = let
    val () = performance_note(PERF_AST_PARSES, 1)
    val is_md = doc_is_md(d)
in
    if is_off(is_md) then
        (doc_clear_nodes(d); doc_set_span(d, 0))
    else let
        val () = doc_clear_nodes(d)
        val none = old_nodes_none()
        var matched_old: NodeRef
        val () = matched_old := ~1
        val span_len = doc_text_len(d)
        (* A whole parse reads to the end of the text or stops on a reason in doc_parse_status. *)
        val _ = parse_lines_at(d, span_len, 0, none, 0, 0, 0, matched_old)
        val () = old_nodes_free(none)
        val () = doc_set_span(d, span_len)
    in
        parse_report(d)
    end
end

(* The change of a node index by a splice: a new index minus an old one, both node indexes. *)
typedef IdxDelta = [d:int | ~DOC_NODE_MAX <= d; d <= DOC_NODE_MAX] int(d)

(* The node an old reference names after the splice; none when that node was not added again. *)
fn moved_ref{o,n:nat | o <= DOC_NODE_MAX}(
    link: NodeRefOf(o),
    idxdelta: IdxDelta,
    n: int(n)
):<> NodeRefOf(n) =
    if link < 0 then
        ~1
    else let
        val at = link + idxdelta
    in
        if at < 0 then ~1 else if at < n then at else ~1
    end

(* The end of a subtree after the splice: the end of the table when its last nodes were not added
   again. *)
fn moved_end{o,n:nat | o <= DOC_NODE_MAX}(
    subend: natLte(o),
    idxdelta: IdxDelta,
    n: int(n)
):<> natLte(n) = let
    val at = subend + idxdelta
in
    if at < 0 then 0 else if at < n then at else n
end

(* clamp: the content of a node past the edit is past it too and lies in the text, so neither bound
   is ever met: they state the range for the type. *)
fn text_pos_of(pos: EditPos):<> DocPos = max(0, min(pos, SZ_MAX_VALUE))

(* Old node i added again at its place after the edit. Its range is one of the edited text; a range
   that is none is refused as doc_node_add refuses it. *)
fun readd_node{n0,t:nat}{o:nat | o <= DOC_NODE_MAX}{i:nat | i < o}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    old: !OldNodes(o),
    i: int(i),
    delta: EditDelta,
    idxdelta: IdxDelta
):<1> #[n1:nat | n0 <= n1] void = let
    val was = old_node_at(old, i)
    val st = was.start + delta
    val en = was.finish + delta
in
    if st < 0 then
        ()
    else if st >= en then
        ()
    else if en > SZ_MAX_VALUE then
        ()
    else let
        val n = doc_node_count(d)
        val cs = text_pos_of(was.cstart + delta)
        val ce = text_pos_of(was.cend + delta)
        val parent = moved_ref{o,n0}(was.parent, idxdelta, n)
        (* A refusal is recorded in doc_parse_status, and no link will name the node. *)
        val _ = doc_node_readd(d, old, i, st, en, cs, ce, parent)
    in
    end
end

(* Old nodes [i, h) added again in their order. *)
fun readd_nodes{n0,t:nat}{o,i,h:nat | i <= h; h <= o; o <= DOC_NODE_MAX} .<h-i>. (
    d: &DocOf(n0, t) >> DocOf(n1, t),
    old: !OldNodes(o),
    i: int(i),
    h: int(h),
    delta: EditDelta,
    idxdelta: IdxDelta
):<1> #[n1:nat | n0 <= n1] void =
    if i < h then let
        val () = readd_node(d, old, i, delta, idxdelta)
    in
        readd_nodes(d, old, i + 1, h, delta, idxdelta)
    end else
        ()

(* The links of old nodes [i, h), once all of them are in the table. *)
fun relink_nodes{n,t:nat}{o,i,h:nat | i <= h; h <= o; o <= DOC_NODE_MAX} .<h-i>. (
    d: !DocOf(n, t),
    n: int(n),
    old: !OldNodes(o),
    i: int(i),
    h: int(h),
    idxdelta: IdxDelta
):<1> void =
    if i < h then let
        val k = moved_ref{o,n}(i, idxdelta, n)
        val () =
            if k >= 0 then let
                val was = old_node_at(old, i)
            in
                doc_node_relink(
                    d,
                    k,
                    moved_ref{o,n}(was.next_sib, idxdelta, n),
                    moved_ref{o,n}(was.first_child, idxdelta, n),
                    moved_end{o,n}(was.subend, idxdelta, n)
                )
            end else
                ()
    in
        relink_nodes(d, n, old, i + 1, h, idxdelta)
    end else
        ()

(* Old nodes [i, h), which the edit left alone, back in the table with their links. *)
fun copy_nodes{n0,t:nat}{o,i,h:nat | i <= h; h <= o; o <= DOC_NODE_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    old: !OldNodes(o),
    i: int(i),
    h: int(h),
    delta: EditDelta,
    idxdelta: IdxDelta
):<1> #[n1:nat | n0 <= n1] void = let
    val () = readd_nodes(d, old, i, h, delta, idxdelta)
    val n = doc_node_count(d)
in
    relink_nodes(d, n, old, i, h, idxdelta)
end
