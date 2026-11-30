(* One more node, at index n; its words are written by node_init. *)
fun node_push{n,t:nat}(d: &DocOf(n, t) >> DocOf(n + 1, t)): void =
    case+ d of
    | @DOC(s) => let
            val () = nodes_push(s.nodes)
        in
            fold@(d)
        end

fun node_zero_at{n,t:nat}{i:nat | i < n}{f:nat | f <= 16} .<16-f>. (
    d: !DocOf(n, t),
    i: int(i),
    f: int(f)
): void =
    if f < 16 then let
        val () = node_put_at(d, i, f, 0)
    in
        node_zero_at(d, i, f + 1)
    end else
        ()

fun node_init{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    kind: NodeKind,
    st: int,
    en: int,
    depth: int,
    aux: int
): void = let
    val () = node_zero_at(d, i, 0)
    val () = node_put_at(d, i, 0, kind_code(kind))
    val () = node_put_at(d, i, 1, st)
    val () = node_put_at(d, i, 2, en)
    val () = node_put_at(d, i, 3, depth)
    val () = node_put_at(d, i, 6, ~1)
    val () = node_put_at(d, i, 7, ~1)
    val () = node_put_at(d, i, 8, ~1)
in
    node_put_at(d, i, 10, aux)
end

implement doc_push_node(d, kind, st, en, depth, aux) = let
    val n = doc_node_count(d)
    val () = node_push(d)
in
    node_init(d, n, kind, st, en, depth, aux)
end

fun node_link{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    st: int,
    en: int,
    parent: int,
    flags: int
): void = let
    val () = node_put_at(d, i, 11, st)
    val () = node_put_at(d, i, 12, en)
    val () = node_put_at(d, i, 6, parent)
    val () = node_put_at(d, i, 14, i + 1)
in
    node_put_at(d, i, 15, flags)
end

(* The node that points at the new node n: the previous sibling's next link, or
   else the parent's first child. *)
fun node_link_back{n,t,k:nat}{pa,ps:int | pa < k; ps < k; k < n}(
    d: !DocOf(n, t),
    k: int(k),
    pa: int(pa),
    ps: int(ps)
): void =
    if ps >= 0 then
        node_put_at(d, ps, 7, k)
    else if pa >= 0 then
        node_put_at(d, pa, 8, k)
    else
        ()

(* pa is an earlier node or none (-1), ps an earlier sibling or none: parent
   links always fall in index, the measure of every upward walk. *)
fun node_add_accept{n,t:nat}{pa,ps:int | pa < n; ps < n}(
    d: &DocOf(n, t) >> DocText(t),
    n: int(n),
    kind: NodeKind,
    st: int,
    en: int,
    pa: int(pa),
    ps: int(ps),
    aux: int,
    flags: int
): [r:int | r >= ~1; r <= n] int(r) = let
    val dp = (
        if pa >= 0 then
            doc_node_depth_at(d, pa) + 1
        else
            0
    )
    val () = node_push(d)
    val () = node_init(d, n, kind, st, en, dp, aux)
    val () = node_link(d, n, st, en, pa, flags)
    val () = node_link_back(d, n, pa, ps)
in
    n
end

implement doc_node_add(d, kind, st, en, parent, prev_sib, aux, flags) = let
    val n = doc_node_count(d)
    val len = doc_text_len(d)
    val [pa:int] pa = airlock_int(parent)
    val [ps:int] ps = airlock_int(prev_sib)
in
    if st < 0 then
        ~1
    else if st >= en then
        ~1
    else if en > len then
        ~1
    else if n >= MAX_NODES then
        (doc_parse_reject(d, PARSE_NODE_LIMIT); ~1)
    else if pa >= n then
        ~1
    else if ps >= n then
        ~1
    else
        node_add_accept(d, n, kind, st, en, pa, ps, aux, flags)
end

implement doc_node_close_at(d, i, en, cs, ce) = let
    val n = doc_node_count(d)
    val () = node_put_at(d, i, 2, en)
    val () = node_put_at(d, i, 11, cs)
    val () = node_put_at(d, i, 12, ce)
in
    node_put_at(d, i, 14, n)
end

implement doc_node_close(d, i, en, cs, ce) =
    if i < 0 then
        ()
    else let
        val n = doc_node_count(d)
    in
        case+ node_ix(n, i) of
        | @{found = false, at = _} => doc_parse_reject(d, PARSE_NODE_INDEX)
        | @{found = true, at = k} => doc_node_close_at(d, k, en, cs, ce)
    end

(* A parse status is PARSE_OK or one of the three reasons; any other value is
   reported and read as PARSE_NODE_INDEX (the table is not trustworthy). *)
fun parse_status_of(v: int): [s:nat | s <= 3] int(s) = let
    val k = airlock_int(v)
in
    if k >= 0 then (
        if k <= 3 then
            k
        else let
            val () = println!("event=parse_status status=rejected reason=unknown value=", v)
        in
            3
        end
    ) else let
        val () = println!("event=parse_status status=rejected reason=negative value=", v)
    in
        3
    end
end

implement doc_parse_status(d) =
    case+ d of
    | @DOC(s) => let
            val v = parse_status_of(s.parse_status)
        in
            fold@(d);
            v
        end

(* The first reason wins: later failures are consequences of it. *)
implement doc_parse_reject(d, reason) =
    case+ d of
    | @DOC(s) => let
            val r = parse_status_of(reason)
            val () =
                if ieq(s.parse_status, PARSE_OK) then
                    s.parse_status := r
                else
                    ()
        in
            fold@(d)
        end

fun doc_find_child_left{n,t:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    n: int(n),
    c: int,
    kind: NodeKind
): [r:int | r >= ~1; r < n] int(r) =
    if left = 0 then
        ~1
    else (
        case+ node_ix(n, c) of
        | @{found = false, at = _} => ~1
        | @{found = true, at = ci} =>
            if is_kind(doc_node_kind_at(d, ci), kind) then
                ci
            else
                doc_find_child_left(left - 1, d, n, doc_node_next_sib_at(d, ci), kind)
    )

implement doc_find_child(d, i, kind) = let
    val n = doc_node_count(d)
in
    case+ node_ix(n, i) of
    | @{found = false, at = _} => ~1
    | @{found = true, at = k} => doc_find_child_left(n, d, n, doc_node_first_child_at(d, k), kind)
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

implement doc_layout_cache_height(d) =
    case+ d of
    | @DOC(s) => let
            val height = layout_cache_height(s.lay)
        in
            fold@(d);
            height
        end

implement doc_layout_cache_store(d, version, key, height, mode, wrap) = let
    val @(r0, r1) = doc_raw_lines(d, mode)
    val visual = doc_visual_active(d)
in
    case+ d of
    | @DOC(s) => let
            val () = layout_cache_store(s.lay, version, key, height, mode, wrap)
            val () = layout_raw_store(s.lay, r0, r1)
            (* A layout of the current version consumed the edits recorded so far. *)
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
end

implement doc_layout_cached_wrap(d) =
    case+ d of
    | @DOC(s) => let
            val wrap = layout_wrap(s.lay)
        in
            fold@(d);
            wrap
        end

implement doc_clear_nodes(d) =
    case+ d of
    | @DOC(s) => let
            val () = buf_clear(s.anchors)
            val () = s.parse_generation := iadd(s.parse_generation, 1)
            val () = s.parse_status := PARSE_OK
            val () = s.span_from := 0
            val () = nodes_clear(s.nodes)
        in
            fold@(d)
        end

fun is_delimited_block(k: NodeKind): bool =
    is_kind(k, KCode) orelse is_kind(k, KQuote) orelse is_kind(k, KCallout) orelse is_kind(k, KFm)

implement doc_node_fold_body_start_at(d, i) = let
    val st = doc_node_start_at(d, i)
    val line = doc_line_of(d, st)
    val next_line = iadd(line, 1)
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
    else (
        case+ doc_region_row(d, reg) of
        | ~Some_vt(row) =>
            if ilt(row.fend, doc_nlines(d)) then
                doc_line_start(d, row.fend)
            else
                doc_text_len(d)
        | ~None_vt() => 0
    )
end

(* Newlines in [p, en): the bytes read are below en <= t. A range outside the
   text counts nothing (the scan stops before it). *)
fun count_nl_left{n,t:nat}{e:nat | e <= t}{p:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    p: int(p),
    en: int(e),
    lines: int
): int =
    if left = 0 then
        lines
    else (
        if p >= en then
            lines
        else
            count_nl_left(
                left - 1,
                d,
                p + 1,
                en,
                (
                    if ieq(doc_byte_at(d, p), CHAR_LF) then
                        iadd(lines, 1)
                    else
                        lines
                )
            )
    )

fun count_nl{n,t:nat}(d: !DocOf(n, t), p: int, en: int, lines: int): int = let
    val tl = doc_text_len(d)
in
    case+ text_ix(tl + 1, en) of
    | @{found = false, at = _} => lines
    | @{found = true, at = e} => let
            val [q:int] q = airlock_int(p)
        in
            if q >= 0 then
                count_nl_left(e, d, q, e, lines)
            else
                lines
        end
end

implement doc_is_foldable(d, i) = let
    val n = doc_node_count(d)
in
    case+ node_ix(n, i) of
    | @{found = false, at = _} => false
    | @{found = true, at = k} => iand(doc_node_flags_at(d, k), FL_FOLDABLE) != 0
end

fun clear_flags_left{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    nn: int(n),
    i: int(i)
): void =
    if i >= nn then
        ()
    else let
        val fl = doc_node_flags_at(d, i)
        val new_fl = (
            if ine(iand(fl, FL_FOLDABLE), 0) then
                isub(fl, FL_FOLDABLE)
            else
                fl
        )
        val () = node_put_at(d, i, 15, new_fl)
        val () = node_put_at(d, i, 4, 0)
    in
        clear_flags_left(d, nn, i + 1)
    end

fun node_block_rank(k: NodeKind): int =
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
