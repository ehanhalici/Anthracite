(* Inline HTML: the tags u, kbd, sub, sup, mark, span and details (with its
   summary) become a node over "<tag ...>inner</tag>": the two tags are marks
   (hidden in read view), the inner text is parsed as inline text. A tag with
   no closing partner stays plain text. The node flags carry the style (u:
   FL_UNDERLINE, kbd: FL_KBD, sub: FL_SUB, sup: FL_SUP). *)

fun is_alpha_byte(b: int): bool =
    (ige(b, CHAR_UPPER_A) andalso ile(b, CHAR_UPPER_Z))
        orelse (ige(b, CHAR_LOWER_A) andalso ile(b, CHAR_LOWER_Z))

(* The end of the run of ASCII letters from p: p <= q <= e. *)
fun scan_alpha_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if is_alpha_byte(doc_byte_at(d, p)) then
            scan_alpha_end_at(d, p + 1, e)
        else
            p
    ) else
        p

(* Are the three bytes of the name [s, q) from s the letters a, b, c? *)
fun html_word3{nD1,tD1:nat}(d: !DocOf(nD1, tD1), s: int, q: int, a: int, b: int, c: int): bool =
    is_byte_in(d, s, q, a)
        andalso is_byte_in(d, iadd(s, 1), q, b)
        andalso is_byte_in(d, iadd(s, 2), q, c)

(* 1 u, 2 kbd, 3 sub, 4 sup, 5 mark, 6 span, 7 details, 8 summary; 0 otherwise. *)
fun html_name_code{nD1,tD1:nat}(d: !DocOf(nD1, tD1), s: int, q: int): int = let
    val len = isub(q, s)
in
    if ieq(len, 1) then
        (if is_byte_in(d, s, q, 117) then 1 else 0)
    else if ieq(len, 3) then (
        if html_word3(d, s, q, 107, 98, 100) then
            2
        else if html_word3(d, s, q, 115, 117, 98) then
            3
        else if html_word3(d, s, q, 115, 117, 112) then
            4
        else
            0
    ) else if ieq(len, 4) then (
        if html_word3(d, s, q, 109, 97, 114) andalso is_byte_in(d, iadd(s, 3), q, 107) then
            5
        else if html_word3(d, s, q, 115, 112, 97) andalso is_byte_in(d, iadd(s, 3), q, 110) then
            6
        else
            0
    ) else if ieq(len, 7) then (
        if html_word3(d, s, q, 100, 101, 116)
            andalso html_word3(d, iadd(s, 3), q, 97, 105, 108)
            andalso is_byte_in(d, iadd(s, 6), q, 115)
        then
            7
        else if html_word3(d, s, q, 115, 117, 109)
            andalso html_word3(d, iadd(s, 3), q, 109, 97, 114)
            andalso is_byte_in(d, iadd(s, 6), q, 121)
        then
            8
        else
            0
    ) else
        0
end

fun html_flags(code: int): int =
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
): Option_vt([q:int | p <= q; q + 2 <= e] int(q)) =
    case+ find_pair_at(d, p, e, CHAR_LT, CHAR_SLASH) of
    | ~Some_vt(q) => let
            val ne = scan_alpha_end_at(d, q + 2, e)
        in
            if ieq(html_name_code(d, q + 2, ne), code) then
                Some_vt(q)
            else
                find_html_close(d, q + 2, e, code)
        end
    | ~None_vt() => None_vt()

(* The body [s, q) of a details: "<summary>text</summary>" shows its text and
   hides the rest of the body; a body without a summary is shown as is. *)
fun details_summary{t,s,q:nat | s <= q; q <= t}(
    d: &DocText(t) >> DocText(t),
    node: int,
    s: int(s),
    q: int(q),
    depth: int,
    ch_sib: &NodeRef >> _
): void =
    if s < q then (
        if ieq(doc_byte_at(d, s), CHAR_LT) then (
            case+ find_char_at(d, s, q, CHAR_GT) of
            | ~Some_vt(g1) => let
                    val ne = scan_alpha_end_at(d, s + 1, q)
                in
                    if ieq(html_name_code(d, s + 1, ne), 8) then (
                        case+ find_html_close(d, g1 + 1, q, 8) of
                        | ~Some_vt(c) => (
                                case+ find_char_at(d, c + 2, q, CHAR_GT) of
                                | ~Some_vt(g2) => let
                                        val o =
                                            doc_node_add(d, KMark, s, g1 + 1, node, ch_sib, 0, 0)
                                        val () = if ige(o, 0) then ch_sib := o else ()
                                        val () = inl_parse_depth(
                                            d,
                                            node,
                                            g1 + 1,
                                            c,
                                            iadd(depth, 1),
                                            ch_sib
                                        )
                                        val cl =
                                            doc_node_add(d, KMark, c, g2 + 1, node, ch_sib, 0, 0)
                                        val () = if ige(cl, 0) then ch_sib := cl else ()
                                        val rest = doc_node_add(
                                            d,
                                            KRaw,
                                            g2 + 1,
                                            q,
                                            node,
                                            ch_sib,
                                            0,
                                            FL_READ_HIDDEN
                                        )
                                        val () = if ige(rest, 0) then ch_sib := rest else ()
                                    in
                                    end
                                | ~None_vt() =>
                                    inl_parse_depth(d, node, s, q, iadd(depth, 1), ch_sib)
                            )
                        | ~None_vt() => inl_parse_depth(d, node, s, q, iadd(depth, 1), ch_sib)
                    ) else
                        inl_parse_depth(d, node, s, q, iadd(depth, 1), ch_sib)
                end
            | ~None_vt() => inl_parse_depth(d, node, s, q, iadd(depth, 1), ch_sib)
        ) else
            inl_parse_depth(d, node, s, q, iadd(depth, 1), ch_sib)
    ) else
        ()

(* The pair that opens with the tag [p, gt] and closes with the tag [q, g]. *)
fun html_attach{t,p,gt,q,g,en:nat | p < gt; gt < q; q + 2 <= g; g < en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    gt: int(gt),
    q: int(q),
    g: int(g),
    en: int(en),
    depth: int,
    code: int
): Option_vt(inl_end(p, en)) = let
    val d_end = g + 1
    val k = (if ieq(code, 5) then KHigh else KHtmlInline)
    val node = doc_node_add(d, k, p, d_end, parent, last_sib, 0, html_flags(code))
in
    if ige(node, 0) then let
        val m1 = doc_node_add(d, KMark, p, gt + 1, node, ~1, 0, 0)
        var ch_sib: NodeRef = m1
        val () = (
            if ieq(code, 7) then
                details_summary(d, node, gt + 1, q, depth, ch_sib)
            else
                inl_parse_depth(d, node, gt + 1, q, iadd(depth, 1), ch_sib)
        )
        val _ = doc_node_add(d, KMark, q, d_end, node, ch_sib, 0, 0)
        val () = doc_node_close(d, node, d_end, gt + 1, q)
        val () = last_sib := node
    in
        Some_vt(d_end)
    end else
        None_vt()
end

(* The open tag ends at gt (p < gt < en) and names a pair: look for its close. *)
fun html_pair{t,p,gt,en:nat | p < gt; gt < en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    gt: int(gt),
    en: int(en),
    txt_st: int,
    depth: int,
    code: int
): Option_vt(inl_end(p, en)) =
    case+ find_html_close(d, gt + 1, en, code) of
    | ~Some_vt(q) => (
            case+ find_char_at(d, q + 2, en, CHAR_GT) of
            | ~Some_vt(g) => let
                    val () = emit_text(d, parent, last_sib, txt_st, p)
                in
                    html_attach(d, parent, last_sib, p, gt, q, g, en, depth, code)
                end
            | ~None_vt() => None_vt()
        )
    | ~None_vt() => None_vt()

(* "<name>" or "<name attributes>" of a pair tag at p. *)
fun try_html{t,p,en:nat | p < en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int,
    depth: int
): Option_vt(inl_end(p, en)) = let
    val ne = scan_alpha_end_at(d, p + 1, en)
    val code = html_name_code(d, p + 1, ne)
in
    if ige(code, 1) andalso ile(code, 7) then (
        if is_byte_in(d, ne, en, CHAR_GT) orelse is_space_tab_in(d, ne, en) then (
            case+ find_char_at(d, ne, en, CHAR_GT) of
            | ~Some_vt(gt) => html_pair(d, parent, last_sib, p, gt, en, txt_st, depth, code)
            | ~None_vt() => None_vt()
        ) else
            None_vt()
    ) else
        None_vt()
end

(* "<http(s)://url>": the angle brackets are marks, the url is a link. *)
fun try_autolink{t,p,en:nat | p < en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int
): Option_vt(inl_end(p, en)) =
    case+ check_url_prefix(d, p + 1, en) of
    | ~Some_vt(pre) => let
            val u_end = scan_url_end_at(d, p + 1 + pre, en)
        in
            if u_end < en then (
                if ieq(doc_byte_at(d, u_end), CHAR_GT) then (
                    if u_end > p + 1 + pre then let
                        val () = emit_text(d, parent, last_sib, txt_st, p)
                        val lnk =
                            doc_node_add(d, KLink, p, u_end + 1, parent, last_sib, 0, FL_CLOSED)
                    in
                        if ige(lnk, 0) then let
                            val m1 = doc_node_add(d, KMark, p, p + 1, lnk, ~1, 0, 0)
                            val u = doc_node_add(d, KUrl, p + 1, u_end, lnk, m1, 0, FL_BARE)
                            val _ = doc_node_add(d, KMark, u_end, u_end + 1, lnk, u, 0, 0)
                            val () = doc_node_close(d, lnk, u_end + 1, p + 1, u_end)
                            val () = last_sib := lnk
                        in
                            Some_vt(u_end + 1)
                        end else
                            None_vt()
                    end else
                        None_vt()
                ) else
                    None_vt()
            ) else
                None_vt()
        end
    | ~None_vt() => None_vt()

fun dispatch_lt{t,p,en:nat | p < en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int,
    depth: int
): Option_vt(inl_end(p, en)) =
    case+ try_autolink(d, parent, last_sib, p, en, txt_st) of
    | ~Some_vt(q) => Some_vt(q)
    | ~None_vt() => try_html(d, parent, last_sib, p, en, txt_st, depth)

(* "%%comment%%": hidden in read view. *)
fun try_comment{t,p,en:nat | p + 2 <= en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int
): Option_vt(inl_end(p, en)) =
    if is_byte_in(d, p + 1, en, CHAR_PERCENT) then (
        case+ find_pair_at(d, p + 2, en, CHAR_PERCENT, CHAR_PERCENT) of
        | ~Some_vt(c) => let
                val () = emit_text(d, parent, last_sib, txt_st, p)
                val c_end = c + 2
                val node = doc_node_add(d, KComment, p, c_end, parent, last_sib, 0, FL_CLOSED)
            in
                if ige(node, 0) then let
                    val m1 = doc_node_add(d, KMark, p, p + 2, node, ~1, 0, 0)
                    val raw = (
                        if igt(c, p + 2) then
                            doc_node_add(d, KRaw, p + 2, c, node, m1, 0, FL_READ_HIDDEN)
                        else
                            m1
                    )
                    val _ = doc_node_add(d, KMark, c, c_end, node, raw, 0, 0)
                    val () = doc_node_close(d, node, c_end, p + 2, c)
                    val () = last_sib := node
                in
                    Some_vt(c_end)
                end else
                    None_vt()
            end
        | ~None_vt() => None_vt()
    ) else
        None_vt()

(* "[^id]": a footnote reference, drawn as a superscript id. The id has no space. *)
fun try_fnref{t,p,en:nat | p + 2 <= en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int
): Option_vt(inl_end(p, en)) =
    case+ find_char_at(d, p + 2, en, CHAR_RBRACKET) of
    | ~Some_vt(c) =>
        if c > p + 2 then (
            if c <= scan_url_end_at(d, p + 2, en) then let
                val () = emit_text(d, parent, last_sib, txt_st, p)
                val node = doc_node_add(
                    d,
                    KFnInline,
                    p,
                    c + 1,
                    parent,
                    last_sib,
                    0,
                    iadd(FL_CLOSED, FL_SUP)
                )
            in
                if ige(node, 0) then let
                    val m1 = doc_node_add(d, KMark, p, p + 2, node, ~1, 0, 0)
                    val raw = doc_node_add(d, KRaw, p + 2, c, node, m1, 0, 0)
                    val _ = doc_node_add(d, KMark, c, c + 1, node, raw, 0, 0)
                    val () = doc_node_close(d, node, c + 1, p + 2, c)
                    val () = last_sib := node
                in
                    Some_vt(c + 1)
                end else
                    None_vt()
            end else
                None_vt()
        ) else
            None_vt()
    | ~None_vt() => None_vt()

(* "^[text]": an inline footnote; the brackets are marks, the text is inline text. *)
fun try_inline_fn{t,p,en:nat | p + 2 <= en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int,
    depth: int
): Option_vt(inl_end(p, en)) =
    case+ find_char_at(d, p + 2, en, CHAR_RBRACKET) of
    | ~Some_vt(c) =>
        if c > p + 2 then let
            val () = emit_text(d, parent, last_sib, txt_st, p)
            val node = doc_node_add(d, KFnInline, p, c + 1, parent, last_sib, 0, FL_CLOSED)
        in
            if ige(node, 0) then let
                val m1 = doc_node_add(d, KMark, p, p + 2, node, ~1, 0, 0)
                var ch_sib: NodeRef = m1
                val () = inl_parse_depth(d, node, p + 2, c, iadd(depth, 1), ch_sib)
                val _ = doc_node_add(d, KMark, c, c + 1, node, ch_sib, 0, 0)
                val () = doc_node_close(d, node, c + 1, p + 2, c)
                val () = last_sib := node
            in
                Some_vt(c + 1)
            end else
                None_vt()
        end else
            None_vt()
    | ~None_vt() => None_vt()

(* "^": only "^[" starts a construct (a block id is cut off before the scan). *)
fun dispatch_caret{t,p,en:nat | p < en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int,
    depth: int
): Option_vt(inl_end(p, en)) =
    if p + 1 < en then (
        if ieq(doc_byte_at(d, p + 1), CHAR_LBRACKET) then
            try_inline_fn(d, parent, last_sib, p, en, txt_st, depth)
        else
            None_vt()
    ) else
        None_vt()
