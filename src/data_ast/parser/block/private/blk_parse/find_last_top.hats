(* The range [from_i, to_i) holds to_i - from_i nodes at most; an empty or inverted
   range has no node to visit and gives default_val. *)
fun find_last_top{n,t,f,e:nat}(
    d: !DocOf(n, t),
    from_i: int(f),
    to_i: int(e),
    default_val: NodeRef
):<1> NodeRef =
    if to_i > from_i then
        find_last_top_left(to_i - from_i, d, doc_node_count(d), from_i, to_i, default_val)
    else
        default_val

(* left bounds the nodes still to visit (nnodes - cur); each step moves at
   least one node forward. *)
fun find_top_left{n,t:nat | n <= DOC_NODE_MAX}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    n: int(n),
    off: int,
    cur: int,
    prev: NodeRef,
    p_top: &NodeRef >> _,
    c_top: &NodeRef >> _
):<1> void =
    if left = 0 then
        (p_top := prev; c_top := ~1)
    else
        case+ node_ix(n, cur) of
        | @{found = false, at = _} => (p_top := prev; c_top := ~1)
        | @{found = true, at = ci} => let
                val st = doc_node_start_at(d, ci)
                val en = doc_node_end_at(d, ci)
                val sub = doc_node_subend_at(d, ci)
                val next_cur = (if igt(sub, cur) then sub else ci + 1)
            in
                if ige(off, st) andalso ile(off, en) then
                    (p_top := prev; c_top := ci)
                else if ilt(off, st) then
                    (p_top := prev; c_top := ci)
                else
                    find_top_left(left - 1, d, n, off, next_cur, ci, p_top, c_top)
            end

fun find_top{n,t:nat}(
    d: !DocOf(n, t),
    off: int,
    p_top: &NodeRef >> _,
    c_top: &NodeRef >> _
):<1> void = let
    val n = doc_node_count(d)
in
    find_top_left(n, d, n, off, 0, ~1, p_top, c_top)
end

(* left bounds the nodes still to visit (nnodes - cur). *)
fun collect_res_left{n,t:nat | n <= DOC_NODE_MAX}{k,c:nat | c + k <= DOC_NODE_MAX} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    n: int(n),
    resync: &Buf >> _,
    min_st: int,
    cur: int,
    count: int(c)
):<1> [r:nat | r <= c + k] int(r) =
    if left = 0 then
        count
    else
        case+ node_ix(n, cur) of
        | @{found = false, at = _} => count
        | @{found = true, at = ci} => let
                val st = doc_node_start_at(d, ci)
                val sub = doc_node_subend_at(d, ci)
                val next_cur = (if igt(sub, cur) then sub else ci + 1)
            in
                if ige(st, min_st) then let
                    val () = buf_push32(resync, st)
                    val () = buf_push32(resync, cur)
                in
                    collect_res_left(left - 1, d, n, resync, min_st, next_cur, count + 1)
                end else
                    collect_res_left(left - 1, d, n, resync, min_st, next_cur, count)
            end

fun collect_res{n,t:nat}(
    d: !DocOf(n, t),
    resync: &Buf >> _,
    min_st: int
):<1> [r:nat | r <= n] int(r) = let
    val n = doc_node_count(d)
in
    collect_res_left(n, d, n, resync, min_st, 0, 0)
end

(* Link node i (a negative or out-of-table index: no node, nothing to link) to
   its next sibling. *)
fun set_next_sib{n,t:nat}(d: !DocOf(n, t), i: NodeRef, sib: int):<!ntm,!wrt> void =
    case+ node_ix(doc_node_count(d), i) of
    | @{found = false, at = _} => ()
    | @{found = true, at = k} => doc_set_at(d, k, NF_NEXT_SIB, sib)

fun splice_head_link{n,t,h:nat}(
    d: !DocOf(n, t),
    p_top: NodeRef,
    head_end: int(h),
    first_new_top: int
):<!ntm,!wrt> void =
    if head_end > 0 then
        set_next_sib(d, p_top, first_new_top)
    else
        ()

(* matched_old is ~1 (no old node matched) or an old node index: one gate against the saved
   node count proves it below total, so the tail copy reads proven nodes; any other value
   copies no tail. *)
fun reparse_splice{tD1:nat | tD1 <= DOC_TEXT_MAX}{c,t,h:nat | 72 * t <= c; t <= DOC_NODE_MAX}(
    d: &DocText(tD1) >> DocText(tD1),
    old_b: !BufN(c),
    total: int(t),
    p_top: NodeRef,
    head_end: int(h),
    delta: EditDelta,
    matched_old: NodeRef
):<1> void = let
    val first_new_top = head_end
    val new_end = doc_nnodes(d)
    val last_new_top = find_last_top(d, head_end, new_end, ~1)
in
    case+ node_ix(total, matched_old) of
    | @{found = false, at = _} => splice_head_link(d, p_top, head_end, first_new_top)
    | @{found = true, at = mo} => let
            val new_tail_idx = doc_nnodes(d)
            val idxdelta = new_tail_idx - mo
            val () = copy_tail_nodes(d, old_b, total, mo, delta, idxdelta)
            val () = set_next_sib(d, last_new_top, new_tail_idx)
            val () = splice_head_link(d, p_top, head_end, first_new_top)
        in
        end
end

(* Re-parse from P0 against the saved old nodes (total t, capacity c proven). *)
(* p0 is a line start or a stored node start; one gate narrows it to a position in [0, t]. A
   negative one or one beyond the text is rejected visibly (PARSE_TEXT_RANGE), parses nothing
   and leaves the span 0. *)
fun parse_span_from{tD1,n:nat | tD1 <= DOC_TEXT_MAX; n <= DOC_NODE_MAX}(
    d: &DocText(tD1) >> DocText(tD1),
    p0: int,
    resync: &Buf >> _,
    nres: int(n),
    delta: EditDelta,
    minpos: int,
    stk: &Buf >> _,
    matched_old: &NodeRef >> _
):<1> [s:nat | s <= DOC_TEXT_MAX] int(s) = let
    prval () = doc_bounds(d)
    val tl = doc_text_len(d)
in
    case+ text_ix(tl + 1, p0) of
    | @{found = true, at = p0n} => let
            val q = parse_known_from(d, p0n, resync, nres, delta, minpos, stk, matched_old)
        in
            q - p0n
        end
    | @{found = false, at = _} => let
            val () = println!("event=parse status=failed reason=text_range from=", p0, " text=", tl)
            val () = doc_parse_reject(d, PARSE_TEXT_RANGE)
        in
            0
        end
end

fun reparse_saved_body
    {tD1:nat | tD1 <= DOC_TEXT_MAX}
    {c,t,n,h:nat | 72 * t <= c; h <= t; t <= DOC_NODE_MAX; n <= DOC_NODE_MAX}
    {a,w:nat | a + w <= tD1}
(
    d: &DocText(tD1) >> DocText(tD1),
    old_b: !BufN(c),
    total: int(t),
    resync: &Buf >> _,
    nres: int(n),
    at: int(a),
    newlen: int(w),
    delta: EditDelta,
    p_top: NodeRef,
    head_end: int(h),
    p0: I32
):<1> void = let
    val () = copy_head_nodes(d, old_b, total, 0, head_end)
    var stk = buf_make(64 * 20)
    var matched_old: NodeRef = ~1
    val span = parse_span_from(d, p0, resync, nres, delta, at + newlen, stk, matched_old)
    val () = reparse_splice(d, old_b, total, p_top, head_end, delta, matched_old)
    val () = doc_set_span(d, span)
    val () = doc_set_span_from(d, doc_stored_size("parse_from", p0))
    val () = parse_report(d)
in
    buf_free(stk)
end

(* The node c_top = k < n is the top-level node the edit falls in: the first k saved nodes are
   copied as they are, the rest is parsed again. *)
fun ast_reparse_do{tD1,n,k:nat | k < n; tD1 <= DOC_TEXT_MAX}{a,o,w:nat | a + w <= tD1; o <= SZ_MAX}(
    d: &DocOf(n, tD1) >> DocText(tD1),
    at: int(a),
    oldlen: int(o),
    newlen: int(w),
    delta: EditDelta,
    p_top: NodeRef,
    c_top: int(k),
    c_st: I32
):<1> void = let
    val at_line = doc_line_of(d, at)
    val at_ls = doc_line_start(d, at_line)
    val P0 = min(at_ls, c_st)
    var resync = buf_make(AST_REPARSE_DO_RESYNC_INITIAL_BYTES)
    val nres = collect_res(d, resync, at + oldlen)
    val total = doc_node_count(d)
    var old_b = buf_make(total * SAVED_AST_NODE_BYTES)
    val () = save_old_nodes_from(d, total, old_b, 0)
    val () = doc_clear_nodes(d)
    val () = buf_index_var(old_b)
    (* The saved-node table holds total nodes of 18 words: bufn_reserve proves
     72 * total <= capacity, then every saved field read is proven. *)
    val () = bufn_reserve(old_b, 72 * total)
    val () = reparse_saved_body(d, old_b, total, resync, nres, at, newlen, delta, p_top, c_top, P0)
    val () = buf_unindex_var(old_b)
    val () = buf_free(old_b)
    val () = buf_free(resync)
in
end

(* A text line followed by an underline is one block (a setext heading), so an
   edit in the line after a block can change that block: the parse starts one
   top-level node earlier. p_top/c_top are the node before and the node at the
   edit; they move back by one node when there is one. *)
fun step_back_top{n,t:nat}(d: !DocOf(n, t), p_top: &NodeRef >> _, c_top: &NodeRef >> _):<1> void =
    case+ node_ix(doc_node_count(d), p_top) of
    | @{found = false, at = _} => ()
    | @{found = true, at = pk} => let
            var pp: NodeRef = ~1
            var cc: NodeRef = ~1
            val () = find_top(d, doc_node_start_at(d, pk), pp, cc)
        in
            if ige(cc, 0) then
                (p_top := pp; c_top := cc)
            else
                ()
        end

(* The incremental reparse of a parsed Markdown document after the edit (at, oldlen, newlen) whose
   new bytes [at, at + newlen) lie in the text and whose removed byte count is a size. *)
fun reparse_edit{t:nat | t <= DOC_TEXT_MAX}{a,o,w:nat | a + w <= t; o <= SZ_MAX}(
    d: &DocText(t) >> DocText(t),
    at: int(a),
    oldlen: int(o),
    newlen: int(w)
):<1> void = let
    var p_top: NodeRef = ~1
    var c_top: NodeRef = ~1
    val () = find_top(d, at, p_top, c_top)
    val () =
        if ige(c_top, 0) then
            step_back_top(d, p_top, c_top)
        else
            ()
in
    case+ node_ix(doc_node_count(d), c_top) of
    | @{found = false, at = _} => ast_parse_all(d)
    | @{found = true, at = ck} => let
            val c_st = doc_node_start_at(d, ck)
        in
            ast_reparse_do(d, at, oldlen, newlen, newlen - oldlen, p_top, ck, c_st)
        end
end

(* The edit is parsed once against the text: the new bytes must lie in it and the removed byte
   count must be a size (at most SZ_MAX, the largest text). Any other edit (only an absurd caller
   sends one) is parsed in full: the whole parse is right for any edit, only incrementality is
   lost, so the document's nodes are the same. *)
fun reparse_checked{t:nat | t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    at: int,
    oldlen: int,
    newlen: int
):<1> void = let
    val tl = doc_text_len(d)
in
    case+ text_ix(tl + 1, at) of
    | @{found = false, at = _} => ast_parse_all(d)
    | @{found = true, at = a} =>
        case+ text_ix(tl - a + 1, newlen) of
        | @{found = false, at = _} => ast_parse_all(d)
        | @{found = true, at = w} =>
            case+ text_ix(SZ_MAX_VALUE + 1, oldlen) of
            | @{found = false, at = _} => ast_parse_all(d)
            | @{found = true, at = o} => reparse_edit(d, a, o, w)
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
        else let
            val old_total = doc_nnodes(d)
        in
            if ile(old_total, 0) then
                ast_parse_all(d)
            else
                reparse_checked(d, at, oldlen, newlen)
        end
#ifdef ANTHRACITE_PHASE_PROBE
#then
    val () = performance_mark_end(PERF_PHASE_AST_REPARSE, t0)
#endif
in
    ()
end
