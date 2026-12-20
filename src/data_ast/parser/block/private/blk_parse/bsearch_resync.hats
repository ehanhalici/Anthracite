(* 16 node fields (NF_ constants), then the high words of the height and the y: those two are
   document coordinates (docpx_split), their low words sit in the NF_HEIGHT and NF_Y slots. *)
macdef SAVED_AST_NODE_WORDS = NF_FLAGS + 3
macdef SAVED_HEIGHT_HIGH = NF_FLAGS + 1
macdef SAVED_Y_HIGH = NF_FLAGS + 2
macdef SAVED_AST_NODE_BYTES = SAVED_AST_NODE_WORDS * WORD32_BYTES

fun bsearch_resync{c,n:pos | 8 * n <= c; c <= SZ_MAX}(
    resync: !BufN(c),
    nres: int(n),
    target: int
):<1> NodeRef = bsearch_resync_range(resync, nres, target, 0, nres - 1)

(* The old position of cur is cur - delta: cur is a text position and delta an edit's length
   change, both within a size, so the difference fits. *)
fun check_resync_hit{c,n:nat | 8 * n <= c; c <= SZ_MAX}{cu:nat | cu <= DOC_TEXT_MAX}(
    resync: !BufN(c),
    nres: int(n),
    cur: int(cu),
    minpos: int,
    delta: EditDelta
):<1> NodeRef =
    if nres <= 0 then
        ~1
    else if ige(cur, minpos) then
        bsearch_resync(resync, nres, cur - delta)
    else
        ~1

(* One line per step; the dispatch returns the start of the next line with the
   proof cur < q <= t (blk_end), so t - cur falls and no run-time progress
   check remains. A parse that failed (node limit) ends the loop at the line it
   stopped on; the reason is in doc_parse_status. *)
fun parse_lines_at
    {t:nat | t <= DOC_TEXT_MAX}
    {c,n:nat | 8 * n <= c; c <= SZ_MAX}
    {cur:nat | cur <= t}
    .<t-cur>.
(
    d: &DocText(t) >> DocText(t),
    tl: int(t),
    cur: int(cur),
    stk: &Buf >> _,
    resync: !BufN(c),
    nres: int(n),
    delta: EditDelta,
    minpos: int,
    matched_old: &NodeRef >> _
):<1> [q:nat | cur <= q; q <= t] int(q) =
    if cur >= tl then
        cur
    else if ine(doc_parse_status(d), PARSE_OK) then
        cur
    else let
        val le = line_end_at(d, cur, cur, tl)
        val nxt = line_next_lt(d, cur, tl)
        var cols: int = 0
        val p = indent_cols(d, cur, le, cols)
    in
        if p < le then let
            val b = doc_byte_at(d, p)
            val hit = check_resync_hit(resync, nres, cur, minpos, delta)
        in
            if ige(hit, 0) then
                (matched_old := hit; cur)
            else let
                val np = dispatch_line(d, stk, cur, le, nxt, tl, p, b)
            in
                parse_lines_at(d, tl, np, stk, resync, nres, delta, minpos, matched_old)
            end
        end else
            parse_lines_at(d, tl, nxt, stk, resync, nres, delta, minpos, matched_old)
    end

(* The resync table (nres entries of 8 bytes) is grown to hold them with
   bufn_reserve, which proves 8*count <= capacity; the search then reads proven
   words. The start position is already known to lie in [0, t]. *)
fun parse_known_from{t,f,n:nat | f <= t; n <= DOC_NODE_MAX}(
    d: &DocText(t) >> DocText(t),
    from: int(f),
    resync: &Buf >> _,
    nres: int(n),
    delta: EditDelta,
    minpos: int,
    stk: &Buf >> _,
    matched_old: &NodeRef >> _
):<1> [q:nat | f <= q; q <= t] int(q) = let
    val tl = doc_text_len(d)
    val () = buf_index_var(resync)
    val () = bufn_reserve(resync, 8 * nres)
    val r = parse_lines_at(d, tl, from, stk, resync, nres, delta, minpos, matched_old)
    val () = buf_unindex_var(resync)
in
    r
end

(* The start position comes from outside (an edit offset, a stored node start): it
   is a natural number (its caller parsed it) and is compared once with the text length; a position past it stops the
   parse with the recorded reason PARSE_TEXT_RANGE (no clamp), and the caller
   gets the position back unchanged. *)
implement blk_parse_until{t,f,n}(d, from, resync, nres, delta, minpos, stk, matched_old) = let
    val tl = doc_text_len(d)
in
    if from <= tl then
        parse_known_from(d, from, resync, nres, delta, minpos, stk, matched_old)
    else let
        val () = println!("event=parse status=failed reason=text_range from=", from, " text=", tl)
        val () = doc_parse_reject(d, PARSE_TEXT_RANGE)
    in
        from
    end
end

(* A parse that stopped early keeps the text intact and the nodes built so far;
   the reason is in the document (doc_parse_status) and in the log. *)
fun parse_report{n,t:nat}(d: !DocOf(n, t)):<1> void = let
    val status = doc_parse_status(d)
in
    if ieq(status, PARSE_OK) then
        ()
    else if ieq(status, PARSE_NODE_LIMIT) then
        println!("event=parse status=failed reason=node_limit")
    else if ieq(status, PARSE_TEXT_RANGE) then
        println!("event=parse status=failed reason=text_range")
    else
        println!("event=parse status=failed reason=node_index")
end

implement ast_parse_all(d) = let
    val () = performance_note(PERF_AST_PARSES, 1)
    val is_md = doc_is_md(d)
in
    if is_off(is_md) then
        (doc_clear_nodes(d); doc_set_span(d, 0))
    else let
        val () = doc_clear_nodes(d)
        var stk = buf_make(64 * 20)
        var res = buf_make(AST_PARSE_ALL_RES_INITIAL_BYTES)
        var matched_old: NodeRef = ~1
        (* A whole parse reads to the end of the text or stops on a reason in doc_parse_status. *)
        val _ = blk_parse_until(d, 0, res, 0, 0, 0, stk, matched_old)
        val () = buf_free(res)
        val () = buf_free(stk)
        val span_len = doc_text_len(d)
        val () = doc_set_span(d, span_len)
    in
        parse_report(d)
    end
end

fn docpx_high(v: DocPx):<> int = let
    val @(high, _) = docpx_split(v)
in
    high
end

fn docpx_low(v: DocPx):<> int = let
    val @(_, low) = docpx_split(v)
in
    low
end

(* Append one word: the table grows to hold len + 4 bytes (bufn_reserve proves
   it) and the word index len / 4 is then proven against the capacity. *)
fun buf_push32(b: &Buf >> _, v: int):<1> void = let
    val () = buf_index_var(b)
    val len = bufn_len(b)
    val () = bufn_reserve(b, len + 4)
    val () = bufn_set32(b, len / 4, v)
    val () = bufn_set_len(b, len + 4)
in
    buf_unindex_var(b)
end

fun save_node_flds1{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), dst: &Buf >> _, i: int(i)):<1> void =
    (
        buf_push32(dst, kind_code(doc_node_kind_at(d, i)));
        buf_push32(dst, doc_node_start_at(d, i));
        buf_push32(dst, doc_node_end_at(d, i));
        buf_push32(dst, doc_node_depth_at(d, i));
        buf_push32(dst, toggle_int(doc_node_collapsed_at(d, i)));
        buf_push32(dst, docpx_low(doc_node_extent_at(d, i)));
        buf_push32(dst, doc_node_parent_at(d, i));
        buf_push32(dst, doc_node_next_sib_at(d, i))
    )

fun save_node_flds2{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), dst: &Buf >> _, i: int(i)):<1> void =
    (
        buf_push32(dst, doc_node_first_child_at(d, i));
        buf_push32(dst, toggle_int(doc_node_hidden_at(d, i)));
        buf_push32(dst, doc_node_aux_at(d, i));
        buf_push32(dst, doc_node_cstart_at(d, i));
        buf_push32(dst, doc_node_cend_at(d, i));
        buf_push32(dst, docpx_low(doc_node_top_at(d, i)));
        buf_push32(dst, doc_node_subend_at(d, i));
        buf_push32(dst, doc_node_flags_at(d, i))
    )

fun save_node_flds3{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), dst: &Buf >> _, i: int(i)):<1> void =
    (
        buf_push32(dst, docpx_high(doc_node_extent_at(d, i)));
        buf_push32(dst, docpx_high(doc_node_top_at(d, i)))
    )

(* Saves nodes i..n-1: the node count n is the static bound. *)
fun save_old_nodes_from{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    dst: &Buf >> _,
    i: int(i)
):<1> void =
    if i >= n then
        ()
    else let
        val () = save_node_flds1(d, dst, i)
        val () = save_node_flds2(d, dst, i)
        val () = save_node_flds3(d, dst, i)
    in
        save_old_nodes_from(d, n, dst, i + 1)
    end

(* Saved node i of t: 18 words (SAVED_AST_NODE_WORDS = NF_FLAGS + 3) at word
   18*i. The capacity c holds all t nodes (72*t <= c), proven where the
   saved table is opened (ast_reparse_do, bufn_reserve); every field read is then proven. *)
fn saved_word{c,t:nat | 72 * t <= c; t <= DOC_NODE_MAX}{i:nat | i < t}{f:nat | f < 18}(
    old_b: !BufN(c),
    total: int(t),
    i: int(i),
    field: int(f)
):<> I32 = bufn_get32(old_b, 18 * i + field)

(* The change of a node index by a splice: a new index minus an old one, both node indexes. *)
typedef IdxDelta = [d:int | ~DOC_NODE_MAX <= d; d <= DOC_NODE_MAX] int(d)

(* A saved link or position that is not negative, moved by a delta: the stored word is read as a size
   (one outside the sizes is rejected visibly and read as 0); a negative word has no target and stays. *)
fun shifted_word(what: string, word: I32, delta: EditDelta, keep: I32):<1> I32 =
    if word >= 0 then
        arith_add(doc_stored_size(what, word), delta)
    else
        keep

fun shifted_link(what: string, word: I32, idxdelta: IdxDelta, keep: I32):<1> I32 =
    if word >= 0 then
        arith_add(doc_stored_size(what, word), idxdelta)
    else
        keep

fun set_node_extra1
    {nD1,tD1:nat}
    {c,t:nat | 72 * t <= c; t <= DOC_NODE_MAX}
    {i:nat | i < t}
    {k:nat | k < nD1}
(
    d: !DocOf(nD1, tD1),
    old_b: !BufN(c),
    total: int(t),
    i: int(i),
    new_i: int(k),
    idxdelta: IdxDelta
):<1> void = let
    val dep = saved_word(old_b, total, i, NF_DEPTH)
    val col = saved_word(old_b, total, i, NF_COLLAPSED)
    val h = layout_docpx_of_words(
        "saved_node_height",
        saved_word(old_b, total, i, SAVED_HEIGHT_HIGH),
        saved_word(old_b, total, i, NF_HEIGHT)
    )
    val sib0 = saved_word(old_b, total, i, NF_NEXT_SIB)
    val sib = shifted_link("saved_next_sib", sib0, idxdelta, ~1)
    val fc0 = saved_word(old_b, total, i, NF_FIRST_CHILD)
    val fc = shifted_link("saved_first_child", fc0, idxdelta, ~1)
in
    doc_set_at(d, new_i, NF_DEPTH, dep);
    doc_set_at(d, new_i, NF_COLLAPSED, col);
    doc_layout_store_node_extent(d, new_i, h);
    doc_set_at(d, new_i, NF_NEXT_SIB, sib);
    doc_set_at(d, new_i, NF_FIRST_CHILD, fc)
end

fun set_node_extra2
    {nD1,tD1:nat}
    {c,t:nat | 72 * t <= c; t <= DOC_NODE_MAX}
    {i:nat | i < t}
    {k:nat | k < nD1}
(
    d: !DocOf(nD1, tD1),
    old_b: !BufN(c),
    total: int(t),
    i: int(i),
    new_i: int(k),
    delta: EditDelta,
    idxdelta: IdxDelta
):<1> void = let
    val hid = saved_word(old_b, total, i, NF_HIDDEN)
    val cs0 = saved_word(old_b, total, i, NF_CSTART)
    val cs = shifted_word("saved_cstart", cs0, delta, cs0)
    val ce0 = saved_word(old_b, total, i, NF_CEND)
    val ce = shifted_word("saved_cend", ce0, delta, ce0)
    val y = layout_docpx_of_words(
        "saved_node_y",
        saved_word(old_b, total, i, SAVED_Y_HIGH),
        saved_word(old_b, total, i, NF_Y)
    )
    val sub0 = saved_word(old_b, total, i, NF_SUBEND)
    val sub = shifted_link("saved_subend", sub0, idxdelta, sub0)
in
    doc_set_at(d, new_i, NF_HIDDEN, hid);
    doc_set_at(d, new_i, NF_CSTART, cs);
    doc_set_at(d, new_i, NF_CEND, ce);
    doc_layout_store_node_top(d, new_i, y);
    doc_set_at(d, new_i, NF_SUBEND, sub)
end

(* doc_node_add links a node with prev_sib=-1 as its parent's first child.
   Copied records already carry complete sibling links: restore the parent's
   saved first-child link rather than letting each copied sibling replace it.
   The parent index comes from saved data: one gate (node_ix) against the saved count. *)
fun restore_copied_parent{nD1,tD1:nat}{c,t:nat | 72 * t <= c; t <= DOC_NODE_MAX}(
    d: !DocOf(nD1, tD1),
    old_b: !BufN(c),
    total: int(t),
    parent: NodeRef,
    idxdelta: IdxDelta
):<1> void =
    case+ node_ix(total, parent) of
    | @{found = false, at = _} => ()
    | @{found = true, at = i} => let
            val first = saved_word(old_b, total, i, NF_FIRST_CHILD)
            val shifted = shifted_link("saved_first_child", first, idxdelta, ~1)
            val n = doc_node_count(d)
        in
            case+ node_ix(n, arith_add(i, idxdelta)) of
            | @{found = false, at = _} => ()
            | @{found = true, at = k} => doc_set_at(d, k, NF_FIRST_CHILD, shifted)
        end

(* A saved node at its moved range: a range outside the positions is refused as doc_node_add
   refuses it (a start below 0, an end not after the start, an end past the text). *)
fun shifted_node_add{tD1:nat}(
    d: &DocText(tD1) >> DocText(tD1),
    k: NodeKind,
    st: I32,
    en: I32,
    par: I32,
    aux: int,
    flg: int
):<1> [r:int | r >= ~1] int(r) =
    if st < 0 then
        ~1
    else if st >= en then
        ~1
    else if en > SZ_MAX_VALUE then
        ~1
    else
        doc_node_add(d, k, st, en, node_ref_of(par), ~1, aux, flg)

(* A shifted parent word below ~1 names no node: the node was added as a root (no depth, no back
   link) and keeps that word as its stored parent. *)
fn keep_shifted_parent{n,t:nat}{k:nat | k < n}(d: !DocOf(n, t), k: int(k), par: I32):<1> void =
    if par < ~1 then
        doc_set_at(d, k, NF_PARENT, par)
    else
        ()

fun copy_one_node{tD1:nat}{c,t:nat | 72 * t <= c; t <= DOC_NODE_MAX}{i:nat | i < t}(
    d: &DocText(tD1) >> DocText(tD1),
    old_b: !BufN(c),
    total: int(t),
    i: int(i),
    delta: EditDelta,
    idxdelta: IdxDelta
):<1> void = let
    val k_code = saved_word(old_b, total, i, NF_KIND)
    val k = kind_of(k_code)
    val st = arith_add(doc_stored_size("saved_start", saved_word(old_b, total, i, NF_START)), delta)
    val en = arith_add(doc_stored_size("saved_end", saved_word(old_b, total, i, NF_END)), delta)
    val parent_word = saved_word(old_b, total, i, NF_PARENT)
    val par0 = node_ref_of(parent_word)
    val par = shifted_link("saved_parent", parent_word, idxdelta, ~1)
    val aux = saved_word(old_b, total, i, NF_AUX)
    val flg = saved_word(old_b, total, i, NF_FLAGS)
    val new_i = shifted_node_add(d, k, st, en, par, aux, flg)
in
    if ige(new_i, 0) then (
        restore_copied_parent(d, old_b, total, par0, idxdelta);
        case+ node_ix(doc_node_count(d), new_i) of
        | @{found = false, at = _} => ()
        | @{found = true, at = k} =>
            (
                keep_shifted_parent(d, k, par);
                set_node_extra1(d, old_b, total, i, k, idxdelta);
                set_node_extra2(d, old_b, total, i, k, delta, idxdelta)
            )
    ) else
        ()
end

fun copy_tail_nodes{tD1:nat}{c,t:nat | 72 * t <= c; t <= DOC_NODE_MAX}{i:nat | i <= t} .<t-i>. (
    d: &DocText(tD1) >> DocText(tD1),
    old_b: !BufN(c),
    total: int(t),
    cur: int(i),
    delta: EditDelta,
    idxdelta: IdxDelta
):<1> void =
    if cur >= total then
        ()
    else let
        val () = copy_one_node(d, old_b, total, cur, delta, idxdelta)
    in
        copy_tail_nodes(d, old_b, total, cur + 1, delta, idxdelta)
    end

(* The first n saved nodes, n <= t, are copied as they are. *)
fun copy_head_nodes
    {tD1:nat}
    {c,t,n:nat | 72 * t <= c; n <= t; t <= DOC_NODE_MAX}
    {i:nat | i <= n}
    .<n-i>.
(
    d: &DocText(tD1) >> DocText(tD1),
    old_b: !BufN(c),
    total: int(t),
    cur: int(i),
    n: int(n)
):<1> void =
    if cur >= n then
        ()
    else let
        val () = copy_one_node(d, old_b, total, cur, 0, 0)
    in
        copy_head_nodes(d, old_b, total, cur + 1, n)
    end

(* left bounds the nodes still to visit (to_i - cur); each step moves at least
   one node forward. A link outside the node table ends the walk. *)
fun find_last_top_left{n,t:nat | n <= DOC_NODE_MAX}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    n: int(n),
    cur: int,
    to_i: int,
    last: NodeRef
):<1> NodeRef =
    if left = 0 then
        last
    else if ige(cur, to_i) then
        last
    else
        case+ node_ix(n, cur) of
        | @{found = false, at = _} => last
        | @{found = true, at = ci} => let
                val sub = doc_node_subend_at(d, ci)
                val next_i = (if igt(sub, cur) then sub else ci + 1)
            in
                find_last_top_left(left - 1, d, n, next_i, to_i, ci)
            end
