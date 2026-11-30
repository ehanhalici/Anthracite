(* Nodes are visited in order from cursor: i walks toward n, so n - i is the
   metric. The cursor ends at the first node that was not consumed. lcur is the line of the
   last visited node start (a forward line cursor, doc_line_from). *)
fun find_line_owner_node_scan{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    line: int,
    cursor: &int >> _,
    lcur: &int >> _,
    i: int(i),
    nn: int(n),
    best_i: int,
    best_r: int
): int =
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
): int = let
    val [i:int] i = airlock_int(cursor)
in
    if i >= 0 then (
        if i <= nn then
            find_line_owner_node_scan(d, line, cursor, lcur, i, nn, best_i, best_r)
        else
            best_i
    ) else
        best_i
end

fun stamp_one_region_node{n,t:nat}(d: !DocOf(n, t), off: int, ni: int, nn: int(n)): void =
    case+ node_ix(nn, ni) of
    | @{found = false, at = _} => ()
    | @{found = true, at = k} => let
            val fl = doc_node_flags_at(d, k)
            val new_fl = (
                if ieq(iand(fl, FL_FOLDABLE), 0) then
                    iadd(fl, FL_FOLDABLE)
                else
                    fl
            )
            val () = node_put_at(d, k, 15, new_fl)
            val coll = (if fold_has(d, off) then 1 else 0): int
        in
            node_put_at(d, k, 4, coll)
        end

fun stamp_regions_with_fuel{n,t:nat}{remaining:nat} .<remaining>. (
    remaining: int(remaining),
    d: !DocOf(n, t),
    r: int,
    nn: int(n),
    cursor: &int >> _,
    lcur: &int >> _,
    last_line: int,
    last_node: int
): void =
    if remaining > 0 then (
        case+ doc_region_row(d, r) of
        | ~Some_vt(row) => let
                val owner = row.owner
                val node =
                    if ieq(owner, last_line) then
                        last_node
                    else
                        find_line_owner_node(d, owner, cursor, lcur, nn, ~1, 0)
                val () = stamp_one_region_node(d, row.offset, node, nn)
            in
                stamp_regions_with_fuel(remaining - 1, d, iadd(r, 1), nn, cursor, lcur, owner, node)
            end
        | ~None_vt() => ()
    ) else
        ()

fun sync_one_node_hidden{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), line: int): void = let
    val hid = doc_is_line_hidden(d, line)
in
    if ieq(hid, 1) then let
        val () = doc_node_set_hidden_at(d, i, On)
        val () = doc_node_set_height_at(d, i, 0)
    in
    end else
        doc_node_set_hidden_at(d, i, Off)
end

(* line: the line of the previous node start (a forward cursor, doc_line_from). *)
fun sync_nodes_hidden_left{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    i: int(i),
    nn: int(n),
    line: int
): void =
    if i >= nn then
        ()
    else let
        val here = doc_line_from(d, line, doc_node_start_at(d, i))
        val () = sync_one_node_hidden(d, i, here)
    in
        sync_nodes_hidden_left(d, i + 1, nn, here)
    end

implement doc_compute_foldability(d) = let
    val () = performance_note(PERF_FOLD_PREPARES, 1)
    var r = doc_take_regions(d)
    var h = doc_take_hidden(d)
    val nreg = fold_region_build(d, r)
    val () = fold_regions_compute_hidden(d, r, h)
    val () = doc_put_regions(d, r)
    val () = doc_put_hidden(d, h)
    val nn = doc_node_count(d)
    var cursor: int = 0
    var lcur: int = 0
    val () = clear_flags_left(d, nn, 0)
    val [nr:int] nr = airlock_int(nreg)
    val () =
        if nr >= 0 then
            stamp_regions_with_fuel(nr, d, 0, nn, cursor, lcur, ~1, ~1)
        else
            println!("event=fold_regions status=rejected reason=negative_count count=", nreg)
    val () = sync_nodes_hidden_left(d, 0, nn, 0)
in
    d_fold_stamp(d)
end

fun fold_apply{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): void = doc_compute_foldability(d)

fun node_height{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), lh: int): int = let
    val k = doc_node_kind_at(d, i)
    val lines = count_nl(d, doc_node_start_at(d, i), doc_node_end_at(d, i), 1)
in
    if is_on(doc_node_hidden_at(d, i)) then
        0
    else if is_kind(k, KMathb) then
        imax(doc_math_block_height(lh), doc_node_height_at(d, i))
    else if is_kind(k, KEmbed) then let
        val a = doc_node_height_at(d, i)
    in
        if igt(a, 8) then a else 0
    end else if is_inline(k) then
        0
    else if is_kind(k, KHr) then
        12
    else if is_kind(k, KImage) then let
        val a = doc_node_height_at(d, i)
    in
        if igt(a, 8) then a else 96
    end else
        imul(lines, lh)
end

fun apply_one_node_vis{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    lh: int,
    line: int
): void = let
    val hid = doc_is_line_hidden(d, line)
in
    if ieq(hid, 1) then let
        val () = doc_node_set_hidden_at(d, i, On)
        val () = doc_node_set_height_at(d, i, 0)
    in
    end else let
        val () = doc_node_set_hidden_at(d, i, Off)
        val h = node_height(d, i, lh)
        val () = doc_node_set_height_at(d, i, h)
    in
    end
end

(* line: the line of the previous node start (a forward cursor, doc_line_from). *)
fun apply_nodes_vis_left{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    i: int(i),
    nn: int(n),
    lh: int,
    line: int
): void =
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
fun apply_nodes_vis_in{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    i: int(i),
    nn: int(n),
    lh: int,
    from: int,
    upto: int,
    line: int
): void =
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
        if ilt(iadd(last, 1), doc_nlines(d)) then
            doc_line_start(d, iadd(last, 1))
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

(* The first node_count nodes are scanned; a count above the node table stops
   the scan before it starts (nothing is read outside the table). *)
fun widget_h_left{n,t:nat}{m:nat | m <= n}{i:nat | i <= m} .<m-i>. (
    d: !DocOf(n, t),
    st: int,
    en: int,
    i: int(i),
    m: int(m),
    acc: int
): int =
    if i >= m then
        acc
    else let
        val k = doc_node_kind_at(d, i)
        val ns = doc_node_start_at(d, i)
        val h = doc_node_height_at(d, i)
        val is_widget = is_kind(k, KImage) orelse is_kind(k, KEmbed) orelse is_kind(k, KMathb)
        val wh =
            if is_kind(k, KMathb) andalso ieq(h, 0) then
                24
            else
                h
        val use =
            if is_off(doc_node_hidden_at(d, i))
                andalso ige(ns, st)
                andalso ilt(ns, en)
                andalso is_widget
                andalso igt(wh, acc)
            then
                wh
            else
                acc
    in
        widget_h_left(d, st, en, i + 1, m, use)
    end

fun widget_h{n,t:nat}(d: !DocOf(n, t), st: int, en: int, count: int, acc: int): int = let
    val nn = doc_node_count(d)
    val [m:int] m = airlock_int(count)
in
    if m >= 0 then (
        if m <= nn then
            widget_h_left(d, st, en, 0, m, acc)
        else let
            val () = println!(
                "event=widget_height status=rejected reason=node_count_outside_table count=",
                count,
                " nodes=",
                nn
            )
        in
            acc
        end
    ) else let
        val () =
            println!("event=widget_height status=rejected reason=negative_node_count count=", count)
    in
        acc
    end
end

implement doc_layout_widget_height(d, start, stop, node_count) =
    stored_nat("widget_height", widget_h(d, start, stop, node_count, 0))

fun line_heading_extra(k: NodeKind, lh: int): int =
    if is_kind(k, KH1) then
        iadd(idiv(imul(lh, 3), 4), 24)
    else if is_kind(k, KH2) then
        iadd(idiv(lh, 2), 18)
    else if is_kind(k, KH3) then
        iadd(idiv(lh, 4), 14)
    else if is_kind(k, KH4) then
        12
    else if is_kind(k, KH5) then
        8
    else
        0

fun line_heading_pad_left{n,t:nat}{m:nat | m <= n}{i:nat | i <= m} .<m-i>. (
    d: !DocOf(n, t),
    st: int,
    en: int,
    i: int(i),
    m: int(m),
    lh: int,
    acc: int
): int =
    if i >= m then
        acc
    else let
        val k = doc_node_kind_at(d, i)
        val ns = doc_node_start_at(d, i)
        val ex =
            if ige(ns, st) andalso ilt(ns, en) then
                line_heading_extra(k, lh)
            else
                0
    in
        line_heading_pad_left(d, st, en, i + 1, m, lh, imax(acc, ex))
    end
