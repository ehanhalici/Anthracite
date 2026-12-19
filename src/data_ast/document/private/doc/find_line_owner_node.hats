(* Nodes are visited in order from cursor: i walks toward n, so n - i is the
   metric. The cursor ends at the first node that was not consumed. lcur is the line of the
   last visited node start (a forward line cursor, doc_line_from). *)
fun find_line_owner_node_scan{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    line: int,
    cursor: &int >> _,
    lcur: &int >> _,
    i: int(i),
    nn: int(n),
    best_i: int,
    best_r: int
):<1> int =
    if i >= nn then let
        val () = cursor := i
    in
        best_i
    end else let
        val () = performance_note(PERF_FOLD_NODE_VISITS, 1)
        val st = doc_node_start_at(d, i)
        val l = doc_line_from(d, lcur, st)
        val () = lcur := l
    in
        if igt(l, line) then let
            val () = cursor := i
        in
            best_i
        end else let
            val rank =
                if ieq(l, line) then
                    node_block_rank(doc_node_kind_at(d, i))
                else
                    0
            val better = igt(rank, best_r)
        in
            find_line_owner_node_scan(
                d,
                line,
                cursor,
                lcur,
                i + 1,
                nn,
                if better then i else best_i,
                if better then rank else best_r
            )
        end
    end

fun find_line_owner_node{n,t:nat}(
    d: !DocOf(n, t),
    line: int,
    cursor: &int >> _,
    lcur: &int >> _,
    nn: int(n),
    best_i: int,
    best_r: int
):<1> int = let
    prval () = doc_bounds(d)
    val [i:int] i = airlock_int(cursor)
in
    if i < 0 then
        best_i
    else if i <= nn then
        find_line_owner_node_scan(d, line, cursor, lcur, i, nn, best_i, best_r)
    else
        best_i
end

fun stamp_one_region_node{n,t:nat}(d: !DocOf(n, t), off: int, ni: int, nn: int(n)):<1> void =
    case+ node_ix(nn, ni) of
    | @{found = false, at = _} => ()
    | @{found = true, at = k} => let
            val fl = doc_node_flags_at(d, k)
            val new_fl = (
                if ieq(iand(fl, FL_FOLDABLE), 0) then
                    lor_int(fl, FL_FOLDABLE)
                else
                    fl
            )
            val () = node_put_at(d, k, 15, new_fl)
            val coll = (if fold_has(d, off) then 1 else 0): int
        in
            node_put_at(d, k, 4, coll)
        end

(* The region rows [nr - k, nr) are left: k, the rows left, is the measure, and the row index
   nr - k is a natural below nr. *)
fun stamp_regions{n,t:nat}{k,nr:nat | k <= nr} .<k>. (
    d: !DocOf(n, t),
    k: int(k),
    nreg: int(nr),
    nn: int(n),
    cursor: &int >> _,
    lcur: &int >> _,
    last_line: int,
    last_node: int
):<1> void =
    if k > 0 then (
        case+ doc_region_row(d, arith_sub(nreg, k)) of
        | ~Some_vt(row) => let
                val owner = row.owner
                val node =
                    if ieq(owner, last_line) then
                        last_node
                    else
                        find_line_owner_node(d, owner, cursor, lcur, nn, ~1, 0)
                val () = stamp_one_region_node(d, row.offset, node, nn)
            in
                stamp_regions(d, arith_sub(k, 1), nreg, nn, cursor, lcur, owner, node)
            end
        | ~None_vt() => ()
    ) else
        ()

fun sync_one_node_hidden{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    line: int
):<1> void = let
    val hid = doc_is_line_hidden(d, line)
in
    if ieq(hid, 1) then let
        val () = doc_node_set_hidden_at(d, i, On)
        val () = doc_layout_store_node_extent(d, i, llint_of_int(0))
    in
    end else
        doc_node_set_hidden_at(d, i, Off)
end

(* line: the line of the previous node start (a forward cursor, doc_line_from). *)
fun sync_nodes_hidden_left{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    i: int(i),
    nn: int(n),
    line: int
):<1> void =
    if i >= nn then
        ()
    else let
        val here = doc_line_from(d, line, doc_node_start_at(d, i))
        val () = sync_one_node_hidden(d, i, here)
    in
        sync_nodes_hidden_left(d, i + 1, nn, here)
    end

(* The sizes the fold build rejected, one line each, in the order it met them. *)
fun fold_rejections_report{k:nat} .<k>. (r: FoldRejectionsOf(k)):<1> void =
    case+ r of
    | ~FoldReasonsEnd() => ()
    | ~FoldReasonsMore(reason, value, rest) => let
            val () = table_rejected(
                fold_reason_event(reason),
                fold_reason_name(reason),
                fold_reason_key(reason),
                value
            )
        in
            fold_rejections_report(rest)
        end

implement doc_compute_foldability(d) = let
    val () = performance_note(PERF_FOLD_PREPARES, 1)
    var r = doc_take_regions(d)
    var h = doc_take_hidden(d)
    val @{count = nreg, rejected = rejected} = fold_region_build(d, r)
    val () = fold_rejections_report(rejected)
    val () = fold_regions_compute_hidden(d, r, h)
    val () = doc_put_regions(d, r)
    val () = doc_put_hidden(d, h)
    val nn = doc_node_count(d)
    var cursor: int = 0
    var lcur: int = 0
    val () = clear_flags_left(d, nn, 0)
    val () = stamp_regions(d, nreg, nreg, nn, cursor, lcur, ~1, ~1)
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
    line: int
):<1> void = let
    val hid = doc_is_line_hidden(d, line)
in
    if ieq(hid, 1) then let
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
    line: int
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
    from: int,
    upto: int,
    line: int
):<1> void =
    if i >= nn then
        ()
    else let
        val st = doc_node_start_at(d, i)
    in
        if ige(st, upto) then
            ()
        else if ilt(st, from) then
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

implement doc_layout_line_hidden(d, start, stop, node_count) = let
    val line = doc_line_of(d, start)
in
    doc_is_line_hidden(d, line)
end
