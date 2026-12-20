(* Inline HTML: the tags u, kbd, sub, sup, mark, span and details (with its
   summary) become a node over "<tag ...>inner</tag>": the two tags are marks
   (hidden in read view), the inner text is parsed as inline text. A tag with
   no closing partner stays plain text. The node flags carry the style (u:
   FL_UNDERLINE, kbd: FL_KBD, sub: FL_SUB, sup: FL_SUP). *)

(* The end of the run of ASCII letters from p: p <= q <= e. *)
fun scan_alpha_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> [q:nat | p <= q; q <= e] int(q) =
    if p >= e then
        p
    else if is_ascii_alpha(doc_byte_at(d, p)) then
        scan_alpha_end_at(d, pos_add(p, e, 1), e)
    else
        p

(* Are the three bytes of the name [s, q) from s the letters a, b, c? *)
fun html_word3{nD1,tD1,s,q:nat | s + 3 <= q}(
    d: !DocOf(nD1, tD1),
    s: int(s),
    q: int(q),
    a: int,
    b: int,
    c: int
):<1> bool =
    is_byte_in(d, s, q, a)
        andalso is_byte_in(d, pos_add(s, q, 1), q, b)
        andalso is_byte_in(d, pos_add(s, q, 2), q, c)

(* 1 u, 2 kbd, 3 sub, 4 sup, 5 mark, 6 span, 7 details, 8 summary; 0 otherwise. *)
fun html_name_code{nD1,tD1,s,q:nat | s <= q}(
    d: !DocOf(nD1, tD1),
    s: int(s),
    q: int(q)
):<1> int = let
    val len = q - s
in
    if len = 1 then
        (if is_byte_in(d, s, q, 117) then 1 else 0)
    else if len = 3 then (
        if html_word3(d, s, q, 107, 98, 100) then
            2
        else if html_word3(d, s, q, 115, 117, 98) then
            3
        else if html_word3(d, s, q, 115, 117, 112) then
            4
        else
            0
    ) else if len = 4 then (
        if html_word3(d, s, q, 109, 97, 114) andalso is_byte_in(d, pos_add(s, q, 3), q, 107) then
            5
        else if html_word3(d, s, q, 115, 112, 97) andalso is_byte_in(d, pos_add(s, q, 3), q, 110)
        then
            6
        else
            0
    ) else if len = 7 then (
        if html_word3(d, s, q, 100, 101, 116)
            andalso html_word3(d, pos_add(s, q, 3), q, 97, 105, 108)
            andalso is_byte_in(d, pos_add(s, q, 6), q, 115)
        then
            7
        else if html_word3(d, s, q, 115, 117, 109)
            andalso html_word3(d, pos_add(s, q, 3), q, 109, 97, 114)
            andalso is_byte_in(d, pos_add(s, q, 6), q, 121)
        then
            8
        else
            0
    ) else
        0
end

fun html_flags(code: int):<1> int =
    if ieq(code, 1) then
        FL_UNDERLINE
    else if ieq(code, 2) then
        FL_KBD
    else if ieq(code, 3) then
        FL_SUB
    else if ieq(code, 4) then
        FL_SUP
    else
        0

(* The first closing tag "</name" of the code in [p, e): the position of its "</". *)
fun find_html_close{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    code: int
):<1> Option_vt([q:int | p <= q; q + 2 <= e] int(q)) =
    case+ find_pair_at(d, p, e, CHAR_LT, CHAR_SLASH) of
    | ~Some_vt(q) => let
            val name_st = pos_add(q, e, 2)
            val ne = scan_alpha_end_at(d, name_st, e)
        in
            if ieq(html_name_code(d, name_st, ne), code) then
                Some_vt(q)
            else
                find_html_close(d, name_st, e, code)
        end
    | ~None_vt() => None_vt()

(* A node [st, en) after the last child of its parent; a node the document has no room for is not a
   child. *)
fun add_child{t:nat}(
    d: &DocText(t) >> DocText(t),
    kind: NodeKind,
    st: DocPos,
    en: DocPos,
    parent: NodeRef,
    last_sib: &NodeRef >> _,
    flags: int
):<1> void = let
    val child = doc_node_add(d, kind, st, en, parent, last_sib, 0, flags)
in
    if ige(child, 0) then last_sib := child else ()
end

(* The summary tags at the start of the body [s, q) of a details: "<summary>" is [s, open),
   "</summary>" is [close, rest). *)
typedef summary_tags(s:int,q:int) = [o,c,r:int | s < o; o <= c; c < r; r <= q] @{
    open = int(o),
    close = int(c),
    rest = int(r)
}

fun find_summary{n,t,s,q:nat | s <= q; q <= t}(
    d: !DocOf(n, t),
    s: int(s),
    q: int(q)
):<1> Option_vt(summary_tags(s, q)) =
    if s >= q then
        None_vt()
    else if not(ieq(doc_byte_at(d, s), CHAR_LT)) then
        None_vt()
    else
        case+ find_char_at(d, s, q, CHAR_GT) of
        | ~None_vt() => None_vt()
        | ~Some_vt(gt) => let
                val name = pos_add(s, q, 1)
                val open = pos_add(gt, q, 1)
            in
                if not(ieq(html_name_code(d, name, scan_alpha_end_at(d, name, q)), 8)) then
                    None_vt()
                else
                    case+ find_html_close(d, open, q, 8) of
                    | ~None_vt() => None_vt()
                    | ~Some_vt(close) =>
                        case+ find_char_at(d, pos_add(close, q, 2), q, CHAR_GT) of
                        | ~None_vt() => None_vt()
                        | ~Some_vt(gt2) =>
                            Some_vt(@{open = open, close = close, rest = pos_add(gt2, q, 1)})
            end

(* The body [s, q) of a details: "<summary>text</summary>" shows its text and
   hides the rest of the body; a body without a summary is shown as is. *)
fun details_summary{t,s,q,dp:nat | s <= q; q <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    node: NodeRef,
    s: int(s),
    q: int(q),
    depth: int(dp),
    ch_sib: &NodeRef >> _
):<1> void =
    if s >= q then
        ()
    else
        case+ find_summary(d, s, q) of
        | ~None_vt() => inl_parse_nested(d, node, s, q, depth + 1, ch_sib)
        | ~Some_vt(tags) => let
                val () = add_child(d, KMark, s, tags.open, node, ch_sib, 0)
                val () = inl_parse_nested(d, node, tags.open, tags.close, depth + 1, ch_sib)
                val () = add_child(d, KMark, tags.close, tags.rest, node, ch_sib, 0)
            in
                add_child(d, KRaw, tags.rest, q, node, ch_sib, FL_READ_HIDDEN)
            end

(* The pair that opens with the tag [p, gt] and closes with the tag [q, g]. *)
fun html_attach
    {t,p,gt,q,g,en,dp:nat |
        p < gt;
        gt < q;
        q + 2 <= g;
        g < en;
        en <= t;
        dp < INLINE_DEPTH_MAX;
        t <= DOC_TEXT_MAX
    }
(
    d: &DocText(t) >> DocText(t),
    parent: NodeRef,
    last_sib: &NodeRef >> _,
    p: int(p),
    gt: int(gt),
    q: int(q),
    g: int(g),
    en: int(en),
    depth: int(dp),
    code: int
):<1> Option_vt(inl_end(p, en)) = let
    val d_end = pos_add(g, en, 1)
    val k = (if ieq(code, 5) then KHigh else KHtmlInline)
    val node = doc_node_add(d, k, p, d_end, parent, last_sib, 0, html_flags(code))
in
    if ige(node, 0) then let
        val inner_st = pos_add(gt, en, 1)
        val m1 = doc_node_add(d, KMark, p, inner_st, node, ~1, 0, 0)
        var ch_sib: NodeRef = m1
        val () = (
            if ieq(code, 7) then
                details_summary(d, node, inner_st, q, depth, ch_sib)
            else
                inl_parse_nested(d, node, inner_st, q, depth + 1, ch_sib)
        )
        (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
        val _ = doc_node_add(d, KMark, q, d_end, node, ch_sib, 0, 0)
        val () = doc_node_close(d, node, d_end, inner_st, q)
        val () = last_sib := node
    in
        Some_vt(d_end)
    end else
        None_vt()
end

(* The open tag ends at gt (p < gt < en) and names a pair: look for its close. *)
fun html_pair
    {t,p,gt,en,dp:nat | p < gt; gt < en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}
(
    d: &DocText(t) >> DocText(t),
    parent: NodeRef,
    last_sib: &NodeRef >> _,
    p: int(p),
    gt: int(gt),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp),
    code: int
):<1> Option_vt(inl_end(p, en)) =
    case+ find_html_close(d, pos_add(gt, en, 1), en, code) of
    | ~Some_vt(q) => (
            case+ find_char_at(d, pos_add(q, en, 2), en, CHAR_GT) of
            | ~Some_vt(g) => let
                    val () = emit_text(d, parent, last_sib, txt_st, p)
                in
                    html_attach(d, parent, last_sib, p, gt, q, g, en, depth, code)
                end
            | ~None_vt() => None_vt()
        )
    | ~None_vt() => None_vt()

(* "<name>" or "<name attributes>" of a pair tag at p. *)
fun try_html{t,p,en,dp:nat | p < en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: NodeRef,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp)
):<1> Option_vt(inl_end(p, en)) = let
    val name_st = pos_add(p, en, 1)
    val ne = scan_alpha_end_at(d, name_st, en)
    val code = html_name_code(d, name_st, ne)
in
    if not(ige(code, 1) andalso ile(code, 7)) then
        None_vt()
    else if is_byte_in(d, ne, en, CHAR_GT) orelse is_space_tab_in(d, ne, en) then (
        case+ find_char_at(d, ne, en, CHAR_GT) of
        | ~Some_vt(gt) => html_pair(d, parent, last_sib, p, gt, en, txt_st, depth, code)
        | ~None_vt() => None_vt()
    ) else
        None_vt()
end

(* "<http(s)://url>": the angle brackets are marks, the url is a link. *)
fun try_autolink{t,p,en:nat | p < en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: NodeRef,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: DocPos
):<1> Option_vt(inl_end(p, en)) = let
    val p1 = pos_add(p, en, 1)
in
    case+ check_url_prefix(d, p1, en) of
    | ~Some_vt(pre) => let
            val url_st = pos_add(p1, en, pre)
            val u_end = scan_url_end_at(d, url_st, en)
        in
            if u_end >= en then
                None_vt()
            else if ine(doc_byte_at(d, u_end), CHAR_GT) then
                None_vt()
            else if u_end <= url_st then
                None_vt()
            else let
                val () = emit_text(d, parent, last_sib, txt_st, p)
                val u_next = pos_add(u_end, en, 1)
                val lnk = doc_node_add(d, KLink, p, u_next, parent, last_sib, 0, FL_CLOSED)
            in
                if ige(lnk, 0) then let
                    val m1 = doc_node_add(d, KMark, p, p1, lnk, ~1, 0, 0)
                    val u = doc_node_add(d, KUrl, p1, u_end, lnk, m1, 0, FL_BARE)
                    (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
                    val _ = doc_node_add(d, KMark, u_end, u_next, lnk, u, 0, 0)
                    val () = doc_node_close(d, lnk, u_next, p1, u_end)
                    val () = last_sib := lnk
                in
                    Some_vt(u_next)
                end else
                    None_vt()
            end
        end
    | ~None_vt() => None_vt()
end

fun dispatch_lt{t,p,en,dp:nat | p < en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: NodeRef,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp)
):<1> Option_vt(inl_end(p, en)) =
    case+ try_autolink(d, parent, last_sib, p, en, txt_st) of
    | ~Some_vt(q) => Some_vt(q)
    | ~None_vt() => try_html(d, parent, last_sib, p, en, txt_st, depth)

(* "%%comment%%": hidden in read view. *)
fun try_comment{t,p,en:nat | p + 2 <= en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: NodeRef,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: DocPos
):<1> Option_vt(inl_end(p, en)) =
    if is_byte_in(d, pos_add(p, en, 1), en, CHAR_PERCENT) then let
        val p2 = pos_add(p, en, 2)
    in
        case+ find_pair_at(d, p2, en, CHAR_PERCENT, CHAR_PERCENT) of
        | ~Some_vt(c) => let
                val () = emit_text(d, parent, last_sib, txt_st, p)
                val c_end = pos_add(c, en, 2)
                val node = doc_node_add(d, KComment, p, c_end, parent, last_sib, 0, FL_CLOSED)
            in
                if ige(node, 0) then let
                    val m1 = doc_node_add(d, KMark, p, p2, node, ~1, 0, 0)
                    val raw = (
                        if igt(c, p2) then
                            doc_node_add(d, KRaw, p2, c, node, m1, 0, FL_READ_HIDDEN)
                        else
                            m1
                    )
                    (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
                    val _ = doc_node_add(d, KMark, c, c_end, node, raw, 0, 0)
                    val () = doc_node_close(d, node, c_end, p2, c)
                    val () = last_sib := node
                in
                    Some_vt(c_end)
                end else
                    None_vt()
            end
        | ~None_vt() => None_vt()
    end else
        None_vt()

(* "[^id]": a footnote reference, drawn as a superscript id. The id has no space. *)
fun try_fnref{t,p,en:nat | p + 2 <= en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: NodeRef,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: DocPos
):<1> Option_vt(inl_end(p, en)) = let
    val p2 = pos_add(p, en, 2)
in
    case+ find_char_at(d, p2, en, CHAR_RBRACKET) of
    | ~Some_vt(c) =>
        if c <= p2 then
            None_vt()
        else if c > scan_url_end_at(d, p2, en) then
            None_vt()
        else let
            val () = emit_text(d, parent, last_sib, txt_st, p)
            val c_next = pos_add(c, en, 1)
            val node =
                doc_node_add(d, KFnInline, p, c_next, parent, last_sib, 0, FL_CLOSED + FL_SUP)
        in
            if ige(node, 0) then let
                val m1 = doc_node_add(d, KMark, p, p2, node, ~1, 0, 0)
                val raw = doc_node_add(d, KRaw, p2, c, node, m1, 0, 0)
                (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
                val _ = doc_node_add(d, KMark, c, c_next, node, raw, 0, 0)
                val () = doc_node_close(d, node, c_next, p2, c)
                val () = last_sib := node
            in
                Some_vt(c_next)
            end else
                None_vt()
        end
    | ~None_vt() => None_vt()
end

(* "^[text]": an inline footnote; the brackets are marks, the text is inline text. *)
fun try_inline_fn{t,p,en,dp:nat | p + 2 <= en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: NodeRef,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp)
):<1> Option_vt(inl_end(p, en)) = let
    val p2 = pos_add(p, en, 2)
in
    case+ find_char_at(d, p2, en, CHAR_RBRACKET) of
    | ~Some_vt(c) =>
        if c <= p2 then
            None_vt()
        else let
            val () = emit_text(d, parent, last_sib, txt_st, p)
            val c_next = pos_add(c, en, 1)
            val node = doc_node_add(d, KFnInline, p, c_next, parent, last_sib, 0, FL_CLOSED)
        in
            if ige(node, 0) then let
                val m1 = doc_node_add(d, KMark, p, p2, node, ~1, 0, 0)
                var ch_sib: NodeRef = m1
                val () = inl_parse_nested(d, node, p2, c, depth + 1, ch_sib)
                (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
                val _ = doc_node_add(d, KMark, c, c_next, node, ch_sib, 0, 0)
                val () = doc_node_close(d, node, c_next, p2, c)
                val () = last_sib := node
            in
                Some_vt(c_next)
            end else
                None_vt()
        end
    | ~None_vt() => None_vt()
end

(* "^": only "^[" starts a construct (a block id is cut off before the scan). *)
fun dispatch_caret{t,p,en,dp:nat | p < en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: NodeRef,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp)
):<1> Option_vt(inl_end(p, en)) =
    if en - p <= 1 then
        None_vt()
    else if ieq(doc_byte_at(d, pos_add(p, en, 1)), CHAR_LBRACKET) then
        try_inline_fn(d, parent, last_sib, p, en, txt_st, depth)
    else
        None_vt()
