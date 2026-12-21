(* One more node, at index n. *)
fun node_push{n,t:nat | n < DOC_NODE_MAX}(
    d: &DocOf(n, t) >> DocOf(n + 1, t),
    row: NodeRec(n + 1)
):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = nodes_push(s.nodes, row)
        in
            fold@(d)
        end

(* The node that points at the new node k: the previous sibling's next link, or
   else the parent's first child. *)
fun node_link_back{n,t,k:nat}{pa,ps:int | ~1 <= pa; pa < n; ~1 <= ps; ps < n; k < n}(
    d: !DocOf(n, t),
    k: int(k),
    pa: int(pa),
    ps: int(ps)
):<!ntm,!wrt> void =
    if ps >= 0 then
        doc_node_set_next_sib_at(d, ps, k)
    else if pa >= 0 then let
        var row = node_get(d, pa)
        val () = row.first_child := k
    in
        node_set(d, pa, row)
    end else
        ()

(* clamp: a node's depth is its parent's plus one and a parent precedes its child, so a depth stays
   below the node count, which doc_node_add keeps under MAX_NODES; the cap is never reached. *)
fn depth_below(c: NodeDepth):<> NodeDepth = if c < MAX_NODES then c + 1 else c

fun node_depth_under{n,t:nat}(d: !DocOf(n, t), parent: NodeRefOf(n)):<!ntm> NodeDepth =
    if parent >= 0 then
        depth_below(doc_node_depth_at(d, parent))
    else
        0

(* The gate of every new node: a range of the text that is not empty, and room for the node. A full
   table is recorded. *)
fun node_admitted{n,t:nat}(
    d: !DocOf(n, t),
    st: DocPos,
    en: DocPos
):<1> [b:bool | ~b || n < 2000000] bool(b) =
    if st >= en then
        false
    else if en > doc_text_len(d) then
        false
    else if doc_node_count(d) >= MAX_NODES then let
        val () = doc_parse_reject(d, ParseNodeLimit)
    in
        false
    end else
        true

implement doc_node_add(d, kind, st, en, parent, prev_sib, aux, flags) =
    if node_admitted(d, st, en) then let
        val n = doc_node_count(d)
        val row = @{
            kind = kind_code(kind),
            start = st,
            finish = en,
            cstart = st,
            cend = en,
            depth = node_depth_under(d, parent),
            parent = parent,
            next_sib = ~1,
            first_child = ~1,
            subend = n + 1,
            aux = aux,
            flags = flags,
            collapsed = 0,
            hidden = 0,
            foldable = 0
        }
        val () = node_push(d, row)
        val () = node_link_back(d, n, parent, prev_sib)
    in
        n
    end else
        ~1

implement doc_node_close(d, i, en, cs, ce) =
    if i >= 0 then let
        var row = node_get(d, i)
        val () = row.finish := en
        val () = row.cstart := cs
        val () = row.cend := ce
        val () = row.subend := doc_node_count(d)
    in
        node_set(d, i, row)
    end else
        ()

(* What a parse leaves besides the nodes, back to its state before one. *)
fun parse_state_clear{n,t:nat}(d: !DocOf(n, t)):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = buf_clear(s.anchors)
            val () = s.parse_generation := counter_next(s.parse_generation)
            val () = s.parse_status := ParseOk
            val () = s.span_from := 0
        in
            fold@(d)
        end

(* ---- the table an incremental parse takes out ---- *)
fn geometry_blank():<> NodeGeometry = @{top = 0LL, extent = 0LL}

fun geometry_fill{n,t:nat | n <= DOC_NODE_MAX}{g:addr}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    saved: !arrayptr(NodeGeometry, g, n),
    n: int(n),
    i: int(i)
):<1> void =
    if i < n then let
        val geo: NodeGeometry = @{top = doc_node_top_at(d, i), extent = doc_node_extent_at(d, i)}
        val () = arrayptr_set_at_gint<NodeGeometry>(saved, i, geo)
    in
        geometry_fill(d, saved, n, i + 1)
    end else
        ()

implement doc_nodes_take{n,t}(d) = let
    val n = doc_node_count(d)
    val saved = mem_array_make_elt<NodeGeometry>(i2sz(n), geometry_blank())
    val () = geometry_fill(d, saved, n, 0)
in
    case+ d of
    | @DOC(s) => let
            val+ ~NODES(recs, room, _) = s.nodes
            val () = s.nodes := nodes_make(min(n + NODES_ROOM_SPARE, DOC_NODE_ROOM))
            val () = fold@(d)
            val () = parse_state_clear(d)
        in
            OldNodes(recs, saved, room, n)
        end
end

implement old_nodes_none() =
    OldNodes(
        mem_array_make_elt<NodeRec(0)>(i2sz(0), node_blank()),
        mem_array_make_elt<NodeGeometry>(i2sz(0), geometry_blank()),
        0,
        0
    )

implement old_nodes_free(old) = let
    val+ ~OldNodes(recs, saved, room, n) = old
    val () = mem_array_free(recs, i2sz(room))
in
    mem_array_free(saved, i2sz(n))
end

implement old_node_at{n}{i}(old, i) = let
    val+ OldNodes(recs, _, _, _) = old
in
    arrayptr_get_at<NodeRec(n)>(recs, i2sz(i))
end

fn old_geometry_at{n:nat}{i:nat | i < n}(old: !OldNodes(n), i: int(i)):<!ntm> NodeGeometry = let
    val+ OldNodes(_, saved, _, _) = old
in
    arrayptr_get_at<NodeGeometry>(saved, i2sz(i))
end

implement doc_node_readd(d, old, i, st, en, cs, ce, parent) =
    if node_admitted(d, st, en) then let
        val n = doc_node_count(d)
        val was = old_node_at(old, i)
        val row = @{
            kind = was.kind,
            start = st,
            finish = en,
            cstart = cs,
            cend = ce,
            depth = node_depth_under(d, parent),
            parent = parent,
            next_sib = ~1,
            first_child = ~1,
            subend = n + 1,
            aux = was.aux,
            flags = was.flags,
            collapsed = was.collapsed,
            hidden = was.hidden,
            foldable = was.foldable
        }
        val () = node_push(d, row)
        val geo = old_geometry_at(old, i)
        val () = doc_layout_store_node_extent(d, n, geo.extent)
        val () = doc_layout_store_node_top(d, n, geo.top)
    in
        n
    end else
        ~1

implement doc_node_relink(d, i, next_sib, first_child, subend) = let
    var row = node_get(d, i)
    val () = row.next_sib := next_sib
    val () = row.first_child := first_child
    val () = row.subend := subend
in
    node_set(d, i, row)
end

implement is_parse_stopped(status) =
    case+ status of
    | ParseOk() => false
    | ParseNodeLimit() => true
    | ParseTextRange() => true

implement doc_parse_status(d) =
    case+ d of
    | @DOC(s) => let
            val v = s.parse_status
        in
            fold@(d);
            v
        end

(* The first reason wins: later failures are consequences of it. *)
implement doc_parse_reject(d, reason) =
    case+ d of
    | @DOC(s) => let
            val () =
                if is_parse_stopped(s.parse_status) then
                    ()
                else
                    s.parse_status := reason
        in
            fold@(d)
        end

(* The sibling chain from c: doc_node_add links a node only after its previous sibling, so a
   next sibling lies after its node and the nodes left (n - c) are the measure; a link that does
   not move forward ends the chain. *)
fun doc_find_child_at{n,t:nat}{c:nat | c < n} .<n-c>. (
    d: !DocOf(n, t),
    n: int(n),
    c: int(c),
    kind: NodeKind
):<1> [r:int | r >= ~1; r < n] int(r) =
    if is_kind(doc_node_kind_at(d, c), kind) then
        c
    else let
        val next = doc_node_next_sib_at(d, c)
    in
        if next <= c then
            ~1
        else if next < n then
            doc_find_child_at(d, n, next, kind)
        else
            ~1
    end

implement doc_find_child(d, i, kind) = let
    val n = doc_node_count(d)
in
    case+ node_ix(n, i) of
    | @{found = false, at = _} => ~1
    | @{found = true, at = k} =>
        case+ node_ix(n, doc_node_first_child_at(d, k)) of
        | @{found = false, at = _} => ~1
        | @{found = true, at = c} => doc_find_child_at(d, n, c, kind)
end

implement doc_ver(d) = d_ver(d)

implement doc_layout_version(d) = d_ver(d)

implement doc_layout_cache_match(d, version, key, mode) = let
    val @(r0, r1) = doc_raw_lines(d, mode)
in
    case+ d of
    | @DOC(s) => let
            val hit =
                layout_cache_matches(s.lay, version, key, mode)
                    andalso layout_raw_matches(s.lay, r0, r1)
        in
            fold@(d);
            hit
        end
end

implement doc_layout_cache_extent(d) =
    case+ d of
    | @DOC(s) => let
            val height = layout_cache_extent(s.lay)
        in
            fold@(d);
            height
        end

(* A layout of the current version consumed the edits recorded so far. *)
fun edits_consumed{nD1,tD1:nat}(d: !DocOf(nD1, tD1), version: int, visual: bool):<1> void =
    case+ d of
    | @DOC(s) => let
            val () =
                if ieq(version, s.ver) then (
                    s.edit_base := ~1;
                    s.edit_ver := ~1;
                    s.edit_visual := visual
                ) else
                    ()
        in
            fold@(d)
        end

implement doc_layout_cache_keep(d, version, key, height, mode, wrap) = let
    val @(r0, r1) = doc_raw_lines(d, mode)
    val visual = doc_visual_active(d)
    val () =
        case+ d of
        | @DOC(s) => let
                val () = layout_cache_keep(s.lay, version, key, height, mode, wrap)
                val () = layout_raw_store(s.lay, r0, r1)
            in
                fold@(d)
            end
in
    edits_consumed(d, version, visual)
end

implement doc_layout_cached_wrap(d) =
    case+ d of
    | @DOC(s) => let
            val wrap = layout_wrap(s.lay)
        in
            fold@(d);
            wrap
        end

implement doc_clear_nodes(d) = let
    val () = parse_state_clear(d)
in
    case+ d of
    | @DOC(s) => let
            val () = nodes_clear(s.nodes)
        in
            fold@(d)
        end
end

implement is_delimited_block(k) =
    is_kind(k, KCode) orelse is_kind(k, KQuote) orelse is_kind(k, KCallout) orelse is_kind(k, KFm)

implement doc_node_fold_body_start_at(d, i) = let
    val st = doc_node_start_at(d, i)
    val line = doc_line_of(d, st)
    val next_line = arith_add(line, 1)
in
    if ilt(next_line, doc_nlines(d)) then
        doc_line_start(d, next_line)
    else
        doc_text_len(d)
end

implement doc_node_fold_end_at(d, i) = let
    val st = doc_node_start_at(d, i)
    val line = doc_line_of(d, st)
    val reg = doc_line_region(d, line)
in
    if reg < 0 then
        0
    else
        case+ doc_region_row(d, reg) of
        | ~Some_vt(row) =>
            if ilt(row.fend, doc_nlines(d)) then
                doc_line_start(d, row.fend)
            else
                doc_text_len(d)
        | ~None_vt() => 0
end

(* Newlines in [p, en), p < en, added to lines: the bytes read are below en <= t, and the bytes
   left (en - p) are the measure. lines is at most p + 1 (one plus the bytes passed), so one more
   fits below the text length, a size. *)
fun count_nl_in{n,t:nat}{e:nat | e <= t}{p,c:nat | p < e; c <= p} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    en: int(e),
    lines: int(c)
):<!ntm> [r:nat | r <= e] int(r) = let
    prval () = doc_bounds(d)
    val p1 = arith_add(p, 1)
in
    if doc_byte_at(d, p) = CHAR_LF then (
        if p1 < en then
            count_nl_in(d, p1, en, arith_add(lines, 1))
        else
            arith_add(lines, 1)
    ) else if p1 < en then
        count_nl_in(d, p1, en, lines)
    else
        lines
end

(* The lines of the range [p, en): one plus its newlines. A range outside the text counts
   nothing (both ends are parsed once into positions <= t). *)
fn count_nl{n,t:nat}(d: !DocOf(n, t), p: int, en: int):<!ntm> [r:pos | r <= t + 1] int(r) = let
    val tl = doc_text_len(d)
    prval () = doc_bounds(d)
    val t1 = arith_add(tl, 1)
in
    case+ text_ix(t1, en) of
    | @{found = false, at = _} => 1
    | @{found = true, at = e} =>
        case+ text_ix(t1, p) of
        | @{found = false, at = _} => 1
        | @{found = true, at = q} =>
            if q < e then
                arith_add(count_nl_in(d, q, e, 0), 1)
            else
                1
end

implement doc_is_foldable(d, i) = let
    val n = doc_node_count(d)
in
    case+ node_ix(n, i) of
    | @{found = false, at = _} => false
    | @{found = true, at = k} => (node_get(d, k)).foldable = 1
end

(* No node is foldable or collapsed until its region stamps it (stamp_regions). *)
fun clear_folds_left{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    nn: int(n),
    i: int(i)
):<1> void =
    if i >= nn then
        ()
    else let
        var row = node_get(d, i)
        val () = row.foldable := 0
        val () = row.collapsed := 0
        val () = node_set(d, i, row)
    in
        clear_folds_left(d, nn, i + 1)
    end

fun node_block_rank(k: NodeKind):<1> int =
    if is_heading(k) then
        4
    else if is_delimited_block(k) then
        3
    else if is_kind(k, KLi) then
        2
    else if is_kind(k, KPara) then
        1
    else
        0

implement doc_layout_mark_rows(d, first, last) =
    case+ d of
    | @DOC(s) => let
            val () = layout_mark_dirty(s.lay, first, last)
        in
            fold@(d)
        end

implement doc_layout_dirty_rows(d) =
    case+ d of
    | @DOC(s) => let
            val range = @(layout_dirty_first(s.lay), layout_dirty_last(s.lay))
        in
            fold@(d);
            range
        end
