(* The node flags of a fenced code block: the tilde fence bit and its state. *)
fun fence_flags_closed(ch: int): int =
    if ieq(ch, CHAR_TILDE) then
        FL_TILDE + FL_CLOSED
    else
        FL_CLOSED

fun fence_flags_error(ch: int): int =
    if ieq(ch, CHAR_TILDE) then
        FL_TILDE + FL_ERROR
    else
        FL_ERROR

(* A fenced code block opened at ls: the closing fence line, when one follows, ends it and the
   parse goes on after that line; otherwise the block runs to the end of the text. Both are past
   ls (ls < nxt <= t). *)
fun parse_fenced_code
    {t,cur,nxt,p,fl,le:nat | cur < nxt; nxt <= t; p + fl <= le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    ls: int(cur),
    le: int(le),
    p: int(p),
    ch: int,
    flen: int(fl),
    ln_end: int(nxt),
    tl: int(t)
): blk_end(cur, t) =
    case+ find_close_fence_at(d, ln_end, tl, ch, flen) of
    | ~Some_vt(@(cs, ce)) => let
            val c_node = add_child_node(d, stk, KCode, ls, ce, flen, fence_flags_closed(ch))
        in
            if ige(c_node, 0) then (
                code_add_closed(d, c_node, p, flen, le, ln_end, cs, ce);
                line_next_lt(d, cs, tl)
            ) else
                ln_end
        end
    | ~None_vt() => let
            val c_node = add_child_node(d, stk, KCode, ls, tl, flen, fence_flags_error(ch))
        in
            if ige(c_node, 0) then (
                code_add_open(d, c_node, p, flen, le, ln_end, tl);
                tl
            ) else
                ln_end
        end

fun parse_hr{tD1:nat}(
    d: &DocText(tD1) >> DocText(tD1),
    stk: &Buf >> _,
    ls: int,
    le: int
): void = let
    (* A rule has no child to link; a refusal is recorded in doc_parse_status. *)
    val _ = add_child_node(d, stk, KHr, ls, le, 0, 0)
in
end

fun parse_para_line{t,ls,le:nat | ls <= le; le <= t}(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    ls: int(ls),
    le: int(le)
): void = let
    val p_node = add_child_node(d, stk, KPara, ls, le, 0, 0)
in
    if ige(p_node, 0) then let
        var sib: NodeRef = ~1
        val () = inl_parse_depth(d, p_node, ls, le, 0, sib)
        val () = doc_node_close(d, p_node, le, ls, le)
    in
    end else
        ()
end

(* Does another quote marker open at p < e, with room for one more level (depth < BLOCK_DEPTH_MAX)? *)
fun quote_nests{n,t,p,e,dp:nat | p < e; e <= t}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e),
    depth: int(dp)
): [b:bool | ~b || dp < BLOCK_DEPTH_MAX] bool(b) =
    if depth < MAX_BLOCK_DEPTH then (
        if ieq(doc_byte_at(d, p), CHAR_GT) then
            true
        else
            false
    ) else
        false

(* One quote line at the marker p (a ">"): its content is a paragraph, or the next
   quote level when it starts with another marker (">> x" and "> > x" are a
   quote inside a quote). The node closes with its content start. *)
fun quote_fill
    {t,p,le,dp:nat | p < le; le <= t; t <= DOC_TEXT_MAX; dp <= BLOCK_DEPTH_MAX + 1}
    .<le-p>.
(d: &DocText(t) >> DocText(t), q_node: int, p: int(p), le: int(le), depth: int(dp)): void = let
    val content_st = skip_byte(d, p + 1, le, CHAR_SPACE)
in
    if content_st < le then (
        if quote_nests(d, content_st, le, depth) then let
            val inner = doc_node_add(d, KQuote, content_st, le, q_node, ~1, 0, 0)
            val () =
                if ige(inner, 0) then
                    quote_fill(d, inner, content_st, le, depth + 1)
                else
                    ()
        in
            doc_node_close(d, q_node, le, content_st, le)
        end else let
            val p_child = doc_node_add(d, KPara, content_st, le, q_node, ~1, 0, 0)
            val () =
                if ige(p_child, 0) then let
                    var sib: NodeRef = ~1
                    val () = inl_parse_depth(d, p_child, content_st, le, 0, sib)
                    val () = doc_node_close(d, p_child, le, content_st, le)
                in
                end else
                    ()
        in
            doc_node_close(d, q_node, le, content_st, le)
        end
    ) else
        doc_node_close(d, q_node, le, content_st, le)
end

fun parse_quote{t,p,le:nat | p < le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    ls: int,
    le: int(le),
    p: int(p)
): void = let
    val q_node = add_child_node(d, stk, KQuote, ls, le, 0, 0)
in
    if ige(q_node, 0) then
        quote_fill(d, q_node, p, le, 1)
    else
        ()
end

fun parse_callout_name_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then let
        val b = doc_byte_at(d, p)
    in
        if ieq(b, CHAR_RBRACKET) orelse ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB) then
            p
        else
            parse_callout_name_at(d, p + 1, e)
    end else
        p

fun parse_callout_name{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): [q:nat | p <= q; q <= e] int(q) = parse_callout_name_at(d, p, le)

(* The caller checked p + 3 < le (a callout head "[!" has its type name after it). *)
fun is_callout_head{n,t,p,e:nat | p + 4 <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): bool = ieq(doc_byte_at(d, p), CHAR_LBRACKET) andalso ieq(doc_byte_at(d, p + 1), CHAR_EXCL)

(* After the type name: "]" with a fold marker "-" (2) / "+" (1) / none (0): the fold code. *)
fun callout_fold_code{n,t,te,e:nat | te <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    le: int(e),
    type_en: int(te)
): [c:nat | c <= 2] int(c) =
    if type_en < le then (
        if ieq(doc_byte_at(d, type_en), CHAR_RBRACKET) then let
            val next_i = type_en + 1
        in
            if next_i < le then let
                val b = doc_byte_at(d, next_i)
            in
                if ieq(b, CHAR_MINUS) then
                    2
                else if ieq(b, CHAR_PLUS) then
                    1
                else
                    0
            end else
                0
        end else
            0
    ) else
        0

(* The end of the mark after the type name: past "]" and its fold marker, or the type end. *)
fun callout_mark_end{n,t,te,e:nat | te <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    le: int(e),
    type_en: int(te)
): [m:nat | te <= m; m <= e] int(m) =
    if type_en < le then (
        if ieq(doc_byte_at(d, type_en), CHAR_RBRACKET) then let
            val next_i = type_en + 1
        in
            if next_i < le then let
                val b = doc_byte_at(d, next_i)
            in
                if ieq(b, CHAR_MINUS) then
                    type_en + 2
                else if ieq(b, CHAR_PLUS) then
                    type_en + 2
                else
                    next_i
            end else
                next_i
        end else
            type_en
    ) else
        type_en

fun callout_add_head{t,m2,le:nat | m2 <= le; le <= t}(
    d: &DocText(t) >> DocText(t),
    c_node: int,
    p: int,
    le: int(le),
    t_st: int,
    t_en: int,
    m2_en: int(m2)
): NodeRef = let
    val head = doc_node_add(d, KCalloutHead, p, le, c_node, ~1, 0, 0)
    val m1 = doc_node_add(d, KMark, p, t_st, head, ~1, 0, 0)
    (* A title replaces the type name; without one the type is the title. *)
    val info =
        doc_node_add(d, KInfo, t_st, t_en, head, m1, 0, (if m2_en < le then FL_READ_HIDDEN else 0))
    val m2 = doc_node_add(d, KMark, t_en, m2_en, head, info, 0, 0)
    val () =
        if m2_en < le then let
            var sib: NodeRef = m2
            val () = inl_parse_depth(d, head, m2_en, le, 0, sib)
        in
        end else
            ()
    val () = doc_node_close(d, head, le, m2_en, le)
in
    head
end

fun callout_add_body{t,s,f:nat | s <= f; f <= t}(
    d: &DocText(t) >> DocText(t),
    c_node: int,
    previous: NodeRef,
    start: int(s),
    finish: int(f)
): NodeRef =
    if start < finish then let
        val body_p = doc_node_add(d, KPara, start, finish, c_node, previous, 0, 0)
        val () =
            if ige(body_p, 0) then let
                var sib: NodeRef = ~1
                val () = inl_parse_depth(d, body_p, start, finish, 0, sib)
                val () = doc_node_close(d, body_p, finish, start, finish)
            in
            end else
                ()
    in
        if ige(body_p, 0) then body_p else previous
    end else
        previous

(* The start of the quote line's content after level markers ">" (each with its
   optional space), or None when the line has fewer than level markers. *)
fun quote_content_at{n,t,s,f,k:nat | s <= f; f <= t; t <= DOC_TEXT_MAX} .<k>. (
    d: !DocOf(n, t),
    start: int(s),
    finish: int(f),
    level: int(k)
): Option_vt([c:nat | s <= c; c <= f] int(c)) =
    if level = 0 then
        Some_vt(start)
    else let
        var columns: int = 0
        val position = indent_cols(d, start, finish, columns)
    in
        if position < finish then (
            if ieq(doc_byte_at(d, position), CHAR_GT) then
                quote_content_at(
                    d,
                    skip_byte(d, position + 1, finish, CHAR_SPACE),
                    finish,
                    level - 1
                )
            else
                None_vt()
        ) else
            None_vt()
    end

(* The fold marker of the head at p ("[!type]-" folds, "[!type]+" opens): 0, 1 or 2. *)
fun callout_fold_aux{n,t,p,e:nat | p + 4 <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): [c:nat | c <= 2] int(c) = callout_fold_code(d, le, parse_callout_name(d, p + 2, le))

(* Head node of the callout from the "[!" at p. *)
fun callout_make_head{t,p,le:nat | p + 4 <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    c_node: int,
    p: int(p),
    le: int(le)
): NodeRef = let
    val type_st = p + 2
    val type_en = parse_callout_name(d, type_st, le)
    val mark_end = callout_mark_end(d, le, type_en)
    val mark2_en = skip_space_tab(d, mark_end, le)
in
    callout_add_head(d, c_node, p, le, type_st, type_en, mark2_en)
end

(* The content start after a quote marker at p, or None when p is not one. *)
fun marker_content{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): Option_vt([c:nat | p + 1 <= c; c <= e] int(c)) =
    if p < le then (
        if ieq(doc_byte_at(d, p), CHAR_GT) then
            Some_vt(skip_byte(d, p + 1, le, CHAR_SPACE))
        else
            None_vt()
    ) else
        None_vt()

(* p when a callout head ("[!" and a type name) starts there. *)
fun callout_head_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): Option_vt([m:nat | m == p; p + 4 <= e] int(m)) =
    if p + 3 < le then (
        if is_callout_head(d, p, le) then
            Some_vt(p)
        else
            None_vt()
    ) else
        None_vt()

(* The same inside a quote of nesting level k: the head opens a nested callout only while
   there is room for another level. *)
fun callout_head_in{n,t,p,e,k:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e),
    level: int(k)
): Option_vt([m:nat | m == p; p + 4 <= e; k < BLOCK_DEPTH_MAX] int(m)) =
    if level < MAX_BLOCK_DEPTH then
        callout_head_at(d, p, le)
    else
        None_vt()

(* The callout node c_node holds the head line (the "[!" at p) and then the body
   lines at nesting level (the number of markers the head line consumed). A body
   line with one more marker is a quote, or a callout when it opens with "[!",
   inside this one. It returns the line the body stopped at. *)
fun callout_body_lines_at
    {t,line,k:nat | line <= t; t <= DOC_TEXT_MAX; k <= BLOCK_DEPTH_MAX}
    .<t-line>.
(
    d: &DocText(t) >> DocText(t),
    tl: int(t),
    node: int,
    line: int(line),
    previous: NodeRef,
    finish: &int >> _,
    level: int(k)
): [q:int | line <= q; q <= t] int(q) =
    if line < tl then let
        val line_finish = line_end_at(d, line, line, tl)
    in
        case+ quote_content_at(d, line, line_finish, level) of
        | ~None_vt() => line
        | ~Some_vt(content) => let
                val line_after = line_next_lt(d, line, tl)
                var columns: int = 0
                val gt = indent_cols(d, content, line_finish, columns)
            in
                case+ marker_content(d, gt, line_finish) of
                | ~Some_vt(inner) => (
                        case+ callout_head_in(d, inner, line_finish, level) of
                        | ~Some_vt(head_at) => let
                                val aux = callout_fold_aux(d, head_at, line_finish)
                                val nested = doc_node_add(
                                    d,
                                    KCallout,
                                    line,
                                    line_finish,
                                    node,
                                    previous,
                                    aux,
                                    0
                                )
                                val () = finish := line_finish
                            in
                                if ige(nested, 0) then let
                                    var nested_end: int = line_finish
                                    val head = callout_make_head(d, nested, head_at, line_finish)
                                    val next_line = callout_body_lines_at(
                                        d,
                                        tl,
                                        nested,
                                        line_after,
                                        head,
                                        nested_end,
                                        level + 1
                                    )
                                    val () =
                                        doc_node_close(d, nested, nested_end, head_at, nested_end)
                                    val () = finish := imax(finish, nested_end)
                                in
                                    callout_body_lines_at(
                                        d,
                                        tl,
                                        node,
                                        next_line,
                                        nested,
                                        finish,
                                        level
                                    )
                                end else
                                    line_after
                            end
                        | ~None_vt() => let
                                val q =
                                    doc_node_add(d, KQuote, gt, line_finish, node, previous, 0, 0)
                                val () = finish := line_finish
                                val () =
                                    if ige(q, 0) then
                                        quote_fill(d, q, gt, line_finish, level + 1)
                                    else
                                        ()
                            in
                                if ige(q, 0) then
                                    callout_body_lines_at(d, tl, node, line_after, q, finish, level)
                                else
                                    line_after
                            end
                    )
                | ~None_vt() => let
                        val sibling = callout_add_body(d, node, previous, content, line_finish)
                        val () = finish := line_finish
                    in
                        callout_body_lines_at(d, tl, node, line_after, sibling, finish, level)
                    end
            end
    end else
        line

(* nxt is the line after the head line; the body lines follow it. *)
fun parse_callout_block
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; p + 4 <= le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    ls: int(cur),
    le: int(le),
    p: int(p),
    nxt: int(nxt),
    tl: int(t)
): blk_end(cur, t) = let
    val fold_aux = callout_fold_aux(d, p, le)
    var callout_end: int = le
    val c_node = add_child_node(d, stk, KCallout, ls, le, fold_aux, 0)
in
    if ige(c_node, 0) then let
        val head = callout_make_head(d, c_node, p, le)
        val next_line = callout_body_lines_at(d, tl, c_node, nxt, head, callout_end, 1)
        val () = doc_node_close(d, c_node, callout_end, p, callout_end)
    in
        next_line
    end else
        nxt
end

(* "[ ]" with a space after the box ("[" at p, "]" at p + 2, a space at p + 3): the
   end p + 4 of the task box. *)
fun task_box_end{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): Option_vt([q:int | q == p + 4; q <= e] int(q)) =
    if p + 3 < le then (
        if ieq(doc_byte_at(d, p), CHAR_LBRACKET)
            andalso ieq(doc_byte_at(d, p + 2), CHAR_RBRACKET)
            andalso ieq(doc_byte_at(d, p + 3), CHAR_SPACE)
        then
            Some_vt(p + 4)
        else
            None_vt()
    ) else
        None_vt()

(* The list item's paragraph from content_st, then the item itself closes. *)
fun list_item_para{t,c,le:nat | c <= le; le <= t}(
    d: &DocText(t) >> DocText(t),
    li: int,
    last_s: NodeRef,
    content_st: int(c),
    le: int(le)
): void = let
    val para = doc_node_add(d, KPara, content_st, le, li, last_s, 0, 0)
    val () =
        if ige(para, 0) then let
            var sib: NodeRef = ~1
            val () = inl_parse_depth(d, para, content_st, le, 0, sib)
            val () = doc_node_close(d, para, le, content_st, le)
        in
        end else
            ()
    val () = doc_node_close(d, li, le, content_st, le)
in
end

(* The marker ("- " or "12. ") spans width bytes from p, its space included. *)
fun list_item_add_children{t,p,w,le:nat | p + w <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    li: int,
    p: int(p),
    width: int(w),
    le: int(le)
): void = let
    val m1 = doc_node_add(d, KMark, p, p + width, li, ~1, 0, 0)
    val p_st = p + width
in
    case+ task_box_end(d, p_st, le) of
    | ~Some_vt(content_st) => let
            val task_node = doc_node_add(d, KTask, p_st, content_st, li, m1, 0, 0)
        in
            list_item_para(d, li, task_node, content_st, le)
        end
    | ~None_vt() => list_item_para(d, li, m1, p_st, le)
end

(* One list line: KUl (bullet) or KOl (ordered) > KLi > Mark, Task?, Para. *)
fun parse_list_line{t,p,w,le:nat | p + w <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    ls: int,
    le: int(le),
    p: int(p),
    list: NodeKind,
    width: int(w)
): void = let
    val ul = add_child_node(d, stk, list, ls, le, 0, 0)
in
    if ige(ul, 0) then let
        val li = doc_node_add(d, KLi, ls, le, ul, ~1, 0, 0)
        val () = list_item_add_children(d, li, p, width, le)
        val () = doc_node_close(d, ul, le, ls, le)
    in
    end else
        ()
end

fun parse_list_item{t,p,le:nat | p + 2 <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    ls: int,
    le: int(le),
    p: int(p)
): void = parse_list_line(d, stk, ls, le, p, KUl, 2)

fun is_ascii_digit(b: int): bool = ige(b, CHAR_ZERO) andalso ile(b, CHAR_NINE)

fun digits_end_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if is_ascii_digit(doc_byte_at(d, p)) then
            digits_end_at(d, p + 1, e)
        else
            p
    ) else
        p

(* Number of leading digits at p (the line ends at le): the digits end at p + c <= le. *)
fun ordered_digits{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): [c:nat | p + c <= e] int(c) = let
    val q = digits_end_at(d, p, le)
in
    q - p
end

(* CommonMark ordered marker: 1 to 9 digits, "." or ")", then a space or tab.
   Width w of the marker with its space (p + w <= le), or None when p does not
   start one. *)
fun ordered_marker_width{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): Option_vt([w:nat | p + w <= e] int(w)) = let
    val n = ordered_digits(d, p, le)
    val q = p + n
in
    if n < 1 then
        None_vt()
    else if n > 9 then
        None_vt()
    else if q + 1 < le then (
        if (ieq(doc_byte_at(d, q), CHAR_DOT) orelse ieq(doc_byte_at(d, q), CHAR_RPAREN))
            andalso is_space_or_tab(doc_byte_at(d, q + 1))
        then
            Some_vt(n + 2)
        else
            None_vt()
    ) else
        None_vt()
end

fun parse_table_delim{tD1:nat}(
    d: &DocText(tD1) >> DocText(tD1),
    parent: int,
    prev: NodeRef,
    ls: int,
    le: int
): NodeRef = doc_node_add(d, KTableDelim, ls, le, parent, prev, 0, 0)

(* The end of the table cell starting at p: the next pipe, or e. *)
fun cell_end_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if ieq(doc_byte_at(d, p), CHAR_PIPE) then
            p
        else
            cell_end_at(d, p + 1, e)
    ) else
        p

(* One cell per step: p is a pipe inside [p, le), the cell ends at or after
   p + 1 and the next step starts there, so le - p falls. *)
fun parse_table_cells_at{t,p,le,col:nat | p <= le; le <= t; t <= DOC_TEXT_MAX; col <= p} .<le-p>. (
    d: &DocText(t) >> DocText(t),
    row: int,
    p: int(p),
    le: int(le),
    prev: NodeRef,
    col: int(col)
): void =
    if p < le then (
        if ieq(doc_byte_at(d, p), CHAR_PIPE) then let
            val m = doc_node_add(d, KMark, p, p + 1, row, prev, 0, 0)
            val cell_st = p + 1
            val cell_en = cell_end_at(d, cell_st, le)
        in
            if cell_en > cell_st then let
                val cell = doc_node_add(d, KTableCell, cell_st, cell_en, row, m, col, 0)
                var sib: NodeRef = ~1
                val () = inl_parse_depth(d, cell, cell_st, cell_en, 0, sib)
                val () = doc_node_close(d, cell, cell_en, cell_st, cell_en)
            in
                parse_table_cells_at(d, row, cell_en, le, cell, col + 1)
            end else
                parse_table_cells_at(d, row, cell_en, le, m, col)
        end else
            ()
    ) else
        ()

fun parse_table_cells{t,p,le,col:nat | p <= le; le <= t; t <= DOC_TEXT_MAX; col <= p}(
    d: &DocText(t) >> DocText(t),
    row: int,
    p: int(p),
    le: int(le),
    prev: NodeRef,
    col: int(col)
): void = parse_table_cells_at(d, row, p, le, prev, col)
