(* The constructs below are tried at p (p < en) over [p, en). Each returns the
   end q of what it built with the proof p < q <= en, or None_vt when it
   declines; the scan then moves on to q, so en - p falls by the type. The
   searches they use (find_char_at, find_pair_at, find_bt_run_at,
   scan_*_end_at) return positions inside the range, so every end below is
   an index sum the solver checks. A nested scan runs one level deeper: the
   depth is a static index below INLINE_DEPTH_MAX, so depth + 1 is proven. *)

(* A closed wiki link [[inner_st .. c_pos]]: the node over p .. c_pos + 2, then its
   children. The target ends at the pipe when there is one. *)
fun wiki_closed_pipe
    {n0,t,p,s,q,c,en,m:nat | p <= s; s <= q; q < c; c + 2 <= en; en <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    open: WikiOpen(m),
    inner_st: int(s),
    pipe: int(q),
    c_pos: int(c)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val w_end = pos_add(c_pos, en, 2)
    val k = wiki_node_kind(open, d, inner_st, pipe)
    val w_node = doc_node_add(d, k, p, w_end, parent, last_sib, 0, FL_CLOSED)
in
    if w_node >= 0 then let
        val () = wiki_attach_pipe(d, w_node, p, inner_st, pipe, c_pos, w_end)
        val () = last_sib := w_node
    in
        Some_vt(w_end)
    end else
        None_vt()
end

fun wiki_closed_plain
    {n0,t,p,s,c,en,m:nat | p <= s; s <= c; c + 2 <= en; en <= t; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    open: WikiOpen(m),
    inner_st: int(s),
    c_pos: int(c)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val w_end = pos_add(c_pos, en, 2)
    val k = wiki_node_kind(open, d, inner_st, c_pos)
    val w_node = doc_node_add(d, k, p, w_end, parent, last_sib, 0, FL_CLOSED)
in
    if w_node >= 0 then let
        val () = wiki_attach_plain(d, w_node, p, inner_st, c_pos, w_end)
        val () = last_sib := w_node
    in
        Some_vt(w_end)
    end else
        None_vt()
end

fun try_wiki{n0,t,p,en,m:nat | p < en; p + m <= en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    open: WikiOpen(m)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val inner_st = pos_add(p, en, wiki_open_len(open))
in
    case+ find_pair_at(d, inner_st, en, 93, 93) of
    | ~Some_vt(c_pos) => let
            val () = emit_text(d, parent, last_sib, txt_st, p)
        in
            case+ find_char_at(d, inner_st, c_pos, 124) of
            | ~Some_vt(q) => wiki_closed_pipe(d, parent, last_sib, p, en, open, inner_st, q, c_pos)
            | ~None_vt() => wiki_closed_plain(d, parent, last_sib, p, en, open, inner_st, c_pos)
        end
    | ~None_vt() =>
        if en > inner_st then
            wiki_unclosed(d, parent, last_sib, p, en, txt_st, open)
        else
            None_vt()
end

(* Two delimiter bytes at p, then the closing pair (the caller read p + 1 < en). *)
fun parse_delim2{n0,t,p,en,dp:nat | p + 2 <= en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp),
    ch: DocByte,
    kind: NodeKind,
    flags: NodeFlags
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val inner_st = pos_add(p, en, 2)
in
    if ieq(ch, CHAR_UNDERSCORE) andalso word_before(d, p) then
        None_vt()
    else
        case+ find_closer_pair_at(d, inner_st, en, ch) of
        | ~Some_vt(c_pos) =>
            if c_pos <= inner_st then
                None_vt()
            else let
                val () = emit_text(d, parent, last_sib, txt_st, p)
                val d_end = pos_add(c_pos, en, 2)
                val node = doc_node_add(d, kind, p, d_end, parent, last_sib, 0, flags)
            in
                if node >= 0 then let
                    val m1 = doc_node_add(d, KMark, p, inner_st, node, ~1, 0, 0)
                    var ch_sib: NodeRef
                    val () = ch_sib := m1
                    val () = inl_parse_nested(d, node, inner_st, c_pos, depth + 1, ch_sib)
                    (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
                    val _ = doc_node_add(d, KMark, c_pos, d_end, node, ch_sib, 0, 0)
                    val () = doc_node_close(d, node, d_end, inner_st, c_pos)
                    val () = last_sib := node
                in
                    Some_vt(d_end)
                end else
                    None_vt()
            end
        | ~None_vt() => None_vt()
end

fun parse_delim1{n0,t,p,en,dp:nat | p < en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp),
    ch: DocByte,
    kind: NodeKind,
    flags: NodeFlags
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val inner_st = pos_add(p, en, 1)
in
    if ieq(ch, CHAR_UNDERSCORE) andalso word_before(d, p) then
        None_vt()
    else
        case+ find_closer_at(d, inner_st, en, ch) of
        | ~Some_vt(c_pos) =>
            if c_pos <= inner_st then
                None_vt()
            else let
                val () = emit_text(d, parent, last_sib, txt_st, p)
                val d_end = pos_add(c_pos, en, 1)
                val node = doc_node_add(d, kind, p, d_end, parent, last_sib, 0, flags)
            in
                if node >= 0 then let
                    val m1 = doc_node_add(d, KMark, p, inner_st, node, ~1, 0, 0)
                    var ch_sib: NodeRef
                    val () = ch_sib := m1
                    val () = inl_parse_nested(d, node, inner_st, c_pos, depth + 1, ch_sib)
                    (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
                    val _ = doc_node_add(d, KMark, c_pos, d_end, node, ch_sib, 0, 0)
                    val () = doc_node_close(d, node, d_end, inner_st, c_pos)
                    val () = last_sib := node
                in
                    Some_vt(d_end)
                end else
                    None_vt()
            end
        | ~None_vt() => None_vt()
end

(* The children of a link over [p, r_p]: the label [l_st, r_b), the two-byte mark at r_b,
   the destination up to r_p and its closing mark; all of it inside [.., en). *)
fun link_add_children
    {n0,t,p,l,rb,rp,en,dp:nat |
        p < l;
        l <= rb;
        rb + 2 <= rp;
        rp < en;
        en <= t;
        dp < INLINE_DEPTH_MAX;
        t <= DOC_TEXT_MAX
    }
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    lnk: NodeRefOf(n0),
    p: int(p),
    l_st: int(l),
    r_b: int(rb),
    r_p: int(rp),
    en: int(en),
    depth: int(dp)
):<1> #[n1:nat | n0 <= n1] void = let
    val m1 = doc_node_add(d, KMark, p, l_st, lnk, ~1, 0, 0)
    var ch_sib: NodeRef
    val () = ch_sib := m1
    val () = inl_parse_nested(d, lnk, l_st, r_b, depth + 1, ch_sib)
    val dest_st = pos_add(r_b, en, 2)
    val m2 = doc_node_add(d, KMark, r_b, dest_st, lnk, ch_sib, 0, 0)
    val dst = doc_node_add(d, KLinkDest, dest_st, r_p, lnk, m2, 0, 0)
    val r_end = pos_add(r_p, en, 1)
    (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
    val _ = doc_node_add(d, KMark, r_p, r_end, lnk, dst, 0, 0)
    val () = doc_node_close(d, lnk, r_end, l_st, r_p)
in
end

fun link_unclosed
    {n0,t,p,l,rb,en,dp,o:nat |
        p < en;
        l <= rb;
        rb + 1 < en;
        en <= t;
        dp < INLINE_DEPTH_MAX;
        t <= DOC_TEXT_MAX
    }
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    l_st: int(l),
    r_b: int(rb),
    depth: int(dp),
    open: LinkOpen(o)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val () = emit_text(d, parent, last_sib, txt_st, p)
    val lnk = doc_node_add(d, link_open_kind(open), p, en, parent, last_sib, 0, FL_ERROR)
in
    if lnk >= 0 then let
        val m1 = doc_node_add(d, KMark, p, l_st, lnk, ~1, 0, FL_ERROR)
        var ch_sib: NodeRef
        val () = ch_sib := m1
        val () = inl_parse_nested(d, lnk, l_st, r_b, depth + 1, ch_sib)
        val dest_st = pos_add(r_b, en, 2)
        val m2 = doc_node_add(d, KMark, r_b, dest_st, lnk, ch_sib, 0, FL_ERROR)
        val dst = add_unless_empty(d, KLinkDest, dest_st, en, lnk, m2, FL_ERROR)
        val () = doc_node_close(d, lnk, en, l_st, en)
        val () = last_sib := lnk
    in
        Some_vt(en)
    end else
        None_vt()
end

(* The image opener "![" at p, with the rest of the range holding at least one more byte. *)
fun img_unclosed{n0,t,p,en:nat | p + 2 <= en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val () = emit_text(d, parent, last_sib, txt_st, p)
    val lnk = doc_node_add(d, KImage, p, en, parent, last_sib, 0, FL_ERROR)
in
    if lnk >= 0 then let
        val inner = pos_add(p, en, 2)
        val m1 = doc_node_add(d, KMark, p, inner, lnk, ~1, 0, FL_ERROR)
        val raw = add_unless_empty(d, KRaw, inner, en, lnk, m1, FL_ERROR)
        val () = doc_node_close(d, lnk, en, inner, en)
        val () = last_sib := lnk
    in
        Some_vt(en)
    end else
        None_vt()
end

(* No "](...)" after the label: an image may still be an unclosed "![" run. The label
   starts at l_st = p + l, the length of the opener. *)
fun link_declined{n0,t,p,l,ls,en:nat | ls == p + l; 1 <= l; ls <= en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    l_st: int(ls),
    open: LinkOpen(l)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) =
    case+ open of
    | LinkOpenImage() =>
        if en > l_st then
            img_unclosed(d, parent, last_sib, p, en, txt_st)
        else
            None_vt()
    | LinkOpenText() => None_vt()

(* A closed link (or image) over p .. r_e + 1: the label [l_st, r_b), the two-byte
   mark at r_b ("](" or "]["), the destination up to r_e and its closing mark. *)
fun link_closed
    {n0,t,p,l,rb,re,en,dp,o:nat |
        p < l;
        l <= rb;
        rb + 2 <= re;
        re < en;
        en <= t;
        dp < INLINE_DEPTH_MAX;
        t <= DOC_TEXT_MAX
    }
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    txt_st: DocPos,
    depth: int(dp),
    open: LinkOpen(o),
    l_st: int(l),
    r_b: int(rb),
    r_e: int(re),
    en: int(en)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val () = emit_text(d, parent, last_sib, txt_st, p)
    val r_end = pos_add(r_e, en, 1)
    val lnk = doc_node_add(d, link_open_kind(open), p, r_end, parent, last_sib, 0, 0)
in
    if lnk >= 0 then (
        link_add_children(d, lnk, p, l_st, r_b, r_e, en, depth);
        last_sib := lnk;
        Some_vt(r_end)
    ) else
        None_vt()
end

(* "[text][http(s)://url]": Obsidian renders it as an external link, so it is read as
   "[text](url)". A label that is not an http(s) address with something after the
   scheme, or one holding a space, is declined and keeps its plain-text reading. *)
fun link_url_ref
    {n0,t,p,l,rb,en,dp:nat |
        p < l;
        l <= rb;
        rb + 1 < en;
        en <= t;
        dp < INLINE_DEPTH_MAX;
        t <= DOC_TEXT_MAX
    }
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp),
    l_st: int(l),
    r_b: int(rb)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val ref_st = pos_add(r_b, en, 2)
in
    case+ check_url_prefix(d, ref_st, en) of
    | ~None_vt() => None_vt()
    | ~Some_vt(pre) => let
            val url_st = pos_add(ref_st, en, pre)
        in
            case+ find_char_at(d, url_st, en, CHAR_RBRACKET) of
            | ~None_vt() => None_vt()
            | ~Some_vt(r_q) =>
                if r_q <= url_st then
                    None_vt()
                else if scan_url_end_at(d, url_st, r_q) = r_q then
                    link_closed(
                        d,
                        parent,
                        last_sib,
                        p,
                        txt_st,
                        depth,
                        LinkOpenText(),
                        l_st,
                        r_b,
                        r_q,
                        en
                    )
                else
                    None_vt()
        end
end

(* What follows the closing "]" of the label, at r_b + 1 < en: "(" a destination, "[" a url
   reference of a plain link, anything else declines. *)
fun link_after_label
    {n0,t,p,o,l,rb,en,dp:nat |
        l == p + o;
        1 <= o;
        l <= rb;
        rb + 1 < en;
        en <= t;
        dp < INLINE_DEPTH_MAX;
        t <= DOC_TEXT_MAX
    }
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp),
    open: LinkOpen(o),
    l_st: int(l),
    r_b: int(rb)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val next = doc_byte_at(d, pos_add(r_b, en, 1))
in
    if ieq(next, CHAR_LPAREN) then (
        case+ find_char_at(d, pos_add(r_b, en, 2), en, 41) of
        | ~Some_vt(r_p) =>
            link_closed(d, parent, last_sib, p, txt_st, depth, open, l_st, r_b, r_p, en)
        | ~None_vt() => link_unclosed(d, parent, last_sib, p, en, txt_st, l_st, r_b, depth, open)
    ) else if ieq(next, CHAR_LBRACKET) then (
        case+ open of
        | LinkOpenText() => (
                case+ link_url_ref(d, parent, last_sib, p, en, txt_st, depth, l_st, r_b) of
                | ~Some_vt(q) => Some_vt(q)
                | ~None_vt() => link_declined(d, parent, last_sib, p, en, txt_st, l_st, open)
            )
        | LinkOpenImage() => link_declined(d, parent, last_sib, p, en, txt_st, l_st, open)
    ) else
        link_declined(d, parent, last_sib, p, en, txt_st, l_st, open)
end

(* The label starts at p + l, the length of the opener: 1 for a link, 2 for an image. *)
fun try_link_or_image
    {n0,t,p,l,en,dp:nat |
        1 <= l;
        l <= 2;
        p + l <= en;
        en <= t;
        dp < INLINE_DEPTH_MAX;
        t <= DOC_TEXT_MAX
    }
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp),
    open: LinkOpen(l)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val l_st = pos_add(p, en, link_open_len(open))
in
    case+ find_char_at(d, l_st, en, 93) of
    | ~Some_vt(r_b) =>
        if en - r_b > 1 then
            link_after_label(d, parent, last_sib, p, en, txt_st, depth, open, l_st, r_b)
        else
            link_declined(d, parent, last_sib, p, en, txt_st, l_st, open)
    | ~None_vt() => link_declined(d, parent, last_sib, p, en, txt_st, l_st, open)
end

fun mathb_unclosed{n0,t,p,en:nat | p + 2 <= en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val () = emit_text(d, parent, last_sib, txt_st, p)
    val m_node = doc_node_add(d, KMathb, p, en, parent, last_sib, 0, FL_ERROR)
in
    if m_node >= 0 then let
        val inner = pos_add(p, en, 2)
        val m1 = doc_node_add(d, KMark, p, inner, m_node, ~1, 0, FL_ERROR)
        val raw = add_unless_empty(d, KRaw, inner, en, m_node, m1, FL_ERROR)
        val () = doc_node_close(d, m_node, en, inner, en)
        val () = last_sib := m_node
    in
        Some_vt(en)
    end else
        None_vt()
end

fun mathb_attach{n0,t,p,c:nat | p + 2 <= c; c <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    m_node: NodeRefOf(n0),
    p: int(p),
    c_pos: int(c),
    m_end: DocPos
):<1> #[n1:nat | n0 <= n1] void = let
    val inner = pos_add(p, c_pos, 2)
    val m1 = doc_node_add(d, KMark, p, inner, m_node, ~1, 0, 0)
    val raw = add_unless_empty(d, KRaw, inner, c_pos, m_node, m1, 0)
    (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
    val _ = doc_node_add(d, KMark, c_pos, m_end, m_node, raw, 0, 0)
    val () = doc_node_close(d, m_node, m_end, inner, c_pos)
in
end

fun try_mathb{n0,t,p,en:nat | p + 2 <= en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) =
    case+ find_pair_at(d, pos_add(p, en, 2), en, 36, 36) of
    | ~Some_vt(c_pos) => let
            val () = emit_text(d, parent, last_sib, txt_st, p)
            val m_end = pos_add(c_pos, en, 2)
            val m_node = doc_node_add(d, KMathb, p, m_end, parent, last_sib, 0, 0)
        in
            if m_node >= 0 then (
                mathb_attach(d, m_node, p, c_pos, m_end);
                last_sib := m_node;
                Some_vt(m_end)
            ) else
                None_vt()
        end
    | ~None_vt() =>
        if en - p > 2 then
            mathb_unclosed(d, parent, last_sib, p, en, txt_st)
        else
            None_vt()

fun math_attach{n0,t,p,c:nat | p + 1 <= c; c <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    m_node: NodeRefOf(n0),
    p: int(p),
    c_pos: int(c),
    m_end: DocPos
):<1> #[n1:nat | n0 <= n1] void = let
    val inner = pos_add(p, c_pos, 1)
    val m1 = doc_node_add(d, KMark, p, inner, m_node, ~1, 0, 0)
    val raw = add_unless_empty(d, KRaw, inner, c_pos, m_node, m1, 0)
    (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
    val _ = doc_node_add(d, KMark, c_pos, m_end, m_node, raw, 0, 0)
    val () = doc_node_close(d, m_node, m_end, inner, c_pos)
in
end

fun try_math_single{n0,t,p,en:nat | p < en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) =
    case+ find_char_at(d, pos_add(p, en, 1), en, 36) of
    | ~Some_vt(c_pos) => let
            val () = emit_text(d, parent, last_sib, txt_st, p)
            val m_end = pos_add(c_pos, en, 1)
            val m_node = doc_node_add(d, KMath, p, m_end, parent, last_sib, 0, 0)
        in
            if m_node >= 0 then (
                math_attach(d, m_node, p, c_pos, m_end);
                last_sib := m_node;
                Some_vt(m_end)
            ) else
                None_vt()
        end
    | ~None_vt() => None_vt()
