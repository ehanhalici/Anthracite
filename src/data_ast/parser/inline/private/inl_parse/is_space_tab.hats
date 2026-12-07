fun is_space_tab(b: int): bool = ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB)

fun is_ascii_punct(b: int): bool =
    (ige(b, CHAR_EXCL) andalso ile(b, CHAR_SLASH))
        orelse (ige(b, CHAR_COLON) andalso ile(b, CHAR_AT))
        orelse (ige(b, CHAR_LBRACKET) andalso ile(b, CHAR_BACKTICK))
        orelse (ige(b, CHAR_LBRACE) andalso ile(b, CHAR_TILDE))

(* The position p + k, which the range [p, e] holds (p + k <= e). It is computed as
   e - ((e - p) - k): a difference of naturals fits an int, so no bound on e is needed. *)
fn pos_add{p,e,k:nat | p + k <= e}(p: int(p), e: int(e), k: int(k)):<> int(p + k) =
    e - ((e - p) - k)

(* How a wiki construct opens, "[[" (a link) or "![[" (an embed); the index is the opener's
   length. *)
datatype WikiOpen(m:int) =
    | WikiOpenLink(2)
    | WikiOpenEmbed(3)

fun wiki_open_len{m:int}(open: WikiOpen(m)): int(m) =
    case+ open of
    | WikiOpenLink() => 2
    | WikiOpenEmbed() => 3

(* How a bracket construct opens, "[" (a link) or "![" (an image); the index is the opener's
   length, so the label starts at p + l. *)
datatype LinkOpen(l:int) =
    | LinkOpenText(1)
    | LinkOpenImage(2)

fun link_open_len{l:int}(open: LinkOpen(l)): int(l) =
    case+ open of
    | LinkOpenText() => 1
    | LinkOpenImage() => 2

fun link_open_kind{l:int}(open: LinkOpen(l)): NodeKind =
    case+ open of
    | LinkOpenText() => KLink
    | LinkOpenImage() => KImage

(* Whether a single delimiter byte is a construct too ('*' and '_'), or only the doubled
   one ('~~' and '=='). *)
datatype DelimRun =
    | DelimPairOnly
    | DelimPairOrSingle

fun emit_text{tD1:nat}(
    d: &DocText(tD1) >> DocText(tD1),
    parent: int,
    last_sib: &NodeRef >> _,
    st: int,
    en: int
): void =
    if igt(en, st) then let
        val node = doc_node_add(d, KText, st, en, parent, last_sib, 0, 0)
    in
        if ige(node, 0) then last_sib := node else ()
    end else
        ()

(* Every scan below runs over a text range [p, e) with p <= e <= t as static
   indices (the entry takes them as static ints); a byte read is under p < e <= t. *)

(* What a construct tried at p over the range [p, e) returns: the end q of what
   it built, as a proof p < q <= e (Some_vt), or that it declined (None_vt).
   The scan then moves to q, so e - p falls by the type of the result. *)
typedef inl_end(p:int,e:int) = [q:int | p < q; q <= e] int(q)

(* Is the byte at i, inside the range [0, e), the byte ch / a space or tab? *)
fun is_byte_in{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int, ch: int): bool =
    case+ doc_byte_in(d, i, e) of
    | @{found = true, at = b} => ieq(b, ch)
    | @{found = false, at = _} => false

fun is_space_tab_in{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int): bool =
    case+ doc_byte_in(d, i, e) of
    | @{found = true, at = b} => is_space_tab(b)
    | @{found = false, at = _} => false

fun is_punct_in{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int): bool =
    case+ doc_byte_in(d, i, e) of
    | @{found = true, at = b} => is_ascii_punct(b)
    | @{found = false, at = _} => false

(* The first byte ch in [p, e): its position q, p <= q < e, or None. *)
fun find_char_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: int
): Option_vt([q:int | p <= q; q < e] int(q)) =
    if p < e then (
        if ieq(doc_byte_at(d, p), ch) then
            Some_vt(p)
        else
            find_char_at(d, pos_add(p, e, 1), e, ch)
    ) else
        None_vt()

(* The first pair b1 b2 in [p, e): its position q, with q + 2 <= e, or None. *)
fun find_pair_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    b1: int,
    b2: int
): Option_vt([q:int | p <= q; q + 2 <= e] int(q)) =
    if e - p > 1 then let
        val p1 = pos_add(p, e, 1)
    in
        if ieq(doc_byte_at(d, p), b1) andalso ieq(doc_byte_at(d, p1), b2) then
            Some_vt(p)
        else
            find_pair_at(d, p1, e, b1, b2)
    end else
        None_vt()

(* A byte inside a word: ASCII letters and digits, and every byte of a non-ASCII
   UTF-8 letter (>= 128). CommonMark: '_' neither opens nor closes inside one. *)
fun word_byte(b: int): bool =
    (ige(b, CHAR_ZERO) andalso ile(b, 57))
        orelse (ige(b, 65) andalso ile(b, 90))
        orelse (ige(b, CHAR_LOWER_A) andalso ile(b, 122))
        orelse ige(b, 128)

(* The byte before p is a word byte (an underscore there cannot open). *)
fun word_before{n,t,p:nat | p <= t}(d: !DocOf(n, t), p: int(p)): bool =
    if p >= 1 then
        word_byte(doc_byte_at(d, p - 1))
    else
        false

(* The first closer ch (single, or the pair ch ch when two) in [p, e); for '_'
   a closer followed by a word byte inside the range is skipped. *)
fun find_closer_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: int
): Option_vt([q:int | p <= q; q < e] int(q)) =
    if p < e then let
        val p1 = pos_add(p, e, 1)
    in
        if ieq(doc_byte_at(d, p), ch) then (
            if ieq(ch, CHAR_UNDERSCORE) then (
                if p1 < e then (
                    if word_byte(doc_byte_at(d, p1)) then
                        find_closer_at(d, p1, e, ch)
                    else
                        Some_vt(p)
                ) else
                    Some_vt(p)
            ) else
                Some_vt(p)
        ) else
            find_closer_at(d, p1, e, ch)
    end else
        None_vt()

fun find_closer_pair_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: int
): Option_vt([q:int | p <= q; q + 2 <= e] int(q)) =
    if e - p > 1 then let
        val p1 = pos_add(p, e, 1)
    in
        if ieq(doc_byte_at(d, p), ch) andalso ieq(doc_byte_at(d, p1), ch) then (
            if ieq(ch, CHAR_UNDERSCORE) then (
                if e - p > 2 then (
                    if word_byte(doc_byte_at(d, pos_add(p, e, 2))) then
                        find_closer_pair_at(d, p1, e, ch)
                    else
                        Some_vt(p)
                ) else
                    Some_vt(p)
            ) else
                Some_vt(p)
        ) else
            find_closer_pair_at(d, p1, e, ch)
    end else
        None_vt()

(* The first run of three ch in [p, e), for '_' not followed by a word byte. *)
fun find_closer_triple_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: int
): Option_vt([q:int | p <= q; q + 3 <= e] int(q)) =
    if e - p > 2 then let
        val p1 = pos_add(p, e, 1)
    in
        if ieq(doc_byte_at(d, p), ch)
            andalso ieq(doc_byte_at(d, p1), ch)
            andalso ieq(doc_byte_at(d, pos_add(p, e, 2)), ch)
        then (
            if ieq(ch, CHAR_UNDERSCORE) then (
                if e - p > 3 then (
                    if word_byte(doc_byte_at(d, pos_add(p, e, 3))) then
                        find_closer_triple_at(d, p1, e, ch)
                    else
                        Some_vt(p)
                ) else
                    Some_vt(p)
            ) else
                Some_vt(p)
        ) else
            find_closer_triple_at(d, p1, e, ch)
    end else
        None_vt()

(* The end of the run of ch starting at p. *)
fun run_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: int
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if ieq(doc_byte_at(d, p), ch) then
            run_end_at(d, pos_add(p, e, 1), e, ch)
        else
            p
    ) else
        p

(* The first backtick run of exactly len in [p, e): its start c, with c + len <= e,
   or None. A run of c >= 1 is skipped whole, and p + 1 is the least step, so
   e - p falls. *)
fun find_bt_run_at{n,t,p,e,len:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    len: int(len)
): Option_vt([c:int | p <= c; c + len <= e] int(c)) =
    if p < e then (
        if ieq(doc_byte_at(d, p), CHAR_BACKTICK) then let
            val q = run_end_at(d, p, e, CHAR_BACKTICK)
        in
            if q - p = len then
                Some_vt(p)
            else if q > p then
                find_bt_run_at(d, q, e, len)
            else
                find_bt_run_at(d, pos_add(p, e, 1), e, len)
        end else
            find_bt_run_at(d, pos_add(p, e, 1), e, len)
    ) else
        None_vt()

fun codespan_unclosed{t,p,en,n:nat | p < en; p + n <= en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int,
    n: int(n)
): Option_vt(inl_end(p, en)) = let
    val () = emit_text(d, parent, last_sib, txt_st, p)
    val cs = doc_node_add(d, KCodeSpan, p, en, parent, last_sib, 0, FL_ERROR)
in
    if ige(cs, 0) then let
        val pn = pos_add(p, en, n)
        val m1 = doc_node_add(d, KMark, p, pn, cs, ~1, 0, FL_ERROR)
        val raw = (
            if igt(en, pn) then
                doc_node_add(d, KRaw, pn, en, cs, m1, 0, FL_ERROR)
            else
                m1
        )
        val () = doc_node_close(d, cs, en, pn, en)
        val () = last_sib := cs
    in
        Some_vt(en)
    end else
        None_vt()
end

(* The backtick at p opens a run of n >= 1 (its end is found from p + 1). *)
fun try_codespan{t,p,en:nat | p < en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int
): Option_vt(inl_end(p, en)) = let
    val q = run_end_at(d, pos_add(p, en, 1), en, CHAR_BACKTICK)
    val n = q - p
in
    case+ find_bt_run_at(d, q, en, n) of
    | ~Some_vt(c_pos) => let
            val () = emit_text(d, parent, last_sib, txt_st, p)
            val span_end = pos_add(c_pos, en, n)
            val cs = doc_node_add(d, KCodeSpan, p, span_end, parent, last_sib, 0, FL_CLOSED)
        in
            if ige(cs, 0) then let
                val pn = pos_add(p, en, n)
                val m1 = doc_node_add(d, KMark, p, pn, cs, ~1, 0, 0)
                val raw = (
                    if igt(c_pos, pn) then
                        doc_node_add(d, KRaw, pn, c_pos, cs, m1, 0, 0)
                    else
                        m1
                )
                (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
                val _ = doc_node_add(d, KMark, c_pos, span_end, cs, raw, 0, 0)
                val () = doc_node_close(d, cs, span_end, pn, c_pos)
                val () = last_sib := cs
            in
                Some_vt(span_end)
            end else
                None_vt()
        end
    | ~None_vt() =>
        if en > q then
            codespan_unclosed(d, parent, last_sib, p, en, txt_st, n)
        else
            None_vt()
end

(* The anchor of a wiki target: the "#" at hash, inside [.., en). *)
fun wiki_add_anchor{tD1,h,e:nat | h < e}(
    d: &DocText(tD1) >> DocText(tD1),
    wiki_node: int,
    m_prev: int,
    hash: int(h),
    en: int(e),
    hide_flag: int
): int = let
    val is_block = is_byte_in(d, pos_add(hash, en, 1), en, CHAR_CARET)
    val ak = (if is_block then KWikiBlock else KWikiHeading)
in
    doc_node_add(d, ak, hash, en, wiki_node, m_prev, 0, hide_flag)
end

(* The target [st, en) of a wiki link, split at its first "#" when it has one. *)
fun wiki_add_target{t,s,e:nat | s <= e; e <= t}(
    d: &DocText(t) >> DocText(t),
    wiki_node: int,
    m_prev: int,
    st: int(s),
    en: int(e),
    hide_flag: int
): int =
    case+ find_char_at(d, st, en, 35) of
    | ~Some_vt(hash) => let
            val t = (
                if hash > st then
                    doc_node_add(d, KWikiTarget, st, hash, wiki_node, m_prev, 0, hide_flag)
                else
                    m_prev
            )
        in
            wiki_add_anchor(d, wiki_node, t, hash, en, hide_flag)
        end
    | ~None_vt() => doc_node_add(d, KWikiTarget, st, en, wiki_node, m_prev, 0, hide_flag)

(* The target before the pipe at q, the pipe mark, the alias after it up to en. *)
fun wiki_add_pipe_parts{t,s,q,e:nat | s <= q; q < e; e <= t}(
    d: &DocText(t) >> DocText(t),
    wiki_node: int,
    m1: int,
    st: int(s),
    pipe: int(q),
    en: int(e)
): int = let
    val t = wiki_add_target(d, wiki_node, m1, st, pipe, FL_READ_HIDDEN)
    val after = pos_add(pipe, en, 1)
    val m_mid = doc_node_add(d, KMark, pipe, after, wiki_node, t, 0, 0)
in
    doc_node_add(d, KWikiAlias, after, en, wiki_node, m_mid, 0, 0)
end

(* An ASCII capital lower-cased; any other byte stays. *)
fun doc_to_lower(c: [v:nat | v < 256] int(v)): int = if c >= 65 andalso c <= 90 then c + 32 else c

(* Is the byte at i, inside the range [0, e), the byte c after lower-casing? *)
fun lower_is_in{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int, c: int): bool =
    case+ doc_byte_in(d, i, e) of
    | @{found = true, at = b} => ieq(doc_to_lower(b), c)
    | @{found = false, at = _} => false

fun doc_ends_ext4{nD1,tD1,e:nat | 4 <= e}(
    d: !DocOf(nD1, tD1),
    en: int(e),
    c1: int,
    c2: int,
    c3: int,
    c4: int
): bool =
    lower_is_in(d, en - 4, en, c1)
        andalso lower_is_in(d, en - 3, en, c2)
        andalso lower_is_in(d, en - 2, en, c3)
        andalso lower_is_in(d, en - 1, en, c4)

fun doc_is_image_target{nD1,tD1,s,e:nat | s <= e}(
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e)
): bool =
    if en - st >= 4 then (
        if doc_ends_ext4(d, en, 46, 112, 110, 103)
            orelse doc_ends_ext4(d, en, 46, 106, 112, 103)
            orelse doc_ends_ext4(d, en, 46, 98, 109, 112)
            orelse doc_ends_ext4(d, en, 46, 119, 101, 98)
        then
            true
        else if en - st >= 5 then
            lower_is_in(d, en - 5, en, 46) andalso doc_ends_ext4(d, en, 106, 112, 101, 103)
        else
            false
    ) else
        false

(* The closing mark after the last child, then the node's content range. *)
fun wiki_attach_end{tD1:nat}(
    d: &DocText(tD1) >> DocText(tD1),
    w_node: int,
    last_ch: int,
    inner_st: int,
    c_pos: int,
    w_end: int
): void = let
    (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
    val _ = doc_node_add(d, KMark, c_pos, w_end, w_node, last_ch, 0, 0)
    val () = doc_node_close(d, w_node, w_end, inner_st, c_pos)
in
end

fun wiki_attach_pipe{t,s,q,c:nat | s <= q; q < c; c <= t}(
    d: &DocText(t) >> DocText(t),
    w_node: int,
    p: int,
    inner_st: int(s),
    pipe: int(q),
    c_pos: int(c),
    w_end: int
): void = let
    val m1 = doc_node_add(d, KMark, p, inner_st, w_node, ~1, 0, 0)
    val last_ch = wiki_add_pipe_parts(d, w_node, m1, inner_st, pipe, c_pos)
in
    wiki_attach_end(d, w_node, last_ch, inner_st, c_pos, w_end)
end

fun wiki_attach_plain{t,s,c:nat | s <= c; c <= t}(
    d: &DocText(t) >> DocText(t),
    w_node: int,
    p: int,
    inner_st: int(s),
    c_pos: int(c),
    w_end: int
): void = let
    val m1 = doc_node_add(d, KMark, p, inner_st, w_node, ~1, 0, 0)
    val last_ch = wiki_add_target(d, w_node, m1, inner_st, c_pos, 0)
in
    wiki_attach_end(d, w_node, last_ch, inner_st, c_pos, w_end)
end

fun wiki_node_kind{nD1,tD1,m,s,e:nat | s <= e}(
    open: WikiOpen(m),
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e)
): NodeKind =
    case+ open of
    | WikiOpenEmbed() =>
        if doc_is_image_target(d, st, en) then
            KImage
        else
            KEmbed
    | WikiOpenLink() => KWiki

fun wiki_unclosed{t,p,en,m:nat | p + m <= en; p < en; en <= t}(
    d: &DocText(t) >> DocText(t),
    parent: int,
    last_sib: &NodeRef >> _,
    p: int(p),
    en: int(en),
    txt_st: int,
    open: WikiOpen(m)
): Option_vt(inl_end(p, en)) = let
    val () = emit_text(d, parent, last_sib, txt_st, p)
    val k = (
        case+ open of
        | WikiOpenEmbed() => KEmbed
        | WikiOpenLink() => KWiki
    )
    val w_node = doc_node_add(d, k, p, en, parent, last_sib, 0, FL_ERROR)
in
    if ige(w_node, 0) then let
        val inner = pos_add(p, en, wiki_open_len(open))
        val m1 = doc_node_add(d, KMark, p, inner, w_node, ~1, 0, FL_ERROR)
        val raw = (
            if igt(en, inner) then
                doc_node_add(d, KRaw, inner, en, w_node, m1, 0, FL_ERROR)
            else
                m1
        )
        val () = doc_node_close(d, w_node, en, inner, en)
        val () = last_sib := w_node
    in
        Some_vt(en)
    end else
        None_vt()
end

fun is_url_char(b: int): bool =
    not(is_space_tab(b))
        andalso ine(b, CHAR_LF)
        andalso ine(b, CHAR_CR)
        andalso ine(b, CHAR_LT)
        andalso ine(b, CHAR_GT)

(* The end of the run of URL characters from p: p <= q <= e. *)
fun scan_url_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if is_url_char(doc_byte_at(d, p)) then
            scan_url_end_at(d, pos_add(p, e, 1), e)
        else
            p
    ) else
        p

(* The length k (7 or 8) of the "http://" / "https://" prefix at p, which fits
   in the range (p + k <= e), or None. *)
fun check_url_prefix{n,t,p,e:nat | p <= e; e <= t}(
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): Option_vt([k:nat | 7 <= k; k <= 8; p + k <= e] int(k)) =
    if e - p > 7 then (
        if is_byte_in(d, p, e, 104)
            andalso is_byte_in(d, pos_add(p, e, 1), e, 116)
            andalso is_byte_in(d, pos_add(p, e, 2), e, 116)
            andalso is_byte_in(d, pos_add(p, e, 3), e, 112)
        then (
            if is_byte_in(d, pos_add(p, e, 4), e, 115)
                andalso is_byte_in(d, pos_add(p, e, 5), e, CHAR_COLON)
                andalso is_byte_in(d, pos_add(p, e, 6), e, CHAR_SLASH)
                andalso is_byte_in(d, pos_add(p, e, 7), e, CHAR_SLASH)
            then
                Some_vt(8)
            else if is_byte_in(d, pos_add(p, e, 4), e, CHAR_COLON)
                andalso is_byte_in(d, pos_add(p, e, 5), e, CHAR_SLASH)
                andalso is_byte_in(d, pos_add(p, e, 6), e, CHAR_SLASH)
            then
                Some_vt(7)
            else
                None_vt()
        ) else
            None_vt()
    ) else
        None_vt()
