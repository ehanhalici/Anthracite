(* Every scan below runs over a text range [p, e) with p <= e <= t as static
   indices (the callers hold them as proven positions); a byte read is under p < e <= t. *)

(* What a block constructor tried at the line starting at cur (cur < t) returns:
   the start q of the next line to parse, as a proof cur < q <= t, so the line
   loop's t - cur falls by the type. *)
typedef blk_end(cur:int,t:int) = [q:int | cur < q; q <= t] int(q)

(* A stored word read as a node reference: a word below the sentinel ~1 names no node and is
   read as ~1 (as doc.sats reads a stored link outside its range). *)
fun node_ref_of(w: I32): NodeRef = if w >= ~1 then w else ~1

(* The end of the line starting at ls (a CR before the LF is not part of it). *)
fun line_end_at{n,t,ls,p:nat | ls <= p; p <= t; t <= DOC_TEXT_MAX} .<t-p>. (
    d: !DocOf(n, t),
    ls: int(ls),
    p: int(p),
    e: int(t)
): [le:nat | ls <= le; le <= t] int(le) =
    if p < e then (
        if ieq(doc_byte_at(d, p), CHAR_LF) then (
            if p > ls then (
                if ieq(doc_byte_at(d, p - 1), CHAR_CR) then
                    p - 1
                else
                    p
            ) else
                p
        ) else
            line_end_at(d, ls, p + 1, e)
    ) else
        p

implement line_end(d, ls) = line_end_at(d, ls, ls, doc_text_len(d))

(* The start of the line after the one containing p: past the next LF, or t. *)
fun line_next_at{n,t,p:nat | p <= t; t <= DOC_TEXT_MAX} .<t-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(t)
): [q:nat | p <= q; q <= t] int(q) =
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
): [q:nat | p < q; q <= t] int(q) =
    if ieq(doc_byte_at(d, p), CHAR_LF) then
        p + 1
    else
        line_next_at(d, p + 1, e)

implement line_next(d, ls) = line_next_at(d, ls, doc_text_len(d))

(* The column count saturates at INDENT_COLS_CAP: a space adds one column, a tab moves to the next
   multiple of 4, which is at least 4 from any column. Callers only ask whether the indent is at
   most 3 columns, so every count from 4 on answers the same. *)
macdef INDENT_COLS_CAP = 4

(* One space more: one column more, up to the cap. *)
fun space_col{c:nat | c <= 4}(c: int(c)): [d:nat | d <= 4] int(d) =
    if c < INDENT_COLS_CAP then
        c + 1
    else
        INDENT_COLS_CAP

fun indent_cols_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}{c:nat | c <= 4} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    c: int(c),
    cols: &int >> _
): [q:nat | p <= q; q <= e] int(q) =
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
): bool =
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

(* The parser stack holds frames of five words (20 bytes) in its logical length m,
   which the owner type states is at most the capacity. The top frame is frame
   m/20 - 1: its words end at byte 20*(m/20) <= m, so field g < 5 of it is a
   proven access; an empty stack (m < 20) has no top frame, and that case is
   the explicit ~1 (no parent / no previous sibling) the callers test. *)
fun stk_top_word_get{c:nat}{g:nat | g < 5}(stk: !BufN(c), g: int(g)): NodeRef = let
    val m = bufn_len(stk)
    val q = m / 20
in
    if q >= 1 then
        node_ref_of(bufn_get32(stk, 5 * (q - 1) + g))
    else
        ~1
end

fun stk_top_word_set{c:nat}{g:nat | g < 5}(stk: !BufN(c), g: int(g), v: int): void = let
    val m = bufn_len(stk)
    val q = m / 20
in
    if q >= 1 then
        bufn_set32(stk, 5 * (q - 1) + g, v)
    else
        ()
end

fun stk_top_node(stk: &Buf >> _): NodeRef = let
    val () = buf_index_var(stk)
    val v = stk_top_word_get(stk, 0)
    val () = buf_unindex_var(stk)
in
    v
end

fun stk_top_last_child(stk: &Buf >> _): NodeRef = let
    val () = buf_index_var(stk)
    val v = stk_top_word_get(stk, 1)
    val () = buf_unindex_var(stk)
in
    v
end

fun stk_set_top_last_child(stk: &Buf >> _, c: int): void = let
    val () = buf_index_var(stk)
    val () = stk_top_word_set(stk, 1, c)
    val () = buf_unindex_var(stk)
in
end

fun add_child_node{tD1:nat}(
    d: &DocText(tD1) >> DocText(tD1),
    stk: &Buf >> _,
    kind: NodeKind,
    st: int,
    en: int,
    aux: int,
    flags: int
): NodeRef = let
    val parent = stk_top_node(stk)
    val prev_sib = stk_top_last_child(stk)
    val idx = doc_node_add(d, kind, st, en, parent, prev_sib, aux, flags)
    val () =
        if ige(idx, 0) then
            stk_set_top_last_child(stk, idx)
        else
            ()
in
    idx
end

fun run_end_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: int
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if ieq(doc_byte_at(d, p), ch) then
            run_end_at(d, p + 1, e, ch)
        else
            p
    ) else
        p

(* The length c of the run of ch at p inside [p, le): the run ends at p + c <= le. *)
fun count_char{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e),
    ch: int
): [c:nat | p + c <= e] int(c) = let
    val q = run_end_at(d, p, le, ch)
in
    q - p
end

fun is_space_or_tab(b: int): bool = ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB)

(* One byte ch / one space or tab at i inside [i, e) is skipped: the position after
   it (i + 1 <= e), else i itself. *)
fun skip_byte{n,t,i,e:nat | i <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    i: int(i),
    e: int(e),
    ch: int
): [q:nat | i <= q; q <= e] int(q) =
    if i < e then
        (if ieq(doc_byte_at(d, i), ch) then i + 1 else i)
    else
        i

fun skip_space_tab{n,t,i,e:nat | i <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    i: int(i),
    e: int(e)
): [q:nat | i <= q; q <= e] int(q) =
    if i < e then (
        if is_space_or_tab(doc_byte_at(d, i)) then
            i + 1
        else
            i
    ) else
        i

(* Is the byte at i, inside the range [0, e), the byte ch / a space or tab? *)
fun is_byte_in{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int, ch: int): bool =
    case+ doc_byte_in(d, i, e) of
    | @{found = true, at = b} => ieq(b, ch)
    | @{found = false, at = _} => false

fun is_space_tab_in{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int): bool =
    case+ doc_byte_in(d, i, e) of
    | @{found = true, at = b} => is_space_or_tab(b)
    | @{found = false, at = _} => false

fun parse_atx_heading{t,p,h,le:nat | p + h <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    stk: &Buf >> _,
    ls: int,
    le: int(le),
    p: int(p),
    hashes: int(h)
): void = let
    val hk = heading_kind(hashes)
    val h_node = add_child_node(d, stk, hk, ls, le, hashes, 0)
in
    if ige(h_node, 0) then let
        val m_en = skip_space_tab(d, p + hashes, le)
        val m_node = doc_node_add(d, KMark, p, m_en, h_node, ~1, 0, 0)
        val txt_st = m_en
        val () =
            if txt_st < le then let
                var sib: int = m_node
                val () = inl_parse_depth(d, h_node, txt_st, le, 0, sib)
            in
            end else
                ()
        val () = doc_node_close(d, h_node, le, txt_st, le)
    in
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
    ch: int,
    flen: int
): Option_vt(FenceAt(cur, t)) =
    if cur < len then let
        val le = line_end_at(d, cur, cur, len)
        val nxt = line_next_lt(d, cur, len)
        var cols: int = 0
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
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if is_space_or_tab(doc_byte_at(d, p)) then
            skip_spaces_at(d, p + 1, e)
        else
            p
    ) else
        p

fun skip_spaces{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): [q:nat | p <= q; q <= e] int(q) = skip_spaces_at(d, p, le)

fun find_word_end_at{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if is_space_or_tab(doc_byte_at(d, p)) then
            p
        else
            find_word_end_at(d, p + 1, e)
    ) else
        p

fun find_word_end{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): [q:nat | p <= q; q <= e] int(q) = find_word_end_at(d, p, le)

(* The opening fence mark, the info word and the lines up to the code node's raw text: the
   last child so far. *)
fun code_add_head{t,p,fl,le:nat | p + fl <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    c_node: int,
    p: int(p),
    flen: int(fl),
    le: int(le)
): NodeRef = let
    val m1 = doc_node_add(d, KMark, p, p + flen, c_node, ~1, 0, FL_LINE_HIDDEN)
    val info_st = skip_spaces(d, p + flen, le)
    val info_en = find_word_end(d, info_st, le)
in
    if igt(info_en, info_st) then
        doc_node_add(d, KInfo, info_st, info_en, c_node, m1, 0, FL_READ_HIDDEN)
    else
        m1
end

(* The raw text [raw_st, raw_en) of a code node, when it is not empty. *)
fun code_add_raw{t:nat}(
    d: &DocText(t) >> DocText(t),
    c_node: int,
    last: NodeRef,
    raw_st: int,
    raw_en: int
): NodeRef =
    if igt(raw_en, raw_st) then
        doc_node_add(d, KRaw, raw_st, raw_en, c_node, last, 0, 0)
    else
        last

(* A fenced code node closed by the fence line [cs, ce): its raw text ends before the line
   break that precedes the fence (cs > 0: the fence line follows the opening line). *)
fun code_add_closed
    {t,p,fl,le,nxt,cs,ce:nat |
        p + fl <= le;
        le <= t;
        0 < nxt;
        nxt <= cs;
        cs <= ce;
        t <= DOC_TEXT_MAX
    }
(
    d: &DocText(t) >> DocText(t),
    c_node: int,
    p: int(p),
    flen: int(fl),
    le: int(le),
    ln_end: int(nxt),
    cs: int(cs),
    ce: int(ce)
): void = let
    val m_last = code_add_head(d, c_node, p, flen, le)
    val raw_en = cs - 1
    val m_last2 = code_add_raw(d, c_node, m_last, ln_end, raw_en)
    (* The last child: nothing links after it; a refusal is recorded in doc_parse_status. *)
    val _ = doc_node_add(d, KMark, cs, ce, c_node, m_last2, 0, FL_LINE_HIDDEN)
    val () = doc_node_close(d, c_node, ce, ln_end, raw_en)
in
end

(* A fenced code node that no fence closes: its raw text runs to the end of the text. *)
fun code_add_open{t,p,fl,le:nat | p + fl <= le; le <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    c_node: int,
    p: int(p),
    flen: int(fl),
    le: int(le),
    ln_end: int,
    tl: int(t)
): void = let
    val m_last = code_add_head(d, c_node, p, flen, le)
    (* The last child: nothing links after it; a refusal is recorded in doc_parse_status. *)
    val _ = code_add_raw(d, c_node, m_last, ln_end, tl)
    val () = doc_node_close(d, c_node, tl, ln_end, tl)
in
end
