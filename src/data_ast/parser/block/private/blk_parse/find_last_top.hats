(* The range [from_i, to_i) holds to_i - from_i nodes at most; an empty or inverted
   range has no node to visit and gives default_val. *)
fun find_last_top{n,t:nat}(d: !DocOf(n, t), from_i: int, to_i: int, default_val: int): int = let
    val span = airlock_int(isub(to_i, from_i))
in
    if span > 0 then
        find_last_top_left(span, d, doc_node_count(d), from_i, to_i, default_val)
    else
        default_val
end

(* left bounds the nodes still to visit (nnodes - cur); each step moves at
   least one node forward. *)
fun find_top_left{n,t:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    n: int(n),
    off: int,
    cur: int,
    prev: int,
    p_top: &int >> _,
    c_top: &int >> _
): void =
    if left = 0 then
        (p_top := prev; c_top := ~1)
    else (
        case+ node_ix(n, cur) of
        | @{found = false, at = _} => (p_top := prev; c_top := ~1)
        | @{found = true, at = ci} => let
                val st = doc_node_start_at(d, ci)
                val en = doc_node_end_at(d, ci)
                val sub = doc_node_subend_at(d, ci)
                val next_cur = (if igt(sub, cur) then sub else iadd(cur, 1))
            in
                if ige(off, st) andalso ile(off, en) then
                    (p_top := prev; c_top := cur)
                else if ilt(off, st) then
                    (p_top := prev; c_top := cur)
                else
                    find_top_left(left - 1, d, n, off, next_cur, cur, p_top, c_top)
            end
    )

fun find_top{n,t:nat}(d: !DocOf(n, t), off: int, p_top: &int >> _, c_top: &int >> _): void = let
    val n = doc_node_count(d)
in
    find_top_left(n, d, n, off, 0, ~1, p_top, c_top)
end

(* left bounds the nodes still to visit (nnodes - cur). *)
fun collect_res_left{n,t:nat}{k,c:nat} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    n: int(n),
    resync: &Buf >> _,
    min_st: int,
    cur: int,
    count: int(c)
): [r:nat] int(r) =
    if left = 0 then
        count
    else (
        case+ node_ix(n, cur) of
        | @{found = false, at = _} => count
        | @{found = true, at = ci} => let
                val st = doc_node_start_at(d, ci)
                val sub = doc_node_subend_at(d, ci)
                val next_cur = (if igt(sub, cur) then sub else iadd(cur, 1))
            in
                if ige(st, min_st) then let
                    val () = buf_push32(resync, st)
                    val () = buf_push32(resync, cur)
                in
                    collect_res_left(left - 1, d, n, resync, min_st, next_cur, count + 1)
                end else
                    collect_res_left(left - 1, d, n, resync, min_st, next_cur, count)
            end
    )

fun collect_res{n,t:nat}(d: !DocOf(n, t), resync: &Buf >> _, min_st: int): [r:nat] int(r) = let
    val n = doc_node_count(d)
in
    collect_res_left(n, d, n, resync, min_st, 0, 0)
end

(* Link node i (a negative or out-of-table index: no node, nothing to link) to
   its next sibling. *)
fun set_next_sib{n,t:nat}(d: !DocOf(n, t), i: int, sib: int): void =
    if ige(i, 0) then (
        case+ node_ix(doc_node_count(d), i) of
        | @{found = false, at = _} => ()
        | @{found = true, at = k} => doc_set_at(d, k, NF_NEXT_SIB, sib)
    ) else
        ()

fun splice_head_link{n,t:nat}(
    d: !DocOf(n, t),
    p_top: int,
    head_end: int,
    first_new_top: int
): void =
    if igt(head_end, 0) then
        set_next_sib(d, p_top, first_new_top)
    else
        ()

fun reparse_splice{tD1:nat}{c,t:nat | 64 * t <= c}(
    d: &DocText(tD1) >> DocText(tD1),
    old_b: !BufN(c),
    total: int(t),
    p_top: int,
    head_end: int,
    delta: int,
    matched_old: int
): void = let
    val first_new_top = head_end
    val new_end = doc_nnodes(d)
    val last_new_top = find_last_top(d, head_end, new_end, ~1)

    (* matched_old is ~1 (no old node matched) or an old node index read once here:
     the tests narrow it to 0 <= mo < total, so the tail copy reads proven nodes;
     any other value copies no tail. *)
    val mo = airlock_int(matched_old)
in
    if mo < 0 then
        splice_head_link(d, p_top, head_end, first_new_top)
    else if mo >= total then
        splice_head_link(d, p_top, head_end, first_new_top)
    else let
        val new_tail_idx = doc_nnodes(d)
        val idxdelta = isub(new_tail_idx, mo)
        val () = copy_tail_nodes(d, old_b, total, mo, delta, idxdelta)
        val () = set_next_sib(d, last_new_top, new_tail_idx)
        val () = splice_head_link(d, p_top, head_end, first_new_top)
    in
    end
end

(* Re-parse from P0 against the saved old nodes (total t, capacity c proven). *)
(* p0 is a line start or a stored node start; the test narrows it to a natural
   number. A negative one is rejected visibly (PARSE_TEXT_RANGE), parses nothing
   and leaves the span 0, like a start beyond the text. *)
fun parse_span_from{tD1,n:nat}(
    d: &DocText(tD1) >> DocText(tD1),
    p0: int,
    resync: &Buf >> _,
    nres: int(n),
    delta: int,
    minpos: int,
    stk: &Buf >> _,
    matched_old: &int >> _
): int = let
    val p0n = airlock_int(p0)
in
    if p0n >= 0 then let
        val q = blk_parse_until(d, p0n, resync, nres, delta, minpos, stk, matched_old)
    in
        isub(q, p0n)
    end else let
        val () = println!(
            "event=parse status=failed reason=text_range from=",
            p0,
            " text=",
            doc_text_len(d)
        )
        val () = doc_parse_reject(d, PARSE_TEXT_RANGE)
    in
        0
    end
end

fun reparse_saved_body{tD1:nat}{c,t,n:nat | 64 * t <= c}(
    d: &DocText(tD1) >> DocText(tD1),
    old_b: !BufN(c),
    total: int(t),
    resync: &Buf >> _,
    nres: int(n),
    at: int,
    newlen: int,
    delta: int,
    p_top: int,
    head_end: int,
    p0: int
): void = let
    val () = copy_head_nodes(d, old_b, total, 0, head_end)
    var stk = buf_make(imul(64, 20))
    var matched_old: int = ~1
    val span = parse_span_from(d, p0, resync, nres, delta, iadd(at, newlen), stk, matched_old)
    val () = reparse_splice(d, old_b, total, p_top, head_end, delta, matched_old)
    val () = doc_set_span(d, span)
    val () = doc_set_span_from(d, p0)
    val () = parse_report(d)
in
    buf_free(stk)
end

fun ast_reparse_do{tD1:nat}(
    d: &DocText(tD1) >> DocText(tD1),
    at: int,
    oldlen: int,
    newlen: int,
    delta: int,
    p_top: int,
    c_top: int,
    c_st: int
): void = let
    val at_line = doc_line_of(d, at)
    val at_ls = doc_line_start(d, at_line)
    val P0 = imin(at_ls, c_st)
    val head_end = c_top
    var resync = buf_make(AST_REPARSE_DO_RESYNC_INITIAL_BYTES)
    val nres = collect_res(d, resync, iadd(at, oldlen))
    val total = doc_node_count(d)
    var old_b = buf_make(imul(total, SAVED_AST_NODE_BYTES))
    val () = save_old_nodes_from(d, total, old_b, 0)
    val () = doc_clear_nodes(d)
    val () = buf_index_var(old_b)
    (* The saved-node table holds total nodes of 16 words: bufn_reserve proves
     64 * total <= capacity, then every saved field read is proven. *)
    val () = bufn_reserve(old_b, 64 * total)
    val () =
        reparse_saved_body(d, old_b, total, resync, nres, at, newlen, delta, p_top, head_end, P0)
    val () = buf_unindex_var(old_b)
    val () = buf_free(old_b)
    val () = buf_free(resync)
in
end

(* A text line followed by an underline is one block (a setext heading), so an
   edit in the line after a block can change that block: the parse starts one
   top-level node earlier. p_top/c_top are the node before and the node at the
   edit; they move back by one node when there is one. *)
fun step_back_top{n,t:nat}(d: !DocOf(n, t), p_top: &int >> _, c_top: &int >> _): void =
    case+ node_ix(doc_node_count(d), p_top) of
    | @{found = false, at = _} => ()
    | @{found = true, at = pk} => let
            var pp: int = ~1
            var cc: int = ~1
            val () = find_top(d, doc_node_start_at(d, pk), pp, cc)
        in
            if ige(cc, 0) then
                (p_top := pp; c_top := cc)
            else
                ()
        end

implement ast_reparse_v2(clock, d, at, oldlen, newlen) = let
    val t0 = performance_mark(clock)
    val is_md = doc_is_md(d)
    val () =
        if is_off(is_md) then
            (doc_clear_nodes(d); doc_set_span(d, 0))
        else let
            val old_total = doc_nnodes(d)
        in
            if ile(old_total, 0) then
                ast_parse_all(d)
            else let
                var p_top: int = ~1
                var c_top: int = ~1
                val () = find_top(d, at, p_top, c_top)
                val () =
                    if ige(c_top, 0) then
                        step_back_top(d, p_top, c_top)
                    else
                        ()
            in
                if ilt(c_top, 0) then
                    ast_parse_all(d)
                else (
                    case+ node_ix(doc_node_count(d), c_top) of
                    | @{found = false, at = _} => ast_parse_all(d)
                    | @{found = true, at = ck} => let
                            val c_st = doc_node_start_at(d, ck)
                        in
                            ast_reparse_do(
                                d,
                                at,
                                oldlen,
                                newlen,
                                isub(newlen, oldlen),
                                p_top,
                                c_top,
                                c_st
                            )
                        end
                )
            end
        end
in
    performance_mark_end(clock, PERF_PHASE_AST_REPARSE, t0)
end
