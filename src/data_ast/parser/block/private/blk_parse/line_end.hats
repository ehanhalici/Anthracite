(* Every scan below runs over a text range [p, e) with p <= e <= t as static
   indices (the callers hold them as proven positions); a byte read is under p < e <= t. *)

(* What a block constructor tried at the line starting at cur (cur < t) returns:
   the start q of the next line to parse, as a proof cur < q <= t, so the line
   loop's t - cur falls by the type. *)
typedef blk_end(cur:int,t:int) = [q:int | cur < q; q <= t] int(q)

(* The end of the line starting at ls (a CR before the LF is not part of it). *)
fun line_end_at{n,t,ls,p:nat | ls <= p; p <= t; t <= DOC_TEXT_MAX} .<t-p>. (
    d: !DocOf(n, t),
    ls: int(ls),
    p: int(p),
    e: int(t)
):<1> [le:nat | ls <= le; le <= t] int(le) =
    if p >= e then
        p
    else if not(ieq(doc_byte_at(d, p), CHAR_LF)) then
        line_end_at(d, ls, p + 1, e)
    else if p <= ls then
        p
    else if ieq(doc_byte_at(d, p - 1), CHAR_CR) then
        p - 1
    else
        p

implement line_end(d, ls) = line_end_at(d, ls, ls, doc_text_len(d))

(* The start of the line after the one containing p: past the next LF, or t. *)
fun line_next_at{n,t,p:nat | p <= t; t <= DOC_TEXT_MAX} .<t-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(t)
):<1> [q:nat | p <= q; q <= t] int(q) =
    if p < e then (
        if ieq(doc_byte_at(d, p), CHAR_LF) then
            p + 1
        else
            line_next_at(d, p + 1, e)
    ) else
        p

(* On a position inside the text the next line starts strictly after it. *)
fun line_next_lt{n,t,p:nat | p < t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    e: int(t)
):<1> [q:nat | p < q; q <= t] int(q) =
    if ieq(doc_byte_at(d, p), CHAR_LF) then
        p + 1
    else
        line_next_at(d, p + 1, e)

(* The column count saturates at INDENT_COLS_CAP: a space adds one column, a tab moves to the next
   multiple of 4, which is at least 4 from any column. Callers only ask whether the indent is at
   most 3 columns, so every count from 4 on answers the same. *)
macdef INDENT_COLS_CAP = 4

(* One space more: one column more, up to the cap. *)
fn space_col{c:nat | c <= 4}(c: int(c)):<> [d:nat | d <= 4] int(d) =
    if c < INDENT_COLS_CAP then
        c + 1
    else
        INDENT_COLS_CAP

fun indent_cols_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}{c:nat | c <= 4} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    c: int(c),
    cols: &IndentCols >> _
):<1> [q:nat | p <= q; q <= e] int(q) =
    if p < e then let
        val b = doc_byte_at(d, p)
    in
        if ieq(b, CHAR_SPACE) then
            indent_cols_at(d, p + 1, e, space_col(c), cols)
        else if ieq(b, CHAR_TAB) then
            indent_cols_at(d, p + 1, e, INDENT_COLS_CAP, cols)
        else
            (cols := c; p)
    end else
        (cols := c; p)

implement indent_cols(d, p, le, cols) = indent_cols_at(d, p, le, 0, cols)

fun is_blank_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> bool =
    if p < e then let
        val b = doc_byte_at(d, p)
    in
        if ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB) then
            is_blank_at(d, p + 1, e)
        else
            false
    end else
        true

implement is_blank(d, p, le) = is_blank_at(d, p, le)

(* A block of the text itself: it has no parent and no previous sibling (the parse links the
   top-level blocks of a splice afterwards, set_next_sib). *)
fun add_root_node{n0,tD1:nat}(
    d: &DocOf(n0, tD1) >> DocOf(n1, tD1),
    kind: NodeKind,
    st: DocPos,
    en: DocPos,
    aux: NodeAux,
    flags: NodeFlags
):<1> #[n1:nat | n0 <= n1] NodeRefOf(n1) = doc_node_add(d, kind, st, en, ~1, ~1, aux, flags)

(* A node whose whole text [st, en) is read as inline text; a node that was refused stays none. *)
fun fill_inline{n0,t,s,e:nat | s <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    node: NodeRefOf(n0),
    st: int(s),
    en: int(e)
):<1> #[n1:nat | n0 <= n1] void =
    if node >= 0 then let
        var sib: NodeRef
        val () = sib := ~1
        val () = inl_parse_depth(d, node, st, en, 0, sib)
    in
        doc_node_close(d, node, en, st, en)
    end else
        ()

fun run_end_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: DocByte
):<1> [q:nat | p <= q; q <= e] int(q) =
    if p >= e then
        p
    else if ieq(doc_byte_at(d, p), ch) then
        run_end_at(d, p + 1, e, ch)
    else
        p

(* The length c of the run of ch at p inside [p, le): the run ends at p + c <= le. *)
fun count_char{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e),
    ch: DocByte
):<1> [c:nat | p + c <= e] int(c) = let
    val q = run_end_at(d, p, le, ch)
in
    q - p
end

(* One byte ch / one space or tab at i inside [i, e) is skipped: the position after
   it (i + 1 <= e), else i itself. *)
fun skip_byte{n,t,i,e:nat | i <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    i: int(i),
    e: int(e),
    ch: DocByte
):<1> [q:nat | i <= q; q <= e] int(q) =
    if i >= e then
        i
    else if ieq(doc_byte_at(d, i), ch) then
        i + 1
    else
        i

fun skip_space_tab{n,t,i,e:nat | i <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    i: int(i),
    e: int(e)
):<1> [q:nat | i <= q; q <= e] int(q) =
    if i >= e then
        i
    else if is_space_tab(doc_byte_at(d, i)) then
        i + 1
    else
        i

fun parse_atx_heading{n0,t,p,h,le:nat | 1 <= h; h <= 6; p + h <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    ls: DocPos,
    le: int(le),
    p: int(p),
    hashes: int(h)
):<1> #[n1:nat | n0 <= n1] void = let
    val hk = heading_kind(hashes)
    val h_node = add_root_node(d, hk, ls, le, hashes, 0)
in
    if h_node >= 0 then let
        val m_en = skip_space_tab(d, p + hashes, le)
        val m_node = doc_node_add(d, KMark, p, m_en, h_node, ~1, 0, 0)
        var sib: NodeRef
        val () = sib := m_node
        val () = inl_parse_depth(d, h_node, m_en, le, 0, sib)
    in
        doc_node_close(d, h_node, le, m_en, le)
    end else
        ()
end

(* The closing fence line found: its start cs and its end ce, cur <= cs < t, cs <= ce <= t. *)
typedef FenceAt(cur:int,t:int) =
    [cs,ce:int | cur <= cs; cs < t; cs <= ce; ce <= t] @(int(cs), int(ce))

(* Scan the lines from cur for a closing fence; each line starts strictly
   after the one before it, so t - cur falls. *)
fun find_close_fence_at{n,t,cur:nat | cur <= t; t <= DOC_TEXT_MAX} .<t-cur>. (
    d: !DocOf(n, t),
    cur: int(cur),
    len: int(t),
    ch: DocByte,
    flen: DocPos
):<1> Option_vt(FenceAt(cur, t)) =
    if cur < len then let
        val le = line_end_at(d, cur, cur, len)
        val nxt = line_next_lt(d, cur, len)
        var cols: IndentCols = 0
        val p = indent_cols(d, cur, le, cols)
        val run = count_char(d, p, le, ch)
    in
        if ile(cols, 3) andalso ige(run, flen) andalso is_blank(d, p + run, le) then
            Some_vt(@(cur, le))
        else
            find_close_fence_at(d, nxt, len, ch, flen)
    end else
        None_vt()

fun skip_spaces_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> [q:nat | p <= q; q <= e] int(q) =
    if p >= e then
        p
    else if is_space_tab(doc_byte_at(d, p)) then
        skip_spaces_at(d, p + 1, e)
    else
        p

fun skip_spaces{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
):<1> [q:nat | p <= q; q <= e] int(q) = skip_spaces_at(d, p, le)

fun find_word_end_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if is_space_tab(doc_byte_at(d, p)) then
            p
        else
            find_word_end_at(d, p + 1, e)
    ) else
        p

fun find_word_end{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
):<1> [q:nat | p <= q; q <= e] int(q) = find_word_end_at(d, p, le)

(* The opening fence mark, the info word and the lines up to the code node's raw text: the
   last child so far. *)
fun code_add_head{n0,t,p,fl,le:nat | p + fl <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    c_node: NodeRefOf(n0),
    p: int(p),
    flen: int(fl),
    le: int(le)
):<1> #[n1:nat | n0 <= n1] NodeRefOf(n1) = let
    val m1 = doc_node_add(d, KMark, p, p + flen, c_node, ~1, 0, FL_LINE_HIDDEN)
    val info_st = skip_spaces(d, p + flen, le)
    val info_en = find_word_end(d, info_st, le)
in
    add_unless_empty(d, KInfo, info_st, info_en, c_node, m1, FL_READ_HIDDEN)
end

(* A fenced code node closed by the fence line [cs, ce): its raw text ends before the line
   break that precedes the fence (cs > 0: the fence line follows the opening line). *)
fun code_add_closed
    {n0,t,p,fl,le,nxt,cs,ce:nat |
        p + fl <= le;
        le <= t;
        0 < nxt;
        nxt <= cs;
        cs <= ce;
        ce <= t;
        t <= DOC_TEXT_MAX
    }
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    c_node: NodeRefOf(n0),
    p: int(p),
    flen: int(fl),
    le: int(le),
    ln_end: int(nxt),
    cs: int(cs),
    ce: int(ce)
):<1> #[n1:nat | n0 <= n1] void = let
    val m_last = code_add_head(d, c_node, p, flen, le)
    val raw_en = cs - 1
    val m_last2 = add_unless_empty(d, KRaw, ln_end, raw_en, c_node, m_last, 0)
    (* The last child: nothing links after it; a refusal is recorded in doc_parse_status. *)
    val _ = doc_node_add(d, KMark, cs, ce, c_node, m_last2, 0, FL_LINE_HIDDEN)
    val () = doc_node_close(d, c_node, ce, ln_end, raw_en)
in
end

(* A fenced code node that no fence closes: its raw text runs to the end of the text. *)
fun code_add_open{n0,t,p,fl,le:nat | p + fl <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    c_node: NodeRefOf(n0),
    p: int(p),
    flen: int(fl),
    le: int(le),
    ln_end: DocPos,
    tl: int(t)
):<1> #[n1:nat | n0 <= n1] void = let
    val m_last = code_add_head(d, c_node, p, flen, le)
    (* The last child: nothing links after it; a refusal is recorded in doc_parse_status. *)
    val _ = add_unless_empty(d, KRaw, ln_end, tl, c_node, m_last, 0)
    val () = doc_node_close(d, c_node, tl, ln_end, tl)
in
end
