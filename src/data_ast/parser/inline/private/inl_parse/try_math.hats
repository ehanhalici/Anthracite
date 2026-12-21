fun try_math{n0,t,p,en:nat | p < en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) =
    if en - p <= 1 then
        try_math_single(d, parent, last_sib, p, en, txt_st)
    else if ieq(doc_byte_at(d, pos_add(p, en, 1)), CHAR_DOLLAR) then
        try_mathb(d, parent, last_sib, p, en, txt_st)
    else
        try_math_single(d, parent, last_sib, p, en, txt_st)

fun is_tag_char(b: DocByte):<1> bool =
    is_ascii_alpha(b)
        orelse is_ascii_digit(b)
        orelse ieq(b, CHAR_UNDERSCORE)
        orelse ieq(b, CHAR_MINUS)
        orelse ieq(b, CHAR_SLASH)

(* A tag starts with a letter, a digit or an underscore. *)
fun is_tag_start(b: DocByte):<1> bool =
    is_ascii_alpha(b) orelse is_ascii_digit(b) orelse ieq(b, CHAR_UNDERSCORE)

(* The end of the run of tag characters from p: p <= q <= e. *)
fun scan_tag_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> [q:nat | p <= q; q <= e] int(q) =
    if p >= e then
        p
    else if is_tag_char(doc_byte_at(d, p)) then
        scan_tag_end_at(d, pos_add(p, e, 1), e)
    else
        p

(* Does [p, e) hold a byte that is not a digit? A tag of digits only is no tag. *)
fun has_nondigit_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> bool =
    if p < e then (
        if is_ascii_digit(doc_byte_at(d, p)) then
            has_nondigit_at(d, pos_add(p, e, 1), e)
        else
            true
    ) else
        false

(* A tag opens at the start o of the text or after a space or tab. *)
fun tag_opens{n,t,o,p,en:nat | o <= p; p < en; en <= t}(
    d: !DocOf(n, t),
    orig_st: int(o),
    p: int(p),
    en: int(en)
):<1> bool =
    if p > orig_st then
        is_space_tab_in(d, p - 1, en)
    else
        true

fun try_tag{n0,t,o,p,en:nat | o <= p; p < en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    orig_st: int(o)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) =
    if en - p <= 1 then
        None_vt()
    else let
        val p1 = pos_add(p, en, 1)
    in
        if not(is_tag_start(doc_byte_at(d, p1))) then
            None_vt()
        else if not(tag_opens(d, orig_st, p, en)) then
            None_vt()
        else let
            val t_end = scan_tag_end_at(d, pos_add(p, en, 2), en)
        in
            if not(has_nondigit_at(d, p1, t_end)) then
                None_vt()
            else let
                val () = emit_text(d, parent, last_sib, txt_st, p)
                val tag = doc_node_add(d, KTag, p, t_end, parent, last_sib, 0, 0)
            in
                if tag >= 0 then
                    (last_sib := tag; Some_vt(t_end))
                else
                    None_vt()
            end
        end
    end

fun try_bare_url{n0,t,p,en:nat | p < en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) =
    case+ check_url_prefix(d, p, en) of
    | ~Some_vt(pre) => let
            val u_end = scan_url_end_at(d, pos_add(p, en, pre), en)
            val () = emit_text(d, parent, last_sib, txt_st, p)
            val url = doc_node_add(d, KUrl, p, u_end, parent, last_sib, 0, FL_BARE)
        in
            if url >= 0 then
                (last_sib := url; Some_vt(u_end))
            else
                None_vt()
        end
    | ~None_vt() => None_vt()

fun dispatch_escape{n0,t,p,en:nat | p < en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) =
    if en - p <= 1 then
        None_vt()
    else if is_ascii_punct(doc_byte_at(d, pos_add(p, en, 1))) then let
        val () = emit_text(d, parent, last_sib, txt_st, p)
        val p2 = pos_add(p, en, 2)
        val esc = doc_node_add(d, KEscape, p, p2, parent, last_sib, 0, 0)
        val () = last_sib := child_or(esc, last_sib)
    in
        Some_vt(p2)
    end else
        None_vt()

(* "!": "![[" embeds, "![" is an image, anything else is plain text. *)
fun dispatch_bang{n0,t,p,en,dp:nat | p < en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) =
    if en - p <= 1 then
        None_vt()
    else if not(ieq(doc_byte_at(d, pos_add(p, en, 1)), CHAR_LBRACKET)) then
        None_vt()
    else if en - p <= 2 then
        try_link_or_image(d, parent, last_sib, p, en, txt_st, depth, LinkOpenImage())
    else if ieq(doc_byte_at(d, pos_add(p, en, 2)), CHAR_LBRACKET) then
        try_wiki(d, parent, last_sib, p, en, txt_st, WikiOpenEmbed())
    else
        try_link_or_image(d, parent, last_sib, p, en, txt_st, depth, LinkOpenImage())

(* "[": "[[" is a wiki link, "[" a link. *)
fun dispatch_lbracket{n0,t,p,en,dp:nat | p < en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) =
    if en - p > 1 then let
        val next = doc_byte_at(d, pos_add(p, en, 1))
    in
        if ieq(next, CHAR_LBRACKET) then
            try_wiki(d, parent, last_sib, p, en, txt_st, WikiOpenLink())
        else if ieq(next, CHAR_CARET) then (
            case+ try_fnref(d, parent, last_sib, p, en, txt_st) of
            | ~Some_vt(q) => Some_vt(q)
            | ~None_vt() =>
                try_link_or_image(d, parent, last_sib, p, en, txt_st, depth, LinkOpenText())
        ) else
            try_link_or_image(d, parent, last_sib, p, en, txt_st, depth, LinkOpenText())
    end else
        try_link_or_image(d, parent, last_sib, p, en, txt_st, depth, LinkOpenText())

(* Three delimiters at p: italic around bold, closed by the run of three. Without
   such a closer the caller reads them as a pair and a rest. *)
fun parse_delim3{n0,t,p,en,dp:nat | p + 3 <= en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp),
    ch: DocByte,
    flags: NodeFlags
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val inner_st = pos_add(p, en, 3)
in
    if ieq(ch, CHAR_UNDERSCORE) andalso word_before(d, p) then
        None_vt()
    else
        case+ find_closer_triple_at(d, inner_st, en, ch) of
        | ~Some_vt(c_pos) =>
            if c_pos <= inner_st then
                None_vt()
            else let
                val () = emit_text(d, parent, last_sib, txt_st, p)
                val d_end = pos_add(c_pos, en, 3)
                val it = doc_node_add(d, KItalic, p, d_end, parent, last_sib, 0, flags)
            in
                if it < 0 then
                    None_vt()
                else let
                    val p1 = pos_add(p, en, 1)
                    val bd_end = pos_add(c_pos, en, 2)
                    val m1 = doc_node_add(d, KMark, p, p1, it, ~1, 0, 0)
                    val bd = doc_node_add(d, KBold, p1, bd_end, it, m1, 0, flags)
                in
                    if bd >= 0 then let
                        val b1 = doc_node_add(d, KMark, p1, inner_st, bd, ~1, 0, 0)
                        var ch_sib: NodeRef
                        val () = ch_sib := b1
                        val () = inl_parse_nested(d, bd, inner_st, c_pos, depth + 1, ch_sib)
                        (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
                        val _ = doc_node_add(d, KMark, c_pos, bd_end, bd, ch_sib, 0, 0)
                        val () = doc_node_close(d, bd, bd_end, inner_st, c_pos)
                        (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
                        val _ = doc_node_add(d, KMark, bd_end, d_end, it, bd, 0, 0)
                        val () = doc_node_close(d, it, d_end, p1, bd_end)
                        val () = last_sib := it
                    in
                        Some_vt(d_end)
                    end else
                        None_vt()
                end
            end
        | ~None_vt() => None_vt()
end

fun delim_triple_or_pair
    {n0,t,p,en,dp:nat | p + 2 <= en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp),
    ch: DocByte,
    k2: NodeKind,
    flags: NodeFlags
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) =
    if en - p > 2 then (
        if ieq(doc_byte_at(d, pos_add(p, en, 2)), ch) then (
            case+ parse_delim3(d, parent, last_sib, p, en, txt_st, depth, ch, flags) of
            | ~Some_vt(q) => Some_vt(q)
            | ~None_vt() => parse_delim2(d, parent, last_sib, p, en, txt_st, depth, ch, k2, flags)
        ) else
            parse_delim2(d, parent, last_sib, p, en, txt_st, depth, ch, k2, flags)
    ) else
        parse_delim2(d, parent, last_sib, p, en, txt_st, depth, ch, k2, flags)

(* The delimiter at p is not doubled: a single one is a construct for * and _ only. *)
fun dispatch_delim_single
    {n0,t,p,en,dp:nat | p < en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp),
    ch: DocByte,
    k1: NodeKind,
    flags: NodeFlags,
    run: DelimRun
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) =
    case+ run of
    | DelimPairOrSingle() => parse_delim1(d, parent, last_sib, p, en, txt_st, depth, ch, k1, flags)
    | DelimPairOnly() => None_vt()

(* A doubled delimiter (bold/strike/highlight) or, for * and _, a single one. *)
fun dispatch_delim{n0,t,p,en,dp:nat | p < en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    depth: int(dp),
    ch: DocByte,
    k2: NodeKind,
    k1: NodeKind,
    flags: NodeFlags,
    run: DelimRun
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) =
    if en - p > 1 then (
        if ieq(doc_byte_at(d, pos_add(p, en, 1)), ch) then (
            case+ run of
            | DelimPairOrSingle() =>
                delim_triple_or_pair(d, parent, last_sib, p, en, txt_st, depth, ch, k2, flags)
            | DelimPairOnly() =>
                parse_delim2(d, parent, last_sib, p, en, txt_st, depth, ch, k2, flags)
        ) else
            dispatch_delim_single(d, parent, last_sib, p, en, txt_st, depth, ch, k1, flags, run)
    ) else
        dispatch_delim_single(d, parent, last_sib, p, en, txt_st, depth, ch, k1, flags, run)

(* b is the byte at p, inside [p, en). A byte starts at most one construct, so
   the chain is a dispatch on b; a construct that declines leaves the scan one
   byte on. *)
fun dispatch_syntax
    {n0,t,o,p,en,dp:nat | o <= p; p < en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    depth: int(dp),
    txt_st: DocPos,
    orig_st: int(o),
    b: DocByte
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) =
    if ieq(b, CHAR_BACKSLASH) then
        dispatch_escape(d, parent, last_sib, p, en, txt_st)
    else if ieq(b, CHAR_BACKTICK) then
        try_codespan(d, parent, last_sib, p, en, txt_st)
    else if ieq(b, CHAR_EXCL) then
        dispatch_bang(d, parent, last_sib, p, en, txt_st, depth)
    else if ieq(b, CHAR_LBRACKET) then
        dispatch_lbracket(d, parent, last_sib, p, en, txt_st, depth)
    else if ieq(b, CHAR_STAR) then
        dispatch_delim(
            d,
            parent,
            last_sib,
            p,
            en,
            txt_st,
            depth,
            42,
            KBold,
            KItalic,
            0,
            DelimPairOrSingle()
        )
    else if ieq(b, CHAR_UNDERSCORE) then
        dispatch_delim(
            d,
            parent,
            last_sib,
            p,
            en,
            txt_st,
            depth,
            95,
            KBold,
            KItalic,
            FL_UNDERSCORE,
            DelimPairOrSingle()
        )
    else if ieq(b, CHAR_TILDE) then
        dispatch_delim(
            d,
            parent,
            last_sib,
            p,
            en,
            txt_st,
            depth,
            126,
            KStrike,
            KStrike,
            0,
            DelimPairOnly()
        )
    else if ieq(b, CHAR_EQUAL) then
        dispatch_delim(
            d,
            parent,
            last_sib,
            p,
            en,
            txt_st,
            depth,
            61,
            KHigh,
            KHigh,
            0,
            DelimPairOnly()
        )
    else if ieq(b, CHAR_DOLLAR) then
        try_math(d, parent, last_sib, p, en, txt_st)
    else if ieq(b, CHAR_HASH) then
        try_tag(d, parent, last_sib, p, en, txt_st, orig_st)
    else if ieq(b, CHAR_CARET) then
        dispatch_caret(d, parent, last_sib, p, en, txt_st, depth)
    else if ieq(b, CHAR_LT) then
        dispatch_lt(d, parent, last_sib, p, en, txt_st, depth)
    else if ieq(b, CHAR_PERCENT) then (
        if en - p > 1 then
            try_comment(d, parent, last_sib, p, en, txt_st)
        else
            None_vt()
    ) else if ieq(b, 104) then
        try_bare_url(d, parent, last_sib, p, en, txt_st)
    else
        None_vt()

(* One byte or one construct per step: a construct ends strictly after p (the
   type of its result), or the scan moves one byte on, so en - p falls. *)
fun scan_inlines_at
    {n0,t,o,p,en,dp:nat | o <= p; p <= en; en <= t; dp < INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}
    .<en-p>.
(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    depth: int(dp),
    txt_st: DocPos,
    orig_st: int(o)
):<1> #[n1:nat | n0 <= n1] void =
    if p < en then let
        val b = doc_byte_at(d, p)
    in
        case+ dispatch_syntax(d, parent, last_sib, p, en, depth, txt_st, orig_st, b) of
        | ~Some_vt(np) => scan_inlines_at(d, parent, last_sib, np, en, depth, np, orig_st)
        | ~None_vt() =>
            scan_inlines_at(d, parent, last_sib, pos_add(p, en, 1), en, depth, txt_st, orig_st)
    end else
        emit_text(d, parent, last_sib, txt_st, en)

fun inl_scan_depth{n0,t,s,e,dp:nat | s <= e; e <= t; dp <= INLINE_DEPTH_MAX; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    st: int(s),
    en: int(e),
    depth: int(dp),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1)
):<1> #[n1:nat | n0 <= n1] void =
    if st >= en then
        ()
    else if depth >= MAX_INLINE_DEPTH then
        emit_text(d, parent, last_sib, st, en)
    else
        scan_inlines_at(d, parent, last_sib, st, en, depth, st, st)

(* A block id: the block ends with "^id" (letters, digits, '-') that starts the
   block's text or follows a space or tab. Obsidian hides it when the block is
   read; here it becomes a mark, which preview hides and the caret line shows. *)
(* The end of [s, e) without its trailing whitespace / the start of its trailing id bytes. *)
fun trail_ws_at{n,t,s,e:nat | s <= e; e <= t} .<e-s>. (
    d: !DocOf(n, t),
    s: int(s),
    e: int(e)
):<1> [r:nat | s <= r; r <= e] int(r) =
    if e <= s then
        e
    else if is_text_blank(doc_byte_at(d, e - 1)) then
        trail_ws_at(d, s, e - 1)
    else
        e

fun trail_id_at{n,t,s,e:nat | s <= e; e <= t} .<e-s>. (
    d: !DocOf(n, t),
    s: int(s),
    e: int(e)
):<1> [r:nat | s <= r; r <= e] int(r) =
    if e <= s then
        e
    else if is_block_id_byte(doc_byte_at(d, e - 1)) then
        trail_id_at(d, s, e - 1)
    else
        e

fun inl_parse_marked{n0,t,s,c,w,e:nat | s < c; c < w; w <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    st: int(s),
    caret: int(c),
    we: int(w),
    en: int(e),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1)
):<1> #[n1:nat | n0 <= n1] void = let
    val () = inl_scan_depth(d, parent, st, caret, 0, last_sib)
    val m = doc_node_add(d, KMark, caret, we, parent, last_sib, 0, 0)
    val () = last_sib := child_or(m, last_sib)
in
    emit_text(d, parent, last_sib, we, en)
end

(* The caret of a block id that ends the text [st, we), its letters being [ls, we): a blank and a
   caret stand before them; ~1 when there is no block id. *)
fun blockid_caret{n,t,s,l,w:nat | s <= l; l <= w; w <= t}(
    d: !DocOf(n, t),
    st: int(s),
    ls: int(l),
    we: int(w)
):<1> [c:int | c == ~1 || (s < c && c < w)] int(c) =
    if ls >= we then
        ~1
    else if ls - st < 2 then
        ~1
    else if not(ieq(doc_byte_at(d, ls - 1), CHAR_CARET)) then
        ~1
    else if is_text_blank(doc_byte_at(d, ls - 2)) then
        ls - 1
    else
        ~1

(* A line of block text (depth 0) may end with a block id. *)
implement inl_parse_depth(d, parent, st, en, depth, last_sib) = let
    val we = trail_ws_at(d, st, en)
    val ls = trail_id_at(d, st, we)
    val caret = blockid_caret(d, st, ls, we)
in
    if caret >= 0 then
        inl_parse_marked(d, parent, st, caret, we, en, last_sib)
    else
        inl_scan_depth(d, parent, st, en, depth, last_sib)
end

(* The content of a construct (depth >= 1) is scanned as it is: no block id. *)
implement inl_parse_nested(d, parent, st, en, depth, last_sib) =
    inl_scan_depth(d, parent, st, en, depth, last_sib)
