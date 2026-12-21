fun is_ascii_punct(b: DocByte):<1> bool =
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

fn wiki_open_len{m:int}(open: WikiOpen(m)):<> int(m) =
    case+ open of
    | WikiOpenLink() => 2
    | WikiOpenEmbed() => 3

(* How a bracket construct opens, "[" (a link) or "![" (an image); the index is the opener's
   length, so the label starts at p + l. *)
datatype LinkOpen(l:int) =
    | LinkOpenText(1)
    | LinkOpenImage(2)

fn link_open_len{l:int}(open: LinkOpen(l)):<> int(l) =
    case+ open of
    | LinkOpenText() => 1
    | LinkOpenImage() => 2

fn link_open_kind{l:int}(open: LinkOpen(l)):<> NodeKind =
    case+ open of
    | LinkOpenText() => KLink
    | LinkOpenImage() => KImage

(* Whether a single delimiter byte is a construct too ('*' and '_'), or only the doubled
   one ('~~' and '=='). *)
datatype DelimRun =
    | DelimPairOnly
    | DelimPairOrSingle

fun emit_text{n0,tD1:nat}(
    d: &DocOf(n0, tD1) >> DocOf(n1, tD1),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    st: DocPos,
    en: DocPos
):<1> #[n1:nat | n0 <= n1] void =
    if ile(en, st) then
        ()
    else let
        val node = doc_node_add(d, KText, st, en, parent, last_sib, 0, 0)
    in
        if node >= 0 then last_sib := node else ()
    end

(* Every scan below runs over a text range [p, e) with p <= e <= t as static
   indices (the entry takes them as static ints); a byte read is under p < e <= t. *)

(* What a construct tried at p over the range [p, e) returns: the end q of what
   it built, as a proof p < q <= e (Some_vt), or that it declined (None_vt).
   The scan then moves to q, so e - p falls by the type of the result. *)
typedef inl_end(p:int,e:int) = [q:int | p < q; q <= e] int(q)

(* The first byte ch in [p, e): its position q, p <= q < e, or None. *)
fun find_char_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: DocByte
):<1> Option_vt([q:int | p <= q; q < e] int(q)) =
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
    b1: DocByte,
    b2: DocByte
):<1> Option_vt([q:int | p <= q; q + 2 <= e] int(q)) =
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
fun word_byte(b: DocByte):<1> bool = is_ascii_digit(b) orelse is_ascii_alpha(b) orelse ige(b, 128)

(* The byte before p is a word byte (an underscore there cannot open). *)
fun word_before{n,t,p:nat | p <= t}(d: !DocOf(n, t), p: int(p)):<1> bool =
    if p >= 1 then
        word_byte(doc_byte_at(d, p - 1))
    else
        false

(* A run of ch that ends at p may close: a '_' run may not before a word byte of [p, e). *)
fun run_may_close{n,t,p,e:nat | p <= e; e <= t}(
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: DocByte
):<1> bool =
    if not(ieq(ch, CHAR_UNDERSCORE)) then
        true
    else if p >= e then
        true
    else
        not(word_byte(doc_byte_at(d, p)))

(* The first run of one, two or three ch in [p, e) that may close. *)
fun find_closer_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: DocByte
):<1> Option_vt([q:int | p <= q; q < e] int(q)) =
    if p >= e then
        None_vt()
    else let
        val p1 = pos_add(p, e, 1)
    in
        if ieq(doc_byte_at(d, p), ch) andalso run_may_close(d, p1, e, ch) then
            Some_vt(p)
        else
            find_closer_at(d, p1, e, ch)
    end

fun find_closer_pair_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: DocByte
):<1> Option_vt([q:int | p <= q; q + 2 <= e] int(q)) =
    if e - p < 2 then
        None_vt()
    else let
        val p1 = pos_add(p, e, 1)
    in
        if ieq(doc_byte_at(d, p), ch)
            andalso ieq(doc_byte_at(d, p1), ch)
            andalso run_may_close(d, pos_add(p, e, 2), e, ch)
        then
            Some_vt(p)
        else
            find_closer_pair_at(d, p1, e, ch)
    end

fun find_closer_triple_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: DocByte
):<1> Option_vt([q:int | p <= q; q + 3 <= e] int(q)) =
    if e - p < 3 then
        None_vt()
    else let
        val p1 = pos_add(p, e, 1)
    in
        if ieq(doc_byte_at(d, p), ch)
            andalso ieq(doc_byte_at(d, p1), ch)
            andalso ieq(doc_byte_at(d, pos_add(p, e, 2)), ch)
            andalso run_may_close(d, pos_add(p, e, 3), e, ch)
        then
            Some_vt(p)
        else
            find_closer_triple_at(d, p1, e, ch)
    end

(* The end of the run of ch starting at p. *)
fun run_end_at{n,t,p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    ch: DocByte
):<1> [q:nat | p <= q; q <= e] int(q) =
    if p >= e then
        p
    else if ieq(doc_byte_at(d, p), ch) then
        run_end_at(d, pos_add(p, e, 1), e, ch)
    else
        p

(* The first backtick run of exactly len in [p, e): its start c, with c + len <= e,
   or None. A run of c >= 1 is skipped whole, and p + 1 is the least step, so
   e - p falls. *)
fun find_bt_run_at{n,t,p,e,len:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    len: int(len)
):<1> Option_vt([c:int | p <= c; c + len <= e] int(c)) =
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

fun codespan_unclosed{n0,t,p,en,n:nat | p < en; p + n <= en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    n: int(n)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val () = emit_text(d, parent, last_sib, txt_st, p)
    val cs = doc_node_add(d, KCodeSpan, p, en, parent, last_sib, 0, FL_ERROR)
in
    if cs >= 0 then let
        val pn = pos_add(p, en, n)
        val m1 = doc_node_add(d, KMark, p, pn, cs, ~1, 0, FL_ERROR)
        val raw = add_unless_empty(d, KRaw, pn, en, cs, m1, FL_ERROR)
        val () = doc_node_close(d, cs, en, pn, en)
        val () = last_sib := cs
    in
        Some_vt(en)
    end else
        None_vt()
end

(* The backtick at p opens a run of n >= 1 (its end is found from p + 1). *)
fun try_codespan{n0,t,p,en:nat | p < en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val q = run_end_at(d, pos_add(p, en, 1), en, CHAR_BACKTICK)
    val n = q - p
in
    case+ find_bt_run_at(d, q, en, n) of
    | ~Some_vt(c_pos) => let
            val () = emit_text(d, parent, last_sib, txt_st, p)
            val span_end = pos_add(c_pos, en, n)
            val cs = doc_node_add(d, KCodeSpan, p, span_end, parent, last_sib, 0, FL_CLOSED)
        in
            if cs >= 0 then let
                val pn = pos_add(p, en, n)
                val m1 = doc_node_add(d, KMark, p, pn, cs, ~1, 0, 0)
                val raw = add_unless_empty(d, KRaw, pn, c_pos, cs, m1, 0)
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
fun wiki_add_anchor{n0,tD1,h,e:nat | h < e; e <= tD1; e <= DOC_TEXT_MAX}(
    d: &DocOf(n0, tD1) >> DocOf(n1, tD1),
    wiki_node: NodeRefOf(n0),
    m_prev: NodeRefOf(n0),
    hash: int(h),
    en: int(e),
    hide_flag: NodeFlags
):<1> #[n1:nat | n0 <= n1] NodeRefOf(n1) = let
    val is_block = is_byte_in(d, pos_add(hash, en, 1), en, CHAR_CARET)
    val ak = (if is_block then KWikiBlock else KWikiHeading)
in
    doc_node_add(d, ak, hash, en, wiki_node, m_prev, 0, hide_flag)
end

(* The target [st, en) of a wiki link, split at its first "#" when it has one. *)
fun wiki_add_target{n0,t,s,e:nat | s <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    wiki_node: NodeRefOf(n0),
    m_prev: NodeRefOf(n0),
    st: int(s),
    en: int(e),
    hide_flag: NodeFlags
):<1> #[n1:nat | n0 <= n1] NodeRefOf(n1) =
    case+ find_char_at(d, st, en, 35) of
    | ~Some_vt(hash) => let
            val t = add_unless_empty(d, KWikiTarget, st, hash, wiki_node, m_prev, hide_flag)
        in
            wiki_add_anchor(d, wiki_node, t, hash, en, hide_flag)
        end
    | ~None_vt() => doc_node_add(d, KWikiTarget, st, en, wiki_node, m_prev, 0, hide_flag)

(* The target before the pipe at q, the pipe mark, the alias after it up to en. *)
fun wiki_add_pipe_parts{n0,t,s,q,e:nat | s <= q; q < e; e <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    wiki_node: NodeRefOf(n0),
    m1: NodeRefOf(n0),
    st: int(s),
    pipe: int(q),
    en: int(e)
):<1> #[n1:nat | n0 <= n1] NodeRefOf(n1) = let
    val t = wiki_add_target(d, wiki_node, m1, st, pipe, FL_READ_HIDDEN)
    val after = pos_add(pipe, en, 1)
    val m_mid = doc_node_add(d, KMark, pipe, after, wiki_node, t, 0, 0)
in
    doc_node_add(d, KWikiAlias, after, en, wiki_node, m_mid, 0, 0)
end

(* An ASCII capital lower-cased; any other byte stays. *)
fn doc_to_lower(c: DocByte):<> DocByte =
    if c < CHAR_UPPER_A then
        c
    else if c <= CHAR_UPPER_Z then
        c + 32
    else
        c

(* Is the byte at i, inside the range [0, e), the byte c after lower-casing? *)
fun lower_is_in{n,t:nat}{i,e:nat | e <= t}(
    d: !DocOf(n, t),
    i: int(i),
    e: int(e),
    c: DocByte
):<1> bool =
    if i < e then
        doc_to_lower(doc_byte_at(d, i)) = c
    else
        false

fun doc_ends_ext4{nD1,tD1,e:nat | 4 <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    en: int(e),
    c1: DocByte,
    c2: DocByte,
    c3: DocByte,
    c4: DocByte
):<1> bool =
    lower_is_in(d, en - 4, en, c1)
        andalso lower_is_in(d, en - 3, en, c2)
        andalso lower_is_in(d, en - 2, en, c3)
        andalso lower_is_in(d, en - 1, en, c4)

fun doc_is_image_target{nD1,tD1,s,e:nat | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e)
):<1> bool =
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
fun wiki_attach_end{n0,tD1:nat}(
    d: &DocOf(n0, tD1) >> DocOf(n1, tD1),
    w_node: NodeRefOf(n0),
    last_ch: NodeRefOf(n0),
    inner_st: DocPos,
    c_pos: DocPos,
    w_end: DocPos
):<1> #[n1:nat | n0 <= n1] void = let
    (* The last child: nothing links after it; a refusal is in doc_parse_status. *)
    val _ = doc_node_add(d, KMark, c_pos, w_end, w_node, last_ch, 0, 0)
    val () = doc_node_close(d, w_node, w_end, inner_st, c_pos)
in
end

fun wiki_attach_pipe{n0,t,s,q,c:nat | s <= q; q < c; c <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    w_node: NodeRefOf(n0),
    p: DocPos,
    inner_st: int(s),
    pipe: int(q),
    c_pos: int(c),
    w_end: DocPos
):<1> #[n1:nat | n0 <= n1] void = let
    val m1 = doc_node_add(d, KMark, p, inner_st, w_node, ~1, 0, 0)
    val last_ch = wiki_add_pipe_parts(d, w_node, m1, inner_st, pipe, c_pos)
in
    wiki_attach_end(d, w_node, last_ch, inner_st, c_pos, w_end)
end

fun wiki_attach_plain{n0,t,s,c:nat | s <= c; c <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    w_node: NodeRefOf(n0),
    p: DocPos,
    inner_st: int(s),
    c_pos: int(c),
    w_end: DocPos
):<1> #[n1:nat | n0 <= n1] void = let
    val m1 = doc_node_add(d, KMark, p, inner_st, w_node, ~1, 0, 0)
    val last_ch = wiki_add_target(d, w_node, m1, inner_st, c_pos, 0)
in
    wiki_attach_end(d, w_node, last_ch, inner_st, c_pos, w_end)
end

fun wiki_node_kind{nD1,tD1,m,s,e:nat | s <= e; e <= tD1}(
    open: WikiOpen(m),
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e)
):<1> NodeKind =
    case+ open of
    | WikiOpenEmbed() =>
        if doc_is_image_target(d, st, en) then
            KImage
        else
            KEmbed
    | WikiOpenLink() => KWiki

fun wiki_unclosed{n0,t,p,en,m:nat | p + m <= en; p < en; en <= t; t <= DOC_TEXT_MAX}(
    d: &DocOf(n0, t) >> DocOf(n1, t),
    parent: NodeRefOf(n0),
    last_sib: &NodeRefOf(n0) >> NodeRefOf(n1),
    p: int(p),
    en: int(en),
    txt_st: DocPos,
    open: WikiOpen(m)
):<1> #[n1:nat | n0 <= n1] Option_vt(inl_end(p, en)) = let
    val () = emit_text(d, parent, last_sib, txt_st, p)
    val k = (
        case+ open of
        | WikiOpenEmbed() => KEmbed
        | WikiOpenLink() => KWiki
    )
    val w_node = doc_node_add(d, k, p, en, parent, last_sib, 0, FL_ERROR)
in
    if w_node >= 0 then let
        val inner = pos_add(p, en, wiki_open_len(open))
        val m1 = doc_node_add(d, KMark, p, inner, w_node, ~1, 0, FL_ERROR)
        val raw = add_unless_empty(d, KRaw, inner, en, w_node, m1, FL_ERROR)
        val () = doc_node_close(d, w_node, en, inner, en)
        val () = last_sib := w_node
    in
        Some_vt(en)
    end else
        None_vt()
end

fun is_url_char(b: DocByte):<1> bool =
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
):<1> [q:nat | p <= q; q <= e] int(q) =
    if p >= e then
        p
    else if is_url_char(doc_byte_at(d, p)) then
        scan_url_end_at(d, pos_add(p, e, 1), e)
    else
        p

(* The length k (7 or 8) of the "http://" / "https://" prefix at p, which fits
   in the range (p + k <= e), or None. *)
fun check_url_prefix{n,t,p,e:nat | p <= e; e <= t}(
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> Option_vt([k:nat | 7 <= k; k <= 8; p + k <= e] int(k)) =
    if e - p <= 7 then
        None_vt()
    else if is_byte_in(d, p, e, 104)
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
