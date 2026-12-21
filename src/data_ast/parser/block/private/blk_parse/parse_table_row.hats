(* A table row node over [ls, le) with the given flags and its cells; the node, or ~1 when the node
   limit stopped it. *)
fun parse_row_flagged{n0,t,ls,le:nat | ls <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    prev: NodeRefOf(n0),
    ls: int(ls),
    le: int(le),
    flags: NodeFlags
):<1> #[n1:nat | n0 <= n1] NodeRefOf(n1) = let
    val r_node = doc_node_add(d, KTableRow, ls, le, parent, prev, 0, flags)
in
    if r_node >= 0 then let
        val () = parse_table_cells(d, r_node, ls, le, ~1, 0)
        val () = doc_node_close(d, r_node, le, ls, le)
    in
        r_node
    end else
        ~1
end

fun parse_header_row{n0,t,ls,le:nat | ls <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    ls: int(ls),
    le: int(le)
):<1> #[n1:nat | n0 <= n1] NodeRefOf(n1) = parse_row_flagged(d, parent, ~1, ls, le, FL_HEADER_ROW)

fun parse_body_row{n0,t,ls,le:nat | ls <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    prev: NodeRefOf(n0),
    ls: int(ls),
    le: int(le)
):<1> #[n1:nat | n0 <= n1] NodeRefOf(n1) = parse_row_flagged(d, parent, prev, ls, le, 0)

fun is_delim_char(b: DocByte):<1> bool =
    ieq(b, CHAR_MINUS)
        orelse ieq(b, CHAR_COLON)
        orelse ieq(b, CHAR_PIPE)
        orelse ieq(b, CHAR_SPACE)
        orelse ieq(b, CHAR_TAB)

fun check_is_delim_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> bool =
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
    c: DocByte
):<1> bool =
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
):<1> bool = check_is_delim_at(d, p, le) andalso has_byte_at(d, p, le, CHAR_MINUS)

(* The table node over ls1 .. tbl_end with its header row and delimiter row: the
   table node and the delimiter node, or ~1 / ~1 when the node limit stopped it. *)
fun table_head{n0,t,a1,b1,a2,b2:nat | a1 <= b1; b1 <= t; a2 <= b2; b2 <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    ls1: int(a1),
    le1: int(b1),
    ls2: int(a2),
    le2: int(b2),
    tbl_end: DocPos
):<1> #[n1:nat | n0 <= n1] @(NodeRefOf(n1), NodeRefOf(n1)) = let
    val t_node = add_root_node(d, KTable, ls1, tbl_end, 0, 0)
in
    if t_node >= 0 then let
        val r1 = parse_header_row(d, t_node, ls1, le1)
        val d1 = parse_table_delim(d, t_node, r1, ls2, le2)
    in
        @(t_node, d1)
    end else
        @(~1, ~1)
end

fun try_heading
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    p: int(p),
    b: DocByte
):<1> #[n1:nat | n0 <= n1] Option_vt(blk_end(cur, t)) =
    if ine(b, CHAR_HASH) then
        None_vt()
    else let
        val hashes = count_char(d, p, le, 35)
    in
        if hashes < 1 then
            None_vt()
        else if hashes > 6 then
            None_vt()
        else if p + hashes >= le orelse is_space_tab_in(d, p + hashes, le) then (
            parse_atx_heading(d, cur, le, p, hashes);
            Some_vt(nxt)
        ) else
            None_vt()
    end

fun try_fence
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: DocByte
):<1> #[n1:nat | n0 <= n1] Option_vt(blk_end(cur, t)) =
    if not(ieq(b, CHAR_BACKTICK) orelse ieq(b, CHAR_TILDE)) then
        None_vt()
    else let
        val fence_n = count_char(d, p, le, b)
    in
        if ige(fence_n, 3) then
            Some_vt(parse_fenced_code(d, cur, le, p, b, fence_n, nxt, len))
        else
            None_vt()
    end

fun try_quote_callout
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: DocByte
):<1> #[n1:nat | n0 <= n1] Option_vt(blk_end(cur, t)) =
    if ieq(b, CHAR_GT) then let
        val c_st = skip_byte(d, p + 1, le, CHAR_SPACE)
    in
        if c_st + 3 < le then (
            if is_callout_head(d, c_st, le) then
                Some_vt(parse_callout_block(d, cur, le, c_st, nxt, len))
            else
                (parse_quote(d, cur, le, p); Some_vt(nxt))
        ) else
            (parse_quote(d, cur, le, p); Some_vt(nxt))
    end else
        None_vt()

fun is_ul_bullet_byte(b: DocByte):<1> bool =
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
fun table_rows{n0,t,s:nat | s <= t; t <= DOC_TEXT_MAX} .<t-s>. (
    d: &DocOf(n0, t) >> DocOf(n1, t),
    t_node: NodeRefOf(n0),
    prev: NodeRefOf(n0),
    st: int(s),
    len: int(t),
    last_le: DocPos
):<1> #[n1:nat | n0 <= n1] [q:nat | s <= q; q <= t] @(DocPos, int(q)) =
    if st >= len then
        @(last_le, st)
    else let
        val le = line_end(d, st)
    in
        if le <= st then
            @(last_le, st)
        else if has_byte_at(d, st, le, CHAR_PIPE) then let
            val next = line_next_lt(d, st, len)
            val r = parse_body_row(d, t_node, prev, st, le)
        in
            if r >= 0 then
                table_rows(d, t_node, r, next, len, le)
            else
                @(le, next)
        end else
            @(last_le, st)
    end

fun table_block_end
    {n0,t,cur,nxt,le,l2:nat |
        cur < nxt;
        nxt < t;
        cur <= le;
        le <= t;
        nxt <= l2;
        l2 <= t;
        t <= DOC_TEXT_MAX
    }
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    l2_le: int(l2)
):<1> #[n1:nat | n0 <= n1] blk_end(cur, t) = let
    val @(t_node, d1) = table_head(d, cur, le, nxt, l2_le, l2_le)
in
    if t_node >= 0 then let
        val body = line_next_lt(d, nxt, len)
        val @(last_le, q) = table_rows(d, t_node, d1, body, len, l2_le)
        val () = doc_node_close(d, t_node, last_le, cur, last_le)
    in
        q
    end else
        nxt
end

fun try_list_or_table
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: DocByte
):<1> #[n1:nat | n0 <= n1] Option_vt(blk_end(cur, t)) =
    if is_ul_bullet_byte(b) then (
        if p + 1 >= le then
            None_vt()
        else if is_space_tab(doc_byte_at(d, p + 1)) then
            (parse_list_item(d, cur, le, p); Some_vt(nxt))
        else
            None_vt()
    ) else if is_ascii_digit(b) then (
        case+ ordered_marker_width(d, p, le) of
        | ~Some_vt(mw) => (parse_list_line(d, cur, le, p, KOl, mw); Some_vt(nxt))
        | ~None_vt() => None_vt()
    ) else if ine(b, CHAR_PIPE) then
        None_vt()
    else if nxt >= len then
        None_vt()
    else let
        val l2_le = line_end(d, nxt)
    in
        if igt(l2_le, 0) andalso is_table_delim_line(d, nxt, l2_le) then
            Some_vt(table_block_end(d, cur, le, nxt, len, l2_le))
        else
            None_vt()
    end

fun try_hr
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    p: int(p),
    b: DocByte
):<1> #[n1:nat | n0 <= n1] Option_vt(blk_end(cur, t)) = let
    val run = count_char(d, p, le, b)
    val rest_blank = is_blank(d, p + run, le)
in
    if (ieq(b, CHAR_MINUS) orelse ieq(b, CHAR_STAR) orelse ieq(b, CHAR_UNDERSCORE))
        andalso ige(run, 3)
        andalso rest_blank
    then
        (parse_hr(d, cur, le); Some_vt(nxt))
    else
        None_vt()
end

(* The lines [nxt, cs - 1) between the two fences of a front matter: none when the closing fence
   follows the opening one, and a refused node (~1, the last child is forgotten) when they hold only
   an empty line. *)
fun frontmatter_raw{n0,t,nxt,cs:nat | 1 <= nxt; nxt <= cs; cs <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    fm: NodeRefOf(n0),
    mark: NodeRefOf(n0),
    nxt: int(nxt),
    cs: int(cs)
):<1> #[n1:nat | n0 <= n1] NodeRefOf(n1) =
    if cs > nxt then
        doc_node_add(d, KRaw, nxt, cs - 1, fm, mark, 0, 0)
    else
        mark

(* The children of the front matter node: the opening fence, the lines, the closing fence [cs, ce). *)
fun frontmatter_fill
    {n0,t,nxt,cs,ce:nat | 1 <= nxt; nxt <= cs; cs <= ce; ce <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    fm: NodeRefOf(n0),
    nxt: int(nxt),
    cs: int(cs),
    ce: int(ce)
):<1> #[n1:nat | n0 <= n1] void =
    if fm >= 0 then let
        val m1 = doc_node_add(d, KMark, 0, 3, fm, ~1, 0, FL_LINE_HIDDEN)
        val raw = frontmatter_raw(d, fm, m1, nxt, cs)
        (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
        val _ = doc_node_add(d, KMark, cs, ce, fm, raw, 0, FL_LINE_HIDDEN)
    in
        doc_node_close(d, fm, ce, nxt, cs - 1)
    end else
        ()

fun try_frontmatter
    {n0,t,cur,nxt,le:nat | cur < nxt; nxt <= t; cur <= le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t)
):<1> #[n1:nat | n0 <= n1] Option_vt(blk_end(cur, t)) =
    if ieq(cur, 0)
        andalso ige(le, 3)
        andalso is_byte_in(d, 0, le, CHAR_MINUS)
        andalso is_byte_in(d, 1, le, CHAR_MINUS)
        andalso is_byte_in(d, 2, le, CHAR_MINUS)
    then (
        case+ find_close_fence_at(d, nxt, len, 45, 3) of
        | ~Some_vt(@(cs, ce)) => let
                val fm = add_root_node(d, KFm, 0, ce, 0, 0)
                val () = frontmatter_fill(d, fm, nxt, cs, ce)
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
):<1> Option_vt([q:int | p <= q; q + 2 <= e] int(q)) =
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
):<1> Option_vt([q:int | p <= q; q + 2 <= e] int(q)) = find_fndef_colon_at(d, p, le)

fun parse_footnote_body{n0,t,s,f:nat | s <= f; f <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    start: int(s),
    finish: int(f),
    previous: NodeRefOf(n0)
):<1> #[n1:nat | n0 <= n1] void = let
    val paragraph = doc_node_add(d, KPara, start, finish, parent, previous, 0, 0)
in
    fill_inline(d, paragraph, start, finish)
end

(* The children of a footnote definition: its mark [p, mark_en), "[^id]:", and its paragraph. *)
fun fndef_fill{n0,t,p,m,le:nat | m <= le; le <= t; t <= DOC_TEXT_MAX; p <= m}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    fnd: NodeRefOf(n0),
    p: int(p),
    mark_en: int(m),
    le: int(le)
):<1> #[n1:nat | n0 <= n1] void =
    if fnd >= 0 then let
        val fn_node = doc_node_add(d, KFn, p, mark_en, fnd, ~1, 0, 0)
        val c_st = skip_space_tab(d, mark_en, le)
        val () = parse_footnote_body(d, fnd, c_st, le, fn_node)
    in
        doc_node_close(d, fnd, le, c_st, le)
    end else
        ()

fun try_fndef_at
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p + 1 < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    p: int(p)
):<1> #[n1:nat | n0 <= n1] Option_vt(blk_end(cur, t)) =
    case+ find_fndef_colon(d, p + 2, le) of
    | ~Some_vt(colon) => let
            val fnd = add_root_node(d, KFndef, cur, le, 0, 0)
            val () = fndef_fill(d, fnd, p, colon + 2, le)
        in
            Some_vt(nxt)
        end
    | ~None_vt() => None_vt()

fun try_fndef
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    p: int(p),
    b: DocByte
):<1> #[n1:nat | n0 <= n1] Option_vt(blk_end(cur, t)) =
    if ine(b, CHAR_LBRACKET) then
        None_vt()
    else if p + 1 >= le then
        None_vt()
    else if ieq(doc_byte_at(d, p + 1), CHAR_CARET) then
        try_fndef_at(d, cur, le, nxt, p)
    else
        None_vt()

(* The end of [p, e) without its trailing blanks. *)
fun trimmed_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> [q:nat | p <= q; q <= e] int(q) =
    if e > p then (
        if is_space_tab(doc_byte_at(d, e - 1)) then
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
):<1> [l:nat | l <= 2] int(l) =
    if p >= le then
        0
    else let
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
    end

(* The children of a setext heading: the text [p, le) and the hidden underline [ul_st, ul_en). *)
fun setext_fill{n0,t,p,le:nat | p <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    h: NodeRefOf(n0),
    p: int(p),
    le: int(le),
    ul_st: DocPos,
    ul_en: DocPos
):<1> #[n1:nat | n0 <= n1] void =
    if h >= 0 then let
        var sib: NodeRef
        val () = sib := ~1
        val () = inl_parse_depth(d, h, p, le, 0, sib)
        (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
        val _ = doc_node_add(d, KMark, ul_st, ul_en, h, sib, 0, FL_LINE_HIDDEN)
    in
        doc_node_close(d, h, ul_en, p, le)
    end else
        ()

(* The text line [p, le) followed by an underline line is a heading of level 1 ("=")
   or 2 ("-"): the node spans both lines, the underline is its hidden mark. *)
fun try_setext
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p)
):<1> #[n1:nat | n0 <= n1] Option_vt(blk_end(cur, t)) =
    if nxt >= len then
        None_vt()
    else let
        val l2_le = line_end(d, nxt)
        var cols: IndentCols = 0
        val p2 = indent_cols(d, nxt, l2_le, cols)
        val level = (
            if cols <= 3 then
                setext_level(d, p2, l2_le)
            else
                0
        ): [l:nat | l <= 2] int(l)
    in
        if level >= 1 then let
            val h = add_root_node(d, heading_kind(level), cur, l2_le, level, FL_SETEXT)
            val () = setext_fill(d, h, p, le, p2, l2_le)
        in
            Some_vt(line_next_lt(d, nxt, len))
        end else
            None_vt()
    end

fun id_end_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> [q:nat | p <= q; q <= e] int(q) =
    if p >= e then
        p
    else if is_block_id_byte(doc_byte_at(d, p)) then
        id_end_at(d, p + 1, e)
    else
        p

(* A block id alone on its line ("^name"): a paragraph holding only the hidden id. *)
fun try_block_id
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    p: int(p),
    b: DocByte
):<1> #[n1:nat | n0 <= n1] Option_vt(blk_end(cur, t)) =
    if ine(b, CHAR_CARET) then
        None_vt()
    else let
        val q = id_end_at(d, p + 1, le)
    in
        if q > p + 1 andalso is_blank(d, q, le) then let
            val para = add_root_node(d, KPara, cur, q, 0, 0)
            val () =
                if para >= 0 then let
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
    end

(* Do the two bytes before e inside [p, e) repeat ch? Only when the range holds the two. *)
fun ends_with_pair{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: DocByte
):<1> [b:bool | ~b || p + 2 <= e] bool(b) =
    if e < p + 2 then
        false
    else if ine(doc_byte_at(d, e - 2), ch) then
        false
    else if ieq(doc_byte_at(d, e - 1), ch) then
        true
    else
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
    ch: DocByte
):<1> Option_vt(PairAt(cur, t)) =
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
fun block_raw_lines_at{n0,t,from,cs:nat | from <= t; cs <= t; t <= DOC_TEXT_MAX} .<t-from>. (
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    prev: NodeRefOf(n0),
    from: int(from),
    cs: int(cs),
    len: int(t),
    flags: NodeFlags
):<1> #[n1:nat | n0 <= n1] NodeRefOf(n1) =
    if from >= len then
        prev
    else if from < cs then let
        val le = line_end_at(d, from, from, len)
        val after = line_next_lt(d, from, len)
        val te = trimmed_end_at(d, from, le)
        val last = add_unless_empty(d, KRaw, from, te, parent, prev, flags)
    in
        block_raw_lines_at(d, parent, last, after, cs, len, flags)
    end else
        prev

(* A block between two marker lines: its kind, and the flags of the node, of the opening mark,
   and of the lines down to the closing mark. *)
typedef MarkerLook = @{
    kind = NodeKind,
    node = NodeFlags,
    open_mark = NodeFlags,
    lines = NodeFlags
}

(* "%%" is a comment, hidden in the reading view; "$$" is a formula. *)
fun marker_look(ch: DocByte):<1> MarkerLook =
    if ieq(ch, CHAR_PERCENT) then
        @{
            kind = KDirective,
            node = FL_READ_HIDDEN,
            open_mark = FL_LINE_HIDDEN + FL_READ_HIDDEN,
            lines = FL_LINE_HIDDEN + FL_READ_HIDDEN
        }
    else
        @{kind = KMathb, node = 0, open_mark = 0, lines = FL_LINE_HIDDEN}

(* "%%" alone on a line opens a comment that ends at the next line ending in "%%";
   "$$" opens a display math block that ends at the next line ending in "$$" when
   the opening line holds no closing pair. Both are one node with a child per line. *)
fun marker_block
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p + 2 <= le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    ch: DocByte
):<1> #[n1:nat | n0 <= n1] Option_vt(blk_end(cur, t)) = let
    val is_comment = ieq(ch, CHAR_PERCENT)
    val open_end = trimmed_end_at(d, p + 2, le)
    val alone = ieq(open_end, p + 2)
    val look = marker_look(ch)
in
    (* text after the opening pair: not a comment block, and not a formula closed on its line *)
    if not(alone) andalso (is_comment orelse ends_with_pair(d, p + 2, open_end, ch)) then
        None_vt()
    else
        case+ find_pair_line_at(d, nxt, len, ch) of
        | ~None_vt() => None_vt()
        | ~Some_vt(@(cs, c_pair, c_end)) => let
                val node = add_root_node(d, look.kind, p, c_end, 0, look.node)
                val () =
                    if node >= 0 then let
                        val m1 = doc_node_add(d, KMark, p, p + 2, node, ~1, 0, look.open_mark)
                        val first = add_unless_empty(d, KRaw, p + 2, open_end, node, m1, 0)
                        val mid = block_raw_lines_at(d, node, first, nxt, cs, len, look.lines)
                        val pre = add_unless_empty(d, KRaw, cs, c_pair, node, mid, look.lines)
                        (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
                        val _ = doc_node_add(d, KMark, c_pair, c_end, node, pre, 0, look.lines)
                    in
                        doc_node_close(d, node, c_end, p + 2, c_pair)
                    end else
                        ()
            in
                Some_vt(line_next_lt(d, cs, len))
            end
end

fun try_marker_block
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: DocByte
):<1> #[n1:nat | n0 <= n1] Option_vt(blk_end(cur, t)) =
    if not(ieq(b, CHAR_PERCENT) orelse ieq(b, CHAR_DOLLAR)) then
        None_vt()
    else if p + 2 > le then
        None_vt()
    else if ieq(doc_byte_at(d, p + 1), b) then
        marker_block(d, cur, le, nxt, len, p, b)
    else
        None_vt()

(* Every line is some block: the paragraph is the last resort, so a dispatch
   never declines and always ends past cur (the type). *)
fun dispatch_plain_block
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: DocByte
):<1> #[n1:nat | n0 <= n1] blk_end(cur, t) =
    case+ try_list_or_table(d, cur, le, nxt, len, p, b) of
    | ~Some_vt(q) => q
    | ~None_vt() =>
        case+ try_fndef(d, cur, le, nxt, p, b) of
        | ~Some_vt(q) => q
        | ~None_vt() =>
            case+ try_hr(d, cur, le, nxt, p, b) of
            | ~Some_vt(q) => q
            | ~None_vt() =>
                case+ try_marker_block(d, cur, le, nxt, len, p, b) of
                | ~Some_vt(q) => q
                | ~None_vt() =>
                    case+ try_block_id(d, cur, le, nxt, p, b) of
                    | ~Some_vt(q) => q
                    | ~None_vt() =>
                        case+ try_setext(d, cur, le, nxt, len, p) of
                        | ~Some_vt(q) => q
                        | ~None_vt() => (parse_para_line(d, cur, le); nxt)

fun dispatch_fenced_block
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: DocByte
):<1> #[n1:nat | n0 <= n1] blk_end(cur, t) =
    case+ try_fence(d, cur, le, nxt, len, p, b) of
    | ~Some_vt(q) => q
    | ~None_vt() =>
        case+ try_quote_callout(d, cur, le, nxt, len, p, b) of
        | ~Some_vt(q) => q
        | ~None_vt() => dispatch_plain_block(d, cur, le, nxt, len, p, b)

fun dispatch_heading
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: DocByte
):<1> #[n1:nat | n0 <= n1] blk_end(cur, t) =
    case+ try_heading(d, cur, le, nxt, p, b) of
    | ~Some_vt(q) => q
    | ~None_vt() => dispatch_fenced_block(d, cur, le, nxt, len, p, b)

(* b is the byte at p, a position inside the line (the caller read it). *)
fun dispatch_line
    {n0,t,cur,nxt,p,le:nat | cur < nxt; nxt <= t; cur <= p; p < le; le <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    cur: int(cur),
    le: int(le),
    nxt: int(nxt),
    len: int(t),
    p: int(p),
    b: DocByte
):<1> #[n1:nat | n0 <= n1] blk_end(cur, t) =
    if ieq(cur, 0) then (
        case+ try_frontmatter(d, cur, le, nxt, len) of
        | ~Some_vt(q) => q
        | ~None_vt() => dispatch_heading(d, cur, le, nxt, len, p, b)
    ) else
        dispatch_heading(d, cur, le, nxt, len, p, b)
