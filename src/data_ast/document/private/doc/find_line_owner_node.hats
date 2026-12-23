(* How well a node owns its line: 0 for one that never does. *)
typedef BlockRank = [r:nat | r <= 4] int(r)

(* The node that owns the line, or best when no node from the cursor on ranks above best_r. Nodes
   are visited in order from the cursor: i walks toward n, so n - i is the
   metric. The cursor ends at the first node that was not consumed. lcur is the line of the
   last visited node start (a forward line cursor, doc_line_from). *)
fun find_line_owner_node{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    line: Sz,
    cursor: &natLte(n) >> [e:nat | i <= e; e <= n] int(e),
    lcur: &DocLine >> _,
    i: int(i),
    nn: int(n),
    best: NodeRefOf(n),
    best_r: BlockRank
):<1> NodeRefOf(n) =
    if i >= nn then let
        val () = cursor := i
    in
        best
    end else let
        val l = doc_line_from(d, lcur, doc_node_start_at(d, i))
        val () = lcur := l
    in
        if l > line then let
            val () = cursor := i
        in
            best
        end else if l < line then
            find_line_owner_node(d, line, cursor, lcur, i + 1, nn, best, best_r)
        else let
            val rank = node_block_rank(doc_node_kind_at(d, i))
        in
            if rank > best_r then
                find_line_owner_node(d, line, cursor, lcur, i + 1, nn, i, rank)
            else
                find_line_owner_node(d, line, cursor, lcur, i + 1, nn, best, best_r)
        end
    end

(* The node (none: no node owns the line) is foldable, and folded when its offset is. *)
fun stamp_one_region_node{n,t:nat}(d: !DocOf(n, t), off: DocPos, node: NodeRefOf(n)):<1> void =
    if node >= 0 then let
        val folded = fold_has(d, off)
        var row = node_get(d, node)
        val () = row.foldable := 1
        val () = row.collapsed := (if folded then 1 else 0)
    in
        node_set(d, node, row)
    end else
        ()

(* The nodes a search for a line's owner visited: those the cursor passed, and the one it stopped
   at. *)
fn owner_visits{n,a,b:nat | a <= b; b <= n; n <= DOC_NODE_MAX}(
    from: int(a),
    stop: int(b),
    nn: int(n)
):<> [v:nat | v <= b - a + 1] int(v) = if stop < nn then stop - from + 1 else stop - from

(* The regions [i, nr) stamp their nodes; regions of one line share its node. The result is the
   nodes visited for them. *)
fun stamp_regions
    {n,t:nat | n <= DOC_NODE_MAX}
    {i,nr:nat | i <= nr; nr <= FR_RECORDS_MAX}
    {c,v:nat | c <= n; v <= c + i}
    .<nr-i>.
(
    d: !DocOf(n, t),
    regions: !FoldTableOf(nr),
    nreg: int(nr),
    i: int(i),
    nn: int(n),
    from: int(c),
    lcur: &DocLine >> _,
    last_line: [l:int | ~1 <= l; l <= SZ_MAX] int(l),
    last_node: NodeRefOf(n),
    visits: int(v)
):<1> [r:nat] int(r) =
    if i < nreg then let
        val row = fold_region_at(regions, i)
    in
        if row.owner = last_line then let
            val () = stamp_one_region_node(d, row.offset, last_node)
        in
            stamp_regions(d, regions, nreg, i + 1, nn, from, lcur, last_line, last_node, visits)
        end else let
            var cursor: natLte(n) = from
            val node = find_line_owner_node(d, row.owner, cursor, lcur, from, nn, ~1, 0)
            val seen = owner_visits(from, cursor, nn)
            val () = stamp_one_region_node(d, row.offset, node)
        in
            stamp_regions(d, regions, nreg, i + 1, nn, cursor, lcur, row.owner, node, visits + seen)
        end
    end else
        visits

(* The height of a block of lines is the layout's, on a folded line too (stamp_height): it is left as
   it is, since the layout after an edit does not come back to the nodes above it. *)
fun sync_one_node_hidden{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    line: DocLine
):<1> void = let
    val hid = doc_is_line_hidden(d, line)
in
    if hid = 1 then let
        val () = doc_node_set_hidden_at(d, i, On)
    in
        if has_own_height(doc_node_kind_at(d, i)) then
            doc_layout_store_node_extent(d, i, llint_of_int(0))
        else
            ()
    end else
        doc_node_set_hidden_at(d, i, Off)
end

(* line: the line of the previous node start (a forward cursor, doc_line_from). *)
fun sync_nodes_hidden_left{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    i: int(i),
    nn: int(n),
    line: DocLine
):<1> void =
    if i >= nn then
        ()
    else let
        val here = doc_line_from(d, line, doc_node_start_at(d, i))
        val () = sync_one_node_hidden(d, i, here)
    in
        sync_nodes_hidden_left(d, i + 1, nn, here)
    end

(* The sizes the fold build rejected, one report each, in the order it met them. *)
fun fold_rejections_report{n,t,k:nat} .<k>. (d: !DocOf(n, t), r: FoldRejectionsOf(k)):<1> void =
    case+ r of
    | ~FoldReasonsEnd() => ()
    | ~FoldReasonsMore(reason, value, rest) => let
            val event = fold_reason_event(reason)
            val name = fold_reason_name(reason)
            val key = fold_reason_key(reason)
            val () = doc_report(d, ReportTableRejected(event, name, key, value))
        in
            fold_rejections_report(d, rest)
        end

implement doc_compute_foldability{n,t}(d) = let
    val () = doc_count(d, CountFoldPrepares())
    var r = doc_take_regions(d)
    var h = doc_take_hidden(d)
    val () = fold_rejections_report(d, fold_region_build(d, r))
    val () = fold_regions_compute_hidden(d, r, h)
    val () = doc_put_hidden(d, h)
    val nn = doc_node_count(d)
    var lcur: DocLine = 0
    val () = clear_folds_left(d, nn, 0)
    val nreg = fold_region_count(r)
    val visits = stamp_regions(d, r, nreg, 0, nn, 0, lcur, ~1, ~1, 0)
    val () = doc_count_amount(d, AmountFoldNodeVisits(), visits)
    val () = doc_put_regions(d, r)
    val () = sync_nodes_hidden_left(d, 0, nn, 0)
in
    d_fold_stamp(d)
end

fun fold_apply{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void = doc_compute_foldability(d)

(* A block keeps its stored height (math at least its minimum); a text node is its lines times
   the line height, a document coordinate (at most t + 1 lines, docpx_rows). *)
fun node_height{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), lh: PxSumNat):<1> DocPx = let
    val k = doc_node_kind_at(d, i)
    prval () = doc_bounds(d)
    val lines = count_nl(d, doc_node_start_at(d, i), doc_node_end_at(d, i))
in
    if is_on(doc_node_hidden_at(d, i)) then
        llint_of_int(0)
    else if is_kind(k, KMathb) then let
        val m = llint_of_int(doc_math_block_height(lh))
        val a = doc_node_extent_at(d, i)
    in
        if a > m then a else m
    end else if is_kind(k, KEmbed) then let
        val a = doc_node_extent_at(d, i)
    in
        if a > llint_of_int(8) then a else llint_of_int(0)
    end else if is_inline(k) then
        llint_of_int(0)
    else if is_kind(k, KHr) then
        llint_of_int(12)
    else if is_kind(k, KImage) then let
        val a = doc_node_extent_at(d, i)
    in
        if a > llint_of_int(8) then
            a
        else
            llint_of_int(96)
    end else
        docpx_rows(lines, lh)
end

fun apply_one_node_vis{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    lh: PxSumNat,
    line: DocLine
):<1> void = let
    val hid = doc_is_line_hidden(d, line)
in
    if hid = 1 then let
        val () = doc_node_set_hidden_at(d, i, On)
        val () = doc_layout_store_node_extent(d, i, llint_of_int(0))
    in
    end else let
        val () = doc_node_set_hidden_at(d, i, Off)
        val h = node_height(d, i, lh)
        val () = doc_layout_store_node_extent(d, i, h)
    in
    end
end

(* line: the line of the previous node start (a forward cursor, doc_line_from). *)
fun apply_nodes_vis_left{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    i: int(i),
    nn: int(n),
    lh: PxSumNat,
    line: DocLine
):<1> void =
    if i >= nn then
        ()
    else let
        val here = doc_line_from(d, line, doc_node_start_at(d, i))
        val () = apply_one_node_vis(d, i, lh, here)
    in
        apply_nodes_vis_left(d, i + 1, nn, lh, here)
    end

implement doc_layout_ast_prepare(d, line_height) = let
    val () =
        if d_fold_current(d) then
            ()
        else
            doc_compute_foldability(d)
    val nodes = doc_node_count(d)
in
    apply_nodes_vis_left(d, 0, nodes, line_height, 0)
end

(* Nodes from i on that start before `upto`; those starting before `from` are skipped. *)
fun apply_nodes_vis_in{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    i: int(i),
    nn: int(n),
    lh: PxSumNat,
    from: DocPos,
    upto: DocPos,
    line: DocLine
):<1> void =
    if i >= nn then
        ()
    else let
        val st = doc_node_start_at(d, i)
    in
        if st >= upto then
            ()
        else if st < from then
            apply_nodes_vis_in(d, i + 1, nn, lh, from, upto, line)
        else let
            val here = doc_line_from(d, line, st)
            val () = apply_one_node_vis(d, i, lh, here)
        in
            apply_nodes_vis_in(d, i + 1, nn, lh, from, upto, here)
        end
    end

implement doc_layout_ast_prepare_lines(d, line_height, first, last) = let
    val () =
        if d_fold_current(d) then
            ()
        else
            doc_compute_foldability(d)
    val from = doc_line_start(d, first)
    val upto =
        if arith_add(last, 1) < doc_nlines(d) then
            doc_line_start(d, arith_add(last, 1))
        else
            doc_text_len(d)
in
    apply_nodes_vis_in(d, 0, doc_node_count(d), line_height, from, upto, first)
end
