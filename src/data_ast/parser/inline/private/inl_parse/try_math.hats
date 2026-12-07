fun try_math{t,p,en:nat | p < en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int
): Option_vt(inl_end(p, en)) =
    if en - p > 1 then (
        if ieq(doc_byte_at(d, pos_add(p, en, 1)), CHAR_DOLLAR) then
            try_mathb(d, parent, last_sib, p, en, txt_st)
        else
            try_math_single(d, parent, last_sib, p, en, txt_st)
    ) else
        try_math_single(d, parent, last_sib, p, en, txt_st)

fun is_tag_char(b: int): bool =
    (ige(b, CHAR_UPPER_A) andalso ile(b, CHAR_UPPER_Z))
        orelse (ige(b, CHAR_LOWER_A) andalso ile(b, CHAR_LOWER_Z))
        orelse (ige(b, CHAR_ZERO) andalso ile(b, CHAR_NINE))
        orelse ieq(b, CHAR_UNDERSCORE)
        orelse ieq(b, CHAR_MINUS)
        orelse ieq(b, CHAR_SLASH)

fun is_digit_byte(b: int): bool = ige(b, CHAR_ZERO) andalso ile(b, CHAR_NINE)

(* A tag starts with a letter, a digit or an underscore. *)
fun is_tag_start(b: int): bool =
    (ige(b, CHAR_UPPER_A) andalso ile(b, CHAR_UPPER_Z))
        orelse (ige(b, CHAR_LOWER_A) andalso ile(b, CHAR_LOWER_Z))
        orelse is_digit_byte(b)
        orelse ieq(b, CHAR_UNDERSCORE)

(* The end of the run of tag characters from p: p <= q <= e. *)
fun scan_tag_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if is_tag_char(doc_byte_at(d, p)) then
            scan_tag_end_at(d, pos_add(p, e, 1), e)
        else
            p
    ) else
        p

(* Does [p, e) hold a byte that is not a digit? A tag of digits only is no tag. *)
fun has_nondigit_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): bool =
    if p < e then (
        if is_digit_byte(doc_byte_at(d, p)) then
            has_nondigit_at(d, pos_add(p, e, 1), e)
        else
            true
    ) else
        false

fun try_tag{t,p,en:nat | p < en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int,
    orig_st: int
): Option_vt(inl_end(p, en)) =
    if en - p > 1 then let
        val p1 = pos_add(p, en, 1)
    in
        if is_tag_start(doc_byte_at(d, p1)) then (
            if ieq(p, orig_st) orelse is_space_tab_in(d, p - 1, en) then let
                val t_end = scan_tag_end_at(d, pos_add(p, en, 2), en)
            in
                if has_nondigit_at(d, p1, t_end) then let
                    val () = emit_text(d, parent, last_sib, txt_st, p)
                    val tag = doc_node_add(d, KTag, p, t_end, parent, last_sib, 0, 0)
                in
                    if ige(tag, 0) then
                        (last_sib := tag; Some_vt(t_end))
                    else
                        None_vt()
                end else
                    None_vt()
            end else
                None_vt()
        ) else
            None_vt()
    end else
        None_vt()

fun try_bare_url{t,p,en:nat | p < en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int
): Option_vt(inl_end(p, en)) =
    case+ check_url_prefix(d, p, en) of
    | ~Some_vt(pre) => let
            val u_end = scan_url_end_at(d, pos_add(p, en, pre), en)
            val () = emit_text(d, parent, last_sib, txt_st, p)
            val url = doc_node_add(d, KUrl, p, u_end, parent, last_sib, 0, FL_BARE)
        in
            if ige(url, 0) then
                (last_sib := url; Some_vt(u_end))
            else
                None_vt()
        end
    | ~None_vt() => None_vt()

fun dispatch_escape{t,p,en:nat | p < en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int
): Option_vt(inl_end(p, en)) =
    if en - p > 1 then (
        if is_ascii_punct(doc_byte_at(d, pos_add(p, en, 1))) then let
            val () = emit_text(d, parent, last_sib, txt_st, p)
            val p2 = pos_add(p, en, 2)
            val esc = doc_node_add(d, KEscape, p, p2, parent, last_sib, 0, 0)
            val () = if ige(esc, 0) then last_sib := esc else ()
        in
            Some_vt(p2)
        end else
            None_vt()
    ) else
        None_vt()

(* "!": "![[" embeds, "![" is an image, anything else is plain text. *)
fun dispatch_bang{t,p,en,dp:nat | p < en; en <= t; dp < INLINE_DEPTH_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int,
    depth: int(dp)
): Option_vt(inl_end(p, en)) =
    if en - p > 1 then (
        if ieq(doc_byte_at(d, pos_add(p, en, 1)), CHAR_LBRACKET) then (
            if en - p > 2 then (
                if ieq(doc_byte_at(d, pos_add(p, en, 2)), CHAR_LBRACKET) then
                    try_wiki(d, parent, last_sib, p, en, txt_st, WikiOpenEmbed())
                else
                    try_link_or_image(d, parent, last_sib, p, en, txt_st, depth, LinkOpenImage())
            ) else
                try_link_or_image(d, parent, last_sib, p, en, txt_st, depth, LinkOpenImage())
        ) else
            None_vt()
    ) else
        None_vt()

(* "[": "[[" is a wiki link, "[" a link. *)
fun dispatch_lbracket{t,p,en,dp:nat | p < en; en <= t; dp < INLINE_DEPTH_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int,
    depth: int(dp)
): Option_vt(inl_end(p, en)) =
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
fun parse_delim3{t,p,en,dp:nat | p + 3 <= en; en <= t; dp < INLINE_DEPTH_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int,
    depth: int(dp),
    ch: int,
    flags: int
): Option_vt(inl_end(p, en)) = let
    val inner_st = pos_add(p, en, 3)
in
    if ieq(ch, CHAR_UNDERSCORE) andalso word_before(d, p) then
        None_vt()
    else
        case+ find_closer_triple_at(d, inner_st, en, ch) of
        | ~Some_vt(c_pos) =>
            if c_pos > inner_st then let
                val () = emit_text(d, parent, last_sib, txt_st, p)
                val d_end = pos_add(c_pos, en, 3)
                val it = doc_node_add(d, KItalic, p, d_end, parent, last_sib, 0, flags)
            in
                if ige(it, 0) then let
                    val p1 = pos_add(p, en, 1)
                    val bd_end = pos_add(c_pos, en, 2)
                    val m1 = doc_node_add(d, KMark, p, p1, it, ~1, 0, 0)
                    val bd = doc_node_add(d, KBold, p1, bd_end, it, m1, 0, flags)
                in
                    if ige(bd, 0) then let
                        val b1 = doc_node_add(d, KMark, p1, inner_st, bd, ~1, 0, 0)
                        var ch_sib: NodeRef = b1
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
                end else
                    None_vt()
            end else
                None_vt()
        | ~None_vt() => None_vt()
end

fun delim_triple_or_pair{t,p,en,dp:nat | p + 2 <= en; en <= t; dp < INLINE_DEPTH_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int,
    depth: int(dp),
    ch: int,
    k2: NodeKind,
    flags: int
): Option_vt(inl_end(p, en)) =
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
fun dispatch_delim_single{t,p,en,dp:nat | p < en; en <= t; dp < INLINE_DEPTH_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int,
    depth: int(dp),
    ch: int,
    k1: NodeKind,
    flags: int,
    run: DelimRun
): Option_vt(inl_end(p, en)) =
    case+ run of
    | DelimPairOrSingle() => parse_delim1(d, parent, last_sib, p, en, txt_st, depth, ch, k1, flags)
    | DelimPairOnly() => None_vt()

(* A doubled delimiter (bold/strike/highlight) or, for * and _, a single one. *)
fun dispatch_delim{t,p,en,dp:nat | p < en; en <= t; dp < INLINE_DEPTH_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int,
    depth: int(dp),
    ch: int,
    k2: NodeKind,
    k1: NodeKind,
    flags: int,
    run: DelimRun
): Option_vt(inl_end(p, en)) =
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
fun dispatch_syntax{t,p,en,dp:nat | p < en; en <= t; dp < INLINE_DEPTH_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    depth: int(dp),
    txt_st: int,
    orig_st: int,
    b: int
): Option_vt(inl_end(p, en)) =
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
fun scan_inlines_at{t,p,en,dp:nat | p <= en; en <= t; dp < INLINE_DEPTH_MAX} .<en-p>. (
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    depth: int(dp),
    txt_st: int,
    orig_st: int
): void =
    if p < en then let
        val b = doc_byte_at(d, p)
    in
        case+ dispatch_syntax(d, parent, last_sib, p, en, depth, txt_st, orig_st, b) of
        | ~Some_vt(np) => scan_inlines_at(d, parent, last_sib, np, en, depth, np, orig_st)
        | ~None_vt() =>
            scan_inlines_at(d, parent, last_sib, pos_add(p, en, 1), en, depth, txt_st, orig_st)
    end else
        emit_text(d, parent, last_sib, txt_st, en)

fun inl_scan_depth{t,s,e,dp:nat | s <= e; e <= t; dp <= INLINE_DEPTH_MAX}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    st: int(s),
    en: int(e),
    depth: int(dp),
    last_sib: &NodeRef >> _
): void =
    if st >= en then
        ()
    else if depth >= MAX_INLINE_DEPTH then
        emit_text(d, parent, last_sib, st, en)
    else
        scan_inlines_at(d, parent, last_sib, st, en, depth, st, st)

(* A block id: the block ends with "^id" (letters, digits, '-') that starts the
   block's text or follows a space or tab. Obsidian hides it when the block is
   read; here it becomes a mark, which preview hides and the caret line shows. *)
fun blockid_ws(b: int): bool =
    ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB) orelse ieq(b, CHAR_LF) orelse ieq(b, CHAR_CR)

fun blockid_byte(b: int): bool =
    (ige(b, CHAR_LOWER_A) andalso ile(b, 122))
        orelse (ige(b, 65) andalso ile(b, 90))
        orelse (ige(b, CHAR_ZERO) andalso ile(b, 57))
        orelse ieq(b, CHAR_MINUS)

(* The end of [s, e) without its trailing whitespace / the start of its trailing id bytes. *)
fun trail_ws_at{n,t,s,e:nat | s <= e; e <= t} .<e-s>. (
    d: !DocOf(n, t),
    s: int(s),
    e: int(e)
): [r:nat | s <= r; r <= e] int(r) =
    if e > s then (
        if blockid_ws(doc_byte_at(d, e - 1)) then
            trail_ws_at(d, s, e - 1)
        else
            e
    ) else
        e

fun trail_id_at{n,t,s,e:nat | s <= e; e <= t} .<e-s>. (
    d: !DocOf(n, t),
    s: int(s),
    e: int(e)
): [r:nat | s <= r; r <= e] int(r) =
    if e > s then (
        if blockid_byte(doc_byte_at(d, e - 1)) then
            trail_id_at(d, s, e - 1)
        else
            e
    ) else
        e

fun inl_parse_marked{t,s,c,w,e:nat | s < c; c < w; w <= e; e <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    st: int(s),
    caret: int(c),
    we: int(w),
    en: int(e),
    last_sib: &NodeRef >> _
): void = let
    val () = inl_scan_depth(d, parent, st, caret, 0, last_sib)
    val m = doc_node_add(d, KMark, caret, we, parent, last_sib, 0, 0)
    val () = if ige(m, 0) then last_sib := m else ()
in
    emit_text(d, parent, last_sib, we, en)
end

(* A line of block text (depth 0) may end with a block id. *)
implement inl_parse_depth(d, parent, st, en, depth, last_sib) = let
    val we = trail_ws_at(d, st, en)
    val ls = trail_id_at(d, st, we)
in
    if ls < we then (
        if ls - st >= 2 then (
            if ieq(doc_byte_at(d, ls - 1), CHAR_CARET) then (
                if blockid_ws(doc_byte_at(d, ls - 2)) then
                    inl_parse_marked(d, parent, st, ls - 1, we, en, last_sib)
                else
                    inl_scan_depth(d, parent, st, en, depth, last_sib)
            ) else
                inl_scan_depth(d, parent, st, en, depth, last_sib)
        ) else
            inl_scan_depth(d, parent, st, en, depth, last_sib)
    ) else
        inl_scan_depth(d, parent, st, en, depth, last_sib)
end

(* The content of a construct (depth >= 1) is scanned as it is: no block id. *)
implement inl_parse_nested(d, parent, st, en, depth, last_sib) =
    inl_scan_depth(d, parent, st, en, depth, last_sib)

implement inl_parse(d, blk_idx, st, en) = let
    var last_sib: NodeRef = ~1
in
    inl_parse_depth(d, blk_idx, st, en, 0, last_sib)
end
