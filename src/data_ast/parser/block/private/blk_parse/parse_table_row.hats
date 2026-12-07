(* A table row node over [ls, le) with the given flags and its cells; the node, or ~1 when the node
   limit stopped it. *)
fun parse_row_flagged{t,ls,le:nat | ls <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    prev: NodeRef,
    ls: int(ls),
    le: int(le),
    flags: int
): NodeRef = let
    val r_node = doc_node_add(d, KTableRow, ls, le, parent, prev, 0, flags)
in
    if ige(r_node, 0) then let
        val () = parse_table_cells(d, r_node, ls, le, ~1, 0)
        val () = doc_node_close(d, r_node, le, ls, le)
    in
        r_node
    end else
        ~1
end

fun parse_header_row{t,ls,le:nat | ls <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    ls: int(ls),
    le: int(le)
): NodeRef = parse_row_flagged(d, parent, ~1, ls, le, FL_HEADER_ROW)

fun parse_body_row{t,ls,le:nat | ls <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    prev: NodeRef,
    ls: int(ls),
    le: int(le)
): NodeRef = parse_row_flagged(d, parent, prev, ls, le, 0)

fun is_delim_char(b: int): bool =
    ieq(b, CHAR_MINUS)
        orelse ieq(b, CHAR_COLON)
        orelse ieq(b, CHAR_PIPE)
        orelse ieq(b, CHAR_SPACE)
        orelse ieq(b, CHAR_TAB)

fun check_is_delim_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): bool =
    if p < e then (
        if is_delim_char(doc_byte_at(d, p)) then
            check_is_delim_at(d, p + 1, e)
        else
            false
    ) else
        true

fun has_byte_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    c: int
): bool =
    if p < e then (
        if ieq(doc_byte_at(d, p), c) then
            true
        else
            has_byte_at(d, p + 1, e, c)
    ) else
        false

(* A delimiter row (GFM): only '-', ':', '|' and blanks, with at least one '-'.
   An empty or blank line is not one: it ends a table, it never starts one. *)
fun is_table_delim_line{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): bool = check_is_delim_at(d, p, le) andalso has_byte_at(d, p, le, CHAR_MINUS)

(* The table node over ls1 .. tbl_end with its header row and delimiter row: the
   table node and the delimiter node, or ~1 / ~1 when the node limit stopped it. *)
fun table_head{t,a1,b1,a2,b2:nat | a1 <= b1; b1 <= t; a2 <= b2; b2 <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    ls1: int(a1),
    le1: int(b1),
    ls2: int(a2),
    le2: int(b2),
    tbl_end: int
): @(NodeRef, NodeRef) = let
    val t_node = add_child_node(d, stk, KTable, ls1, tbl_end, 0, 0)
in
    if ige(t_node, 0) then let
        val r1 = parse_header_row(d, t_node, ls1, le1)
        val d1 = parse_table_delim(d, t_node, r1, ls2, le2)
    in
        @(t_node, d1)
    end else
        @(~1, ~1)
end

fun try_heading
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    p: int(p),
    b: int
): Option_vt(blk_end(cur, t)) =
    if ieq(b, CHAR_HASH) then let
        val hashes = count_char(d, p, le, 35)
    in
        if ige(hashes, 1)
            andalso ile(hashes, 6)
            andalso (p + hashes >= le orelse is_space_tab_in(d, p + hashes, le))
        then (
            parse_atx_heading(d, stk, cur, le, p, hashes);
            Some_vt(nxt)
        ) else
            None_vt()
    end else
        None_vt()

fun try_fence
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: int
): Option_vt(blk_end(cur, t)) =
    if ieq(b, CHAR_BACKTICK) orelse ieq(b, CHAR_TILDE) then let
        val fence_n = count_char(d, p, le, b)
    in
        if ige(fence_n, 3) then
            Some_vt(parse_fenced_code(d, stk, cur, le, p, b, fence_n, nxt, len))
        else
            None_vt()
    end else
        None_vt()

fun try_quote_callout
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: int
): Option_vt(blk_end(cur, t)) =
    if ieq(b, CHAR_GT) then let
        val c_st = skip_byte(d, p + 1, le, CHAR_SPACE)
    in
        if c_st + 3 < le then (
            if is_callout_head(d, c_st, le) then
                Some_vt(parse_callout_block(d, stk, cur, le, c_st, nxt, len))
            else
                (parse_quote(d, stk, cur, le, p); Some_vt(nxt))
        ) else
            (parse_quote(d, stk, cur, le, p); Some_vt(nxt))
    end else
        None_vt()

fun is_ul_bullet_byte(b: int): bool =
    ieq(b, CHAR_MINUS) orelse ieq(b, CHAR_STAR) orelse ieq(b, CHAR_PLUS)

(* A table: this line, a delimiter line (at nxt) and, when there is one, a body
   line. The table ends after the last line it took: that line starts at or
   after nxt and the line after it starts strictly later (line_next_lt), so the
   result is past cur. A table node that could not be added leaves the line
   to the next step (nxt). *)
(* The body rows: every following line that is not blank and holds a pipe (a
   blank line or a line without a pipe ends the table). Returns the end of the
   last row and the start of the first line after the table; each step moves
   to a later line, so t - s falls. *)
fun table_rows{t,s:nat | s <= t; t <= DOC_TEXT_MAX} .<t-s>. (
    d: &DocText(t) >> DocText(t),
    t_node: int,
    prev: NodeRef,
    st: int(s),
    len: int(t),
    last_le: int
): [q:nat | s <= q; q <= t] @(int, int(q)) =
    if st < len then let
        val le = line_end(d, st)
    in
        if le > st then (
            if has_byte_at(d, st, le, CHAR_PIPE) then let
                val next = line_next_lt(d, st, len)
                val r = parse_body_row(d, t_node, prev, st, le)
            in
                if ige(r, 0) then
                    table_rows(d, t_node, r, next, len, le)
                else
                    @(le, next)
            end else
                @(last_le, st)
        ) else
            @(last_le, st)
    end else
        @(last_le, st)

fun table_block_end
    {t,cur,nxt,le,l2:nat |
        cur < nxt;
        nxt < t;
        cur <= le;
        le <= t;
        nxt <= l2;
        l2 <= t;
        t <= DOC_TEXT_MAX
    }
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    l2_le: int(l2)
): blk_end(cur, t) = let
    val @(t_node, d1) = table_head(d, stk, cur, le, nxt, l2_le, l2_le)
in
    if ige(t_node, 0) then let
        val body = line_next_lt(d, nxt, len)
        val @(last_le, q) = table_rows(d, t_node, d1, body, len, l2_le)
        val () = doc_node_close(d, t_node, last_le, cur, last_le)
    in
        q
    end else
        nxt
end

fun try_list_or_table
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: int
): Option_vt(blk_end(cur, t)) =
    if is_ul_bullet_byte(b) then (
        if p + 1 < le then (
            if is_space_or_tab(doc_byte_at(d, p + 1)) then
                (parse_list_item(d, stk, cur, le, p); Some_vt(nxt))
            else
                None_vt()
        ) else
            None_vt()
    ) else if is_ascii_digit(b) then (
        case+ ordered_marker_width(d, p, le) of
        | ~Some_vt(mw) => (parse_list_line(d, stk, cur, le, p, KOl, mw); Some_vt(nxt))
        | ~None_vt() => None_vt()
    ) else if ieq(b, CHAR_PIPE) then (
        if nxt < len then let
            val l2_le = line_end(d, nxt)
        in
            if igt(l2_le, 0) andalso is_table_delim_line(d, nxt, l2_le) then
                Some_vt(table_block_end(d, stk, cur, le, nxt, len, l2_le))
            else
                None_vt()
        end else
            None_vt()
    ) else
        None_vt()

fun try_hr{t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    p: int(p),
    b: int
): Option_vt(blk_end(cur, t)) = let
    val run = count_char(d, p, le, b)
    val rest_blank = is_blank(d, p + run, le)
in
    if (ieq(b, CHAR_MINUS) orelse ieq(b, CHAR_STAR) orelse ieq(b, CHAR_UNDERSCORE))
        andalso ige(run, 3)
        andalso rest_blank
    then
        (parse_hr(d, stk, cur, le); Some_vt(nxt))
    else
        None_vt()
end

fun try_frontmatter{t,cur,nxt,le:nat | cur < nxt; nxt <= t; cur <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t)
): Option_vt(blk_end(cur, t)) =
    if ieq(cur, 0)
        andalso ige(le, 3)
        andalso is_byte_in(d, 0, le, CHAR_MINUS)
        andalso is_byte_in(d, 1, le, CHAR_MINUS)
        andalso is_byte_in(d, 2, le, CHAR_MINUS)
    then (
        case+ find_close_fence_at(d, nxt, len, 45, 3) of
        | ~Some_vt(@(cs, ce)) => let
                val fm = add_child_node(d, stk, KFm, 0, ce, 0, 0)
                val () =
                    if ige(fm, 0) then let
                        val m1 = doc_node_add(d, KMark, 0, 3, fm, ~1, 0, FL_LINE_HIDDEN)
                        val raw = (
                            if igt(cs, nxt) then
                                doc_node_add(d, KRaw, nxt, cs - 1, fm, m1, 0, 0)
                            else
                                m1
                        )
                        (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
                        val _ = doc_node_add(d, KMark, cs, ce, fm, raw, 0, FL_LINE_HIDDEN)
                        val () = doc_node_close(d, fm, ce, nxt, cs - 1)
                    in
                    end else
                        ()
            in
                Some_vt(line_next_lt(d, cs, len))
            end
        | ~None_vt() => None_vt()
    ) else
        None_vt()

(* The position of the first "]:" in [p, e), or ~1: the pair needs two bytes. *)
fun find_fndef_colon_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): Option_vt([q:int | p <= q; q + 2 <= e] int(q)) =
    if p + 1 < e then (
        if ieq(doc_byte_at(d, p), CHAR_RBRACKET) andalso ieq(doc_byte_at(d, p + 1), CHAR_COLON) then
            Some_vt(p)
        else
            find_fndef_colon_at(d, p + 1, e)
    ) else
        None_vt()

fun find_fndef_colon{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): Option_vt([q:int | p <= q; q + 2 <= e] int(q)) = find_fndef_colon_at(d, p, le)

fun parse_footnote_body{t,s,f:nat | s <= f; f <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    start: int(s),
    finish: int(f),
    previous: NodeRef
): void = let
    val paragraph = doc_node_add(d, KPara, start, finish, parent, previous, 0, 0)
in
    if ige(paragraph, 0) then let
        var sibling: NodeRef = ~1
        val () = inl_parse_depth(d, paragraph, start, finish, 0, sibling)
        val () = doc_node_close(d, paragraph, finish, start, finish)
    in
    end else
        ()
end

fun try_fndef_at
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p + 1 < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    p: int(p)
): Option_vt(blk_end(cur, t)) =
    case+ find_fndef_colon(d, p + 2, le) of
    | ~Some_vt(colon) => let
            val fnd = add_child_node(d, stk, KFndef, cur, le, 0, 0)
            val () =
                if ige(fnd, 0) then let
                    val fn_mark_en = colon + 2
                    val fn_node = doc_node_add(d, KFn, p, fn_mark_en, fnd, ~1, 0, 0)
                    val c_st = skip_space_tab(d, fn_mark_en, le)
                    val () = parse_footnote_body(d, fnd, c_st, le, fn_node)
                    val () = doc_node_close(d, fnd, le, c_st, le)
                in
                end else
                    ()
        in
            Some_vt(nxt)
        end
    | ~None_vt() => None_vt()

fun try_fndef
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    p: int(p),
    b: int
): Option_vt(blk_end(cur, t)) =
    if ieq(b, CHAR_LBRACKET) then (
        if p + 1 < le then (
            if ieq(doc_byte_at(d, p + 1), CHAR_CARET) then
                try_fndef_at(d, stk, cur, le, nxt, p)
            else
                None_vt()
        ) else
            None_vt()
    ) else
        None_vt()

(* The end of [p, e) without its trailing blanks. *)
fun trimmed_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
    if e > p then (
        if is_space_or_tab(doc_byte_at(d, e - 1)) then
            trimmed_end_at(d, p, e - 1)
        else
            e
    ) else
        p

(* A setext underline (at most three columns of indent, then a run of "=" or of
   at least two "-", then blanks): 1 for "=", 2 for "-", else 0. *)
fun setext_level{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): int =
    if p < le then let
        val b = doc_byte_at(d, p)
        val run = count_char(d, p, le, b)
    in
        if is_blank(d, p + run, le) then (
            if ieq(b, CHAR_EQUAL) then
                1
            else if ieq(b, CHAR_MINUS) andalso ige(run, 2) then
                2
            else
                0
        ) else
            0
    end else
        0

(* The text line [p, le) followed by an underline line is a heading of level 1 ("=")
   or 2 ("-"): the node spans both lines, the underline is its hidden mark. *)
fun try_setext
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p)
): Option_vt(blk_end(cur, t)) =
    if nxt < len then let
        val l2_le = line_end(d, nxt)
        var cols: int = 0
        val p2 = indent_cols(d, nxt, l2_le, cols)
        val level = (
            if ile(cols, 3) then
                setext_level(d, p2, l2_le)
            else
                0
        )
    in
        if ige(level, 1) then let
            val h = add_child_node(d, stk, heading_kind(level), cur, l2_le, level, FL_SETEXT)
            val () =
                if ige(h, 0) then let
                    var sib: NodeRef = ~1
                    val () = inl_parse_depth(d, h, p, le, 0, sib)
                    (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
                    val _ = doc_node_add(d, KMark, p2, l2_le, h, sib, 0, FL_LINE_HIDDEN)
                in
                    doc_node_close(d, h, l2_le, p, le)
                end else
                    ()
        in
            Some_vt(line_next_lt(d, nxt, len))
        end else
            None_vt()
    end else
        None_vt()

fun is_id_byte(b: int): bool =
    (ige(b, CHAR_LOWER_A) andalso ile(b, CHAR_LOWER_A + 25))
        orelse (ige(b, CHAR_UPPER_A) andalso ile(b, CHAR_UPPER_Z))
        orelse is_ascii_digit(b)
        orelse ieq(b, CHAR_MINUS)

fun id_end_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if is_id_byte(doc_byte_at(d, p)) then
            id_end_at(d, p + 1, e)
        else
            p
    ) else
        p

(* A block id alone on its line ("^name"): a paragraph holding only the hidden id. *)
fun try_block_id
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    p: int(p),
    b: int
): Option_vt(blk_end(cur, t)) =
    if ieq(b, CHAR_CARET) then let
        val q = id_end_at(d, p + 1, le)
    in
        if q > p + 1 andalso is_blank(d, q, le) then let
            val para = add_child_node(d, stk, KPara, cur, q, 0, 0)
            val () =
                if ige(para, 0) then let
                    (* The only child: nothing links after it; a refusal is in doc_parse_status. *)
                    val _ = doc_node_add(
                        d,
                        KBlockId,
                        p,
                        q,
                        para,
                        ~1,
                        0,
                        FL_LINE_HIDDEN + FL_READ_HIDDEN
                    )
                in
                    doc_node_close(d, para, q, p, q)
                end else
                    ()
        in
            Some_vt(nxt)
        end else
            None_vt()
    end else
        None_vt()

(* Do the two bytes before e inside [p, e) repeat ch? Only when the range holds the two. *)
fun ends_with_pair{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: int
): [b:bool | ~b || p + 2 <= e] bool(b) =
    if e >= p + 2 then (
        if ieq(doc_byte_at(d, e - 2), ch) then (
            if ieq(doc_byte_at(d, e - 1), ch) then
                true
            else
                false
        ) else
            false
    ) else
        false

(* The line found: its start cs, the position pr of the closing pair and the end en of its text,
   cur <= cs < t, cs <= pr, pr + 2 = en <= t. *)
typedef PairAt(cur:int,t:int) =
    [cs,pr,en:int | cur <= cs; cs < t; cs <= pr; pr + 2 == en; en <= t] @(int(cs), int(pr), int(en))

(* The first line at or after cur whose text ends with the two bytes ch ch. *)
fun find_pair_line_at{n,t,cur:nat | cur <= t; t <= DOC_TEXT_MAX} .<t-cur>. (
    d: !DocOf(n, t),
    cur: int(cur),
    len: int(t),
    ch: int
): Option_vt(PairAt(cur, t)) =
    if cur < len then let
        val le = line_end_at(d, cur, cur, len)
        val nxt = line_next_lt(d, cur, len)
        val te = trimmed_end_at(d, cur, le)
    in
        if ends_with_pair(d, cur, te, ch) then
            Some_vt(@(cur, te - 2, te))
        else
            find_pair_line_at(d, nxt, len, ch)
    end else
        None_vt()

(* One hidden raw node per non-blank line of [from, cs): a block's continuation
   lines each start a node, which is how a read view collapses them. *)
fun block_raw_lines_at{t,from,cs:nat | from <= t; cs <= t; t <= DOC_TEXT_MAX} .<t-from>. (
    d: &DocText(t) >> DocText(t),
    parent: int,
    prev: NodeRef,
    from: int(from),
    cs: int(cs),
    len: int(t),
    flags: int
): NodeRef =
    if from < len then (
        if from < cs then let
            val le = line_end_at(d, from, from, len)
            val after = line_next_lt(d, from, len)
            val te = trimmed_end_at(d, from, le)
            val node = (
                if te > from then
                    doc_node_add(d, KRaw, from, te, parent, prev, 0, flags)
                else
                    ~1
            )
        in
            block_raw_lines_at(
                d,
                parent,
                (if ige(node, 0) then node else prev),
                after,
                cs,
                len,
                flags
            )
        end else
            prev
    ) else
        prev

(* "%%" alone on a line opens a comment that ends at the next line ending in "%%";
   "$$" opens a display math block that ends at the next line ending in "$$" when
   the opening line holds no closing pair. Both are one node with a child per line. *)
fun marker_block
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p + 2 <= le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    ch: int
): Option_vt(blk_end(cur, t)) = let
    val is_comment = ieq(ch, CHAR_PERCENT)
    val open_end = trimmed_end_at(d, p + 2, le)
    val alone = ieq(open_end, p + 2)
in
    if is_comment andalso not(alone) then
        None_vt()
    else if (not(is_comment)) andalso (not(alone)) andalso ends_with_pair(d, p + 2, open_end, ch)
    then
        None_vt()
    else (
        case+ find_pair_line_at(d, nxt, len, ch) of
        | ~None_vt() => None_vt()
        | ~Some_vt(@(cs, c_pair, c_end)) => let
                val hide = (
                    if is_comment then
                        FL_LINE_HIDDEN + FL_READ_HIDDEN
                    else
                        FL_LINE_HIDDEN
                )
                val body = (
                    if is_comment then
                        FL_LINE_HIDDEN + FL_READ_HIDDEN
                    else
                        FL_LINE_HIDDEN
                )
                val kind = (if is_comment then KDirective else KMathb)
                val node = add_child_node(
                    d,
                    stk,
                    kind,
                    p,
                    c_end,
                    0,
                    (if is_comment then FL_READ_HIDDEN else 0)
                )
                val () =
                    if ige(node, 0) then let
                        val m1 = doc_node_add(
                            d,
                            KMark,
                            p,
                            p + 2,
                            node,
                            ~1,
                            0,
                            (if is_comment then hide else 0)
                        )
                        val first = (
                            if (not(is_comment)) andalso open_end > p + 2 then
                                doc_node_add(d, KRaw, p + 2, open_end, node, m1, 0, 0)
                            else
                                m1
                        )
                        val mid = block_raw_lines_at(d, node, first, nxt, cs, len, body)
                        val pre = (
                            if c_pair > cs then
                                doc_node_add(d, KRaw, cs, c_pair, node, mid, 0, body)
                            else
                                mid
                        )
                        (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
                        val _ = doc_node_add(d, KMark, c_pair, c_end, node, pre, 0, hide)
                    in
                        doc_node_close(d, node, c_end, p + 2, c_pair)
                    end else
                        ()
            in
                Some_vt(line_next_lt(d, cs, len))
            end
    )
end

fun try_marker_block
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: int
): Option_vt(blk_end(cur, t)) =
    if ieq(b, CHAR_PERCENT) orelse ieq(b, CHAR_DOLLAR) then (
        if p + 2 <= le then (
            if ieq(doc_byte_at(d, p + 1), b) then
                marker_block(d, stk, cur, le, nxt, len, p, b)
            else
                None_vt()
        ) else
            None_vt()
    ) else
        None_vt()

(* Every line is some block: the paragraph is the last resort, so a dispatch
   never declines and always ends past cur (the type). *)
fun dispatch_plain_block
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: int
): blk_end(cur, t) =
    case+ try_list_or_table(d, stk, cur, le, nxt, len, p, b) of
    | ~Some_vt(q) => q
    | ~None_vt() => (
            case+ try_fndef(d, stk, cur, le, nxt, p, b) of
            | ~Some_vt(q) => q
            | ~None_vt() => (
                    case+ try_hr(d, stk, cur, le, nxt, p, b) of
                    | ~Some_vt(q) => q
                    | ~None_vt() => (
                            case+ try_marker_block(d, stk, cur, le, nxt, len, p, b) of
                            | ~Some_vt(q) => q
                            | ~None_vt() => (
                                    case+ try_block_id(d, stk, cur, le, nxt, p, b) of
                                    | ~Some_vt(q) => q
                                    | ~None_vt() => (
                                            case+ try_setext(d, stk, cur, le, nxt, len, p) of
                                            | ~Some_vt(q) => q
                                            | ~None_vt() => (parse_para_line(d, stk, cur, le); nxt)
                                        )
                                )
                        )
                )
        )

fun dispatch_fenced_block
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: int
): blk_end(cur, t) =
    case+ try_fence(d, stk, cur, le, nxt, len, p, b) of
    | ~Some_vt(q) => q
    | ~None_vt() => (
            case+ try_quote_callout(d, stk, cur, le, nxt, len, p, b) of
            | ~Some_vt(q) => q
            | ~None_vt() => dispatch_plain_block(d, stk, cur, le, nxt, len, p, b)
        )

fun dispatch_heading
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: int
): blk_end(cur, t) =
    case+ try_heading(d, stk, cur, le, nxt, p, b) of
    | ~Some_vt(q) => q
    | ~None_vt() => dispatch_fenced_block(d, stk, cur, le, nxt, len, p, b)

(* b is the byte at p, a position inside the line (the caller read it). *)
fun dispatch_line
    {t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: int
): blk_end(cur, t) =
    if ieq(cur, 0) then (
        case+ try_frontmatter(d, stk, cur, le, nxt, len) of
        | ~Some_vt(q) => q
        | ~None_vt() => dispatch_heading(d, stk, cur, le, nxt, len, p, b)
    ) else
        dispatch_heading(d, stk, cur, le, nxt, len, p, b)

(* Resync table: entry m of n holds (start, old index) at words 2m and 2m+1;
   8n <= c bytes, checked once where the table is opened (blk_parse_until). *)
fun resync_word{c,n:nat | 8 * n <= c; c <= SZ_MAX}{m:nat | m < n}{f:nat | f < 2}(
    resync: !BufN(c),
    count: int(n),
    m: int(m),
    field: int(f)
): I32 = bufn_get32(resync, 2 * m + field)

(* Binary search over entries lo..hi (static, hi < n); the candidate count
   hi+1-lo strictly shrinks, and mid stays inside the table by construction. *)
fun bsearch_resync_range
    {c,n:nat | 8 * n <= c; c <= SZ_MAX}
    {lo,hi:int | 0 <= lo; lo <= hi + 1; hi < n}
    .<hi+1-lo>.
(resync: !BufN(c), nres: int(n), target: int, lo: int(lo), hi: int(hi)): NodeRef =
    if lo > hi then
        ~1
    else let
        val mid = lo + (hi - lo) / 2
        val st = resync_word(resync, nres, mid, 0)
    in
        if ieq(st, target) then
            node_ref_of(resync_word(resync, nres, mid, 1))
        else if ilt(st, target) then
            bsearch_resync_range(resync, nres, target, mid + 1, hi)
        else
            bsearch_resync_range(resync, nres, target, lo, mid - 1)
    end
