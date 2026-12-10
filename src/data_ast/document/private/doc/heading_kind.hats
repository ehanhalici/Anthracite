#define HEADING_SECTION_GAP_PIXELS 24

implement heading_kind(hashes) =
    if ieq(hashes, 1) then
        KH1
    else if ieq(hashes, 2) then
        KH2
    else if ieq(hashes, 3) then
        KH3
    else if ieq(hashes, 4) then
        KH4
    else if ieq(hashes, 5) then
        KH5
    else
        KH6

implement task_mark_of(c) =
    if ieq(c, 32) then
        TaskTodo
    else if ieq(c, 120) orelse ieq(c, 88) then
        TaskDone
    else if ieq(c, 47) then
        TaskProgress
    else
        TaskOther

implement task_next_mark(m) =
    case+ m of
    | TaskTodo() => TaskDone
    | TaskDone() => TaskProgress
    | TaskProgress() => TaskTodo
    | TaskOther() => TaskTodo

implement task_mark_byte(m) =
    case+ m of
    | TaskTodo() => 32
    | TaskDone() => 120
    | TaskProgress() => 47
    | TaskOther() => 32

implement task_aux_code(m) =
    case+ m of
    | TaskDone() => 1
    | TaskProgress() => 2
    | TaskTodo() => 0
    | TaskOther() => 0

implement is_kind(k, expect) = ieq(kind_code(k), kind_code(expect))

implement is_heading(k) =
    case+ k of
    | KH1() => true
    | KH2() => true
    | KH3() => true
    | KH4() => true
    | KH5() => true
    | KH6() => true
    | KNone() => false
    | KPara() => false
    | KUl() => false
    | KOl() => false
    | KLi() => false
    | KQuote() => false
    | KCode() => false
    | KHr() => false
    | KTable() => false
    | KText() => false
    | KWiki() => false
    | KEmbed() => false
    | KTag() => false
    | KTask() => false
    | KFn() => false
    | KFndef() => false
    | KHigh() => false
    | KMath() => false
    | KMathb() => false
    | KFm() => false
    | KImage() => false
    | KTd() => false
    | KBold() => false
    | KItalic() => false
    | KStrike() => false
    | KLink() => false
    | KMark() => false
    | KRaw() => false
    | KInfo() => false
    | KEscape() => false
    | KCodeSpan() => false
    | KUrl() => false
    | KHtmlBlock() => false
    | KHtmlInline() => false
    | KBreak() => false
    | KComment() => false
    | KBlockId() => false
    | KCallout() => false
    | KCalloutHead() => false
    | KTableRow() => false
    | KTableCell() => false
    | KTableDelim() => false
    | KLinkDest() => false
    | KLinkTitle() => false
    | KWikiTarget() => false
    | KWikiHeading() => false
    | KWikiBlock() => false
    | KWikiAlias() => false
    | KFnInline() => false
    | KMathBlock() => false
    | KDirective() => false

implement is_inline(k) =
    case+ k of
    | KText() => true
    | KWiki() => true
    | KEmbed() => true
    | KTag() => true
    | KFn() => true
    | KHigh() => true
    | KMath() => true
    | KMathb() => true
    | KTd() => true
    | KBold() => true
    | KItalic() => true
    | KStrike() => true
    | KLink() => true
    | KMark() => true
    | KRaw() => true
    | KInfo() => true
    | KEscape() => true
    | KCodeSpan() => true
    | KUrl() => true
    | KHtmlInline() => true
    | KBreak() => true
    | KComment() => true
    | KBlockId() => true
    | KLinkDest() => true
    | KLinkTitle() => true
    | KWikiTarget() => true
    | KWikiHeading() => true
    | KWikiBlock() => true
    | KWikiAlias() => true
    | KFnInline() => true
    | KNone() => false
    | KPara() => false
    | KH1() => false
    | KH2() => false
    | KH3() => false
    | KH4() => false
    | KH5() => false
    | KH6() => false
    | KUl() => false
    | KOl() => false
    | KLi() => false
    | KQuote() => false
    | KCode() => false
    | KHr() => false
    | KTable() => false
    | KTask() => false
    | KFndef() => false
    | KFm() => false
    | KImage() => false
    | KHtmlBlock() => false
    | KCallout() => false
    | KCalloutHead() => false
    | KTableRow() => false
    | KTableCell() => false
    | KTableDelim() => false
    | KMathBlock() => false
    | KDirective() => false

implement heading_stops(k, limit) = is_heading(k) andalso ile(kind_code(k), kind_code(limit))

fun style_bit(k: NodeKind): int =
    if is_kind(k, KBold) then
        STYLE_BOLD
    else if is_kind(k, KItalic) then
        STYLE_ITALIC
    else if is_kind(k, KStrike) then
        STYLE_STRIKE
    else if is_kind(k, KHigh) then
        STYLE_HIGH
    else if is_kind(k, KLink) orelse is_kind(k, KWiki) orelse is_kind(k, KUrl) then
        STYLE_LINK
    else if is_kind(k, KCode) orelse is_kind(k, KCodeSpan) then
        STYLE_CODE
    else if is_kind(k, KMath) orelse is_kind(k, KMathb) orelse is_kind(k, KMathBlock) then
        STYLE_MATH
    else if is_heading(k) then
        STYLE_HEADING
    else if is_kind(k, KQuote) orelse is_kind(k, KCallout) then
        STYLE_QUOTE
    else
        0

fun lor_int(a: int, b: int): int =
    g0uint2int_uint_int(g0uint_lor(g0int2uint_int_uint(a), g0int2uint_int_uint(b)))

fun iand(a: int, n: int): int = anth_iand(a, n)

(* The style bits a node's flags carry: the HTML tags u, kbd, sub, sup and the
   footnote marker (a superscript). *)
fun flag_style_bit(fl: int, flag: int, bit: int): int = if iand(fl, flag) != 0 then bit else 0

fun flag_style(fl: int): int =
    lor_int(
        lor_int(
            flag_style_bit(fl, FL_UNDERLINE, STYLE_UNDER),
            flag_style_bit(fl, FL_KBD, STYLE_CODE)
        ),
        lor_int(flag_style_bit(fl, FL_SUB, STYLE_SUB), flag_style_bit(fl, FL_SUP, STYLE_SUP))
    )

(* The style bits of node c and its ancestors, or'ed into acc: doc_node_add links a node only to an
   earlier parent, so the parent index falls each step and c is the measure; a link that does not
   move back ends the climb. *)
fun ast_style_up{n,t:nat}{c:nat | c < n} .<c>. (d: !DocOf(n, t), c: int(c), acc: int): int = let
    val k = doc_node_kind_at(d, c)
    val fl = doc_node_flags_at(d, c)
    val bit = lor_int(style_bit(k), flag_style(fl))
    val err_bit = (if iand(fl, FL_ERROR) != 0 then STYLE_ERROR else 0)
    val header_bit = (
        if is_kind(k, KTableRow) andalso iand(fl, FL_HEADER_ROW) != 0 then
            STYLE_BOLD
        else
            0
    )
    val p = doc_node_parent_at(d, c)
    val n_acc = lor_int(acc, lor_int(bit, lor_int(err_bit, header_bit)))
in
    if p >= 0 then
        (if p < c then ast_style_up(d, p, n_acc) else n_acc)
    else
        n_acc
end

(* A node outside the table has no style bits. *)
implement ast_style(d, i) = let
    val nn = doc_node_count(d)
in
    case+ node_ix(nn, i) of
    | @{found = false, at = _} => 0
    | @{found = true, at = k} => let
            val self_fl = doc_node_flags_at(d, k)
            val init_err = (
                if iand(self_fl, FL_ERROR) != 0 then
                    STYLE_ERROR
                else
                    0
            )
            val init =
                lor_int(init_err, lor_int(flag_style(self_fl), style_bit(doc_node_kind_at(d, k))))
            val p = doc_node_parent_at(d, k)
        in
            if p >= 0 then
                (if p < k then ast_style_up(d, p, init) else init)
            else
                init
        end
end

implement doc_heading_scale_of(k) =
    if is_kind(k, KH1) then
        @(7, 4)
    else if is_kind(k, KH2) then
        @(3, 2)
    else if is_kind(k, KH3) then
        @(5, 4)
    else if is_kind(k, KH4) then
        @(23, 20)
    else if is_kind(k, KH5) then
        @(11, 10)
    else
        @(1, 1)

implement doc_heading_top_pad_of(k) =
    if is_kind(k, KH1) then
        14
    else if is_kind(k, KH2) then
        10
    else if is_kind(k, KH3) then
        8
    else if is_kind(k, KH4) then
        6
    else if is_kind(k, KH5) then
        4
    else
        0

implement doc_heading_bottom_pad_of(k) =
    if is_kind(k, KH1) then
        10
    else if is_kind(k, KH2) then
        8
    else if is_kind(k, KH3) then
        6
    else if is_kind(k, KH4) then
        6
    else if is_kind(k, KH5) then
        4
    else
        0

implement doc_heading_line_top_pad(line, k) = let
    val pad = doc_heading_top_pad_of(k)
in
    if line > 0 andalso pad > 0 then
        pad + HEADING_SECTION_GAP_PIXELS
    else
        pad
end

implement doc_raw_lines(d, is_read) =
    if ieq(is_read, 1) orelse not(doc_cursor_active(d)) then
        @(~1, ~2)
    else let
        val c = doc_caret(d)
        val a = doc_anchor(d)
        val l0 = doc_line_of(d, imin(c, a))
        val l1 = doc_line_of(d, imax(c, a))
    in
        @(l0, l1)
    end

implement doc_line_is_preview(d, is_read, line) = let
    val @(l0, l1) = doc_raw_lines(d, is_read)
in
    ilt(line, l0) orelse igt(line, l1)
end

fun find_line_heading_scan{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    i: int(i),
    nn: int(n),
    st: int,
    en: int
): NodeKind =
    if i >= nn then
        KNone
    else let
        val ns = doc_node_start_at(d, i)
    in
        if ige(ns, en) then
            KNone
        else let
            val k = doc_node_kind_at(d, i)
        in
            if ige(ns, st) andalso is_heading(k) then
                k
            else
                find_line_heading_scan(d, i + 1, nn, st, en)
        end
    end

fun find_line_first_node{n,t:nat}{lo,hi:nat | lo <= hi; hi <= n} .<hi-lo>. (
    d: !DocOf(n, t),
    lo: int(lo),
    hi: int(hi),
    st: int
): [r:int | lo <= r; r <= hi] int(r) =
    if lo >= hi then
        lo
    else let
        val mid = lo + (hi - lo) / 2
    in
        if ilt(doc_node_start_at(d, mid), st) then
            find_line_first_node(d, mid + 1, hi, st)
        else
            find_line_first_node(d, lo, mid, st)
    end

implement doc_line_heading_kind(d, line) = let
    val n = doc_node_count(d)
    val nlines = doc_nlines(d)
in
    if n <= 0 then
        KNone
    else if ilt(line, 0) orelse ige(line, nlines) then
        KNone
    else let
        val st = doc_line_start(d, line)
        val en =
            if ilt(iadd(line, 1), nlines) then
                doc_line_start(d, iadd(line, 1))
            else
                doc_text_len(d)
        val i0 = find_line_first_node(d, 0, n, st)
    in
        find_line_heading_scan(d, i0, n, st, en)
    end
end

primplement doc_bounds(d) =
    case+ d of
    | DOC(s) => let
            prval () = gap_bounds(s.gap)
        in
            nodes_bounds(s.nodes)
        end

implement doc_node_count(d) =
    case+ d of
    | @DOC(s) => let
            prval () = nodes_bounds(s.nodes)
            val n = nodes_count(s.nodes)
        in
            fold@(d);
            n
        end

implement doc_text_len(d) =
    case+ d of
    | @DOC(s) => let
            prval () = gap_bounds(s.gap)
            val t = gap_len(s.gap)
        in
            fold@(d);
            t
        end

implement node_ix(n, i) = let
    val [k:int] k = airlock_int(i)
in
    if k >= 0 then (
        if k < n then
            @{found = true, at = k}
        else
            @{found = false, at = 0}
    ) else
        @{found = false, at = 0}
end

implement text_ix(t, p) = let
    val [k:int] k = airlock_int(p)
in
    if k >= 0 then (
        if k < t then
            @{found = true, at = k}
        else
            @{found = false, at = 0}
    ) else
        @{found = false, at = 0}
end

implement doc_node_kind_at(d, i) = kind_of(node_get_at(d, i, 0))

implement doc_node_start_at(d, i) = node_get_at(d, i, 1)

implement doc_node_end_at(d, i) = node_get_at(d, i, 2)

implement doc_node_depth_at(d, i) = stored_nat("node_depth", node_get_at(d, i, 3))

implement doc_node_collapsed_at(d, i) = toggle_of(ieq(node_get_at(d, i, 4), 1))

implement doc_node_parent_at(d, i) = stored_ref("node_parent", node_get_at(d, i, 6))

implement doc_node_next_sib_at(d, i) = stored_ref("node_next_sib", node_get_at(d, i, 7))

implement doc_node_first_child_at(d, i) = stored_ref("node_first_child", node_get_at(d, i, 8))

implement doc_node_hidden_at(d, i) = toggle_of(ieq(node_get_at(d, i, 9), 1))

implement doc_node_aux_at(d, i) = node_get_at(d, i, 10)

implement doc_node_cstart_at(d, i) = node_get_at(d, i, 11)

implement doc_node_cend_at(d, i) = node_get_at(d, i, 12)

implement doc_node_subend_at(d, i) = node_get_at(d, i, 14)

implement doc_node_flags_at(d, i) = node_get_at(d, i, 15)

implement doc_node_height_at(d, i) =
    case+ d of
    | @DOC(s) => let
            val h = layout_node_height(s.lay, i, idiv(buf_len(s.lines), 4))
        in
            fold@(d);
            h
        end

implement doc_node_y_at(d, i) =
    case+ d of
    | @DOC(s) => let
            val y = layout_node_y(s.lay, i, idiv(buf_len(s.lines), 4))
        in
            fold@(d);
            y
        end

implement doc_node_extent_at(d, i) =
    case+ d of
    | @DOC(s) => let
            val h = layout_node_extent(s.lay, i, arith_ndiv(buf_len(s.lines), 4))
        in
            fold@(d);
            h
        end

implement doc_node_top_at(d, i) =
    case+ d of
    | @DOC(s) => let
            val y = layout_node_top(s.lay, i, arith_ndiv(buf_len(s.lines), 4))
        in
            fold@(d);
            y
        end

fun doc_node_set_height_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), h: int): void = let
    val line_count = d_nlines(d)
    val () = ensure_layout_capacity(d, layout_node_need(i, line_count))
in
    case+ d of
    | @DOC(s) => let
            val () = layout_node_put_height(s.lay, i, h, line_count)
        in
            fold@(d)
        end
end

fun doc_node_set_hidden_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), v: Toggle): void =
    node_put_at(d, i, 9, toggle_int(v))

fun doc_node_set_y_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), y: int): void = let
    val line_count = d_nlines(d)
    val () = ensure_layout_capacity(d, layout_node_need(i, line_count))
in
    case+ d of
    | @DOC(s) => let
            val () = layout_node_put_y(s.lay, i, y, line_count)
        in
            fold@(d)
        end
end

implement doc_set_at(d, i, f, v) =
    if f = 13 then
        doc_node_set_y_at(d, i, v)
    else if f = 5 then
        doc_node_set_height_at(d, i, v)
    else
        node_put_at(d, i, f, v)

implement doc_layout_store_node_extent(d, i, height) = let
    val line_count = d_nlines(d)
    val () = ensure_layout_capacity(d, layout_node_need(i, line_count))
in
    case+ d of
    | @DOC(s) => let
            val () = layout_node_store_extent(s.lay, i, height, line_count)
        in
            fold@(d)
        end
end

implement doc_layout_store_node_top(d, i, y) = let
    val line_count = d_nlines(d)
    val () = ensure_layout_capacity(d, layout_node_need(i, line_count))
in
    case+ d of
    | @DOC(s) => let
            val () = layout_node_store_top(s.lay, i, y, line_count)
        in
            fold@(d)
        end
end

(* A node that is not in the table is not written. *)
implement doc_layout_store_node_y(d, node, y) = let
    val n = doc_node_count(d)
in
    case+ node_ix(n, node) of
    | @{found = false, at = _} => ()
    | @{found = true, at = k} => doc_node_set_y_at(d, k, y)
end
