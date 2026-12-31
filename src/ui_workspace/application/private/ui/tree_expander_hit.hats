staload "data_font/text/font_text_draw.sats"

(* The width depth levels of indent take: at most six of the widest indent. *)
fun tree_indent_w(
    depth: TreeDepth,
    indent: OptValue
): [v:nat | v <= TREE_DEPTH_MAX * OPT_VALUE_MAX] int(v) = let
    val (pf | width) = arith_mul_bounded{TREE_DEPTH_MAX,OPT_VALUE_MAX}(depth, indent)
    prval () = mul_nat_nat_nat(pf)
in
    width
end

fun tree_expander_hit(s: &App_record, source: TreeSource, x: Px): bool =
    case+ tree_meta_row(s.tmeta, source) of
    | ~Some_vt(row) => let
            val expander_x = arith_add(14, tree_indent_w(row.depth, s.run.tree_indent))
        in
            is_dir_mark(row.dir, DirYes)
                andalso x >= expander_x
                andalso x < arith_add(expander_x, 18)
        end
    | ~None_vt() => false

(* The row n - left or the first one after it (the measure left) whose path is text[at, at + len);
   ~1 when none is. *)
fun tree_row_of_path_m{left,n:nat | left <= n} .<left>. (
    tree: !Buf,
    meta: &Buf >> _,
    text: !Buf,
    at: Sz,
    len: Sz,
    left: int(left),
    n: int(n)
): [r:int | ~1 <= r; r < n] int(r) =
    if left = 0 then
        ~1
    else let
        val i = arith_sub(n, left)
        val path = tree_meta_path(meta, i)
    in
        if path.found andalso path.len = len andalso buf_range_eq(tree, path.off, text, at, len)
        then
            i
        else
            tree_row_of_path_m(tree, meta, text, at, len, arith_sub(left, 1), n)
    end

fun find_tree_row_by_path(tree: !Buf, meta: &Buf >> _, rows: TreeRows, target: !Buf): TreeSource =
    tree_row_of_path_m(tree, meta, target, 0, buf_len(target), rows, rows)

(* The open directories the rows do not show, from the line at cur of the n bytes of open_dirs on:
   each is a line of dirs_unseen (the measure n - cur). *)
fun dirs_unseen_collect{c,n:nat | c <= n; n <= SZ_MAX} .<n-c>. (
    s: &App_record >> _,
    cur: int(c),
    n: int(n)
): void =
    if cur >= n then
        ()
    else let
        val lf = buf_find_byte(s.open_dirs, cur, n, CHAR_LF)
        val e = (if lf >= 0 then lf else n): [e:int | c <= e; e <= n] int(e)
        val rows = s.tn
        val row =
            tree_row_of_path_m(s.tree, s.tmeta, s.open_dirs, cur, arith_sub(e, cur), rows, rows)
        val () =
            if row >= 0 then
                ()
            else let
                val len = arith_sub(e, cur)
                val () = append_stored(s.dirs_unseen, s.open_dirs, cur, len, "open_dir")
            in
                buf_push(s.dirs_unseen, CHAR_LF)
            end
    in
        if e < n then
            dirs_unseen_collect(s, arith_add(e, 1), n)
        else
            ()
    end

(* The path of the selected row, kept in sel_unseen while the rows are read again; without a
   selected row the one an earlier cut listing left out stays. *)
fun tree_selection_keep(s: &App_record >> _): void =
    if s.sel >= 0 andalso s.sel < s.tn then
        tree_path_of(s.tree, s.tmeta, s.sel, s.sel_unseen)
    else
        ()

fun tree_selection_find(s: &App_record >> _): void =
    s.sel := (
        if buf_len(s.sel_unseen) > 0 then
            find_tree_row_by_path(s.tree, s.tmeta, s.tn, s.sel_unseen)
        else
            ~1
    )

(* What the new rows do not show: gone when the listing was whole, else kept until one is. *)
fun tree_unseen_settle(s: &App_record >> _, cover: TreeCover): void = let
    val () = buffer_clear(s.dirs_unseen)
in
    case+ cover of
    | ~TreeWhole() => buffer_clear(s.sel_unseen)
    | ~TreeCut(_) => let
            val () =
                if s.sel >= 0 then
                    buffer_clear(s.sel_unseen)
                else
                    ()
            val n = buf_len(s.open_dirs)
        in
            dirs_unseen_collect(s, 0, n)
        end
end

(* The tree listed again; the selected row follows its path (rows move when the list or the
   order changes), so a new note still goes where the user last clicked. *)
fun ensure_tree_fresh(pf: !Ingress | s: &App_record >> _): void =
    if is_on(s.treedirty) andalso is_side_files(s.side) then let
        val () = tree_selection_keep(s)
        val () = sync_open_dirs_from_tree(s)
        val () = tree_rows_clear(s)
        val cover = app_tree_scan(pf | s.vault, 0, s.tmeta, s.tree, s.tn, s.tree_sort)
        val () = tree_open_defaults(s.tree, s.tmeta, s.open_dirs, s.topen, s.tn)
        val () = tree_selection_find(s)
        val () = tree_unseen_settle(s, cover)
    in
        s.treedirty := Off
    end else
        ()

macdef SEARCH_LEFT_PIXELS = 8
macdef SEARCH_CHILD_INDENT_PIXELS = 20

fun norm_search_char(b: natLt(256)): natLt(256) =
    if b = 9 orelse b = 10 orelse b = 13 then
        32
    else
        b

(* Whether the byte written last before a range is a space. *)
datatype PrevByte =
    | PrevSpace
    | PrevOther

(* src[i, e) is inside the capacity (stated once by bufn_reserve), so every read is proven. *)
fun norm_range_in{c,i,e:nat | i <= e; e <= c; c <= SZ_MAX} .<e-i>. (
    src: !BufN(c),
    i: int(i),
    e: int(e),
    dst: &Buf >> _,
    prev: PrevByte,
    collapse: bool
): PrevByte =
    if i >= e then
        prev
    else let
        val c = norm_search_char(bufn_get(src, i))
        val is_sp = c = 32
        val next_sp =
            if collapse andalso is_sp then (
                case+ prev of
                | PrevSpace() => PrevSpace()
                | PrevOther() => (buf_push(dst, 32); PrevSpace())
            ) else (
                buf_push(dst, c);
                if is_sp then PrevSpace() else PrevOther()
            )
    in
        norm_range_in(src, i + 1, e, dst, next_sp, collapse)
    end

fun norm_range_loop{s,e:int}(
    src: &Buf >> _,
    i: int(s),
    en: int(e),
    dst: &Buf >> _,
    prev: PrevByte,
    collapse: bool
): PrevByte =
    if i >= en then
        prev
    else if i < 0 then let
        val () = println!("event=norm_range status=rejected reason=negative_start")
    in
        prev
    end else let
        val () = buf_index_var(src)
        val () = bufn_reserve(src, en)
        val r = norm_range_in(src, i, en, dst, prev, collapse)
        val () = buf_unindex_var(src)
    in
        r
    end

(* The end of b[st, en) without its trailing spaces; st when the range is empty. *)
fun trim_back_in{c,s,e:nat | e <= c} .<e>. (
    b: !BufN(c),
    st: int(s),
    en: int(e)
): [r:nat | r == s || r <= e] int(r) =
    if en <= st then
        st
    else if bufn_get(b, arith_sub(en, 1)) = 32 then
        trim_back_in(b, st, arith_sub(en, 1))
    else
        en

fun trim_sp_back{s,e:nat}(b: &Buf >> _, st: int(s), en: int(e)): [r:nat | r == s || r <= e] int(r) =
    if st < en then let
        val () = buf_index_var(b)
        val () = bufn_reserve(b, en)
        val r = trim_back_in(b, st, en)
        val () = buf_unindex_var(b)
    in
        r
    end else
        st

(* First non-space of b[s, e), or e when all are spaces. *)
fun skip_fwd_in{c,s,e:nat | s <= e; e <= c; c <= SZ_MAX} .<e-s>. (
    b: !BufN(c),
    s: int(s),
    e: int(e)
): [r:int | s <= r; r <= e] int(r) =
    if s >= e then
        e
    else if bufn_get(b, s) = 32 then
        skip_fwd_in(b, arith_add(s, 1), e)
    else
        s

fun skip_sp_fwd{s,e:nat}(
    b: &Buf >> _,
    st: int(s),
    en: int(e)
): [r:int | r <= e; s <= r || r == e] int(r) =
    if st >= en then
        en
    else let
        val () = buf_index_var(b)
        val () = bufn_reserve(b, en)
        val r = skip_fwd_in(b, st, en)
        val () = buf_unindex_var(b)
    in
        r
    end

(* The snippet's text with line breaks and tabs as spaces, and the match's [start, end) in it.
   The two ends are lengths of norm at the moment they are taken. *)
fun normalize_snippet(
    src: &Buf >> _,
    off: Sz,
    len: Sz,
    match: Nat,
    count: Nat,
    norm: &Buf >> _
): @(Sz, Sz) = let
    val () = buffer_clear(norm)
    val m_off = min(match, len)
    val m_cnt = min(count, arith_sub(len, m_off))
    val p0 = arith_add(off, m_off)
    val p1 = arith_add(p0, m_cnt)
    val p2 = arith_add(off, len)
    (* why: each range states its own leading space state; the state a range ends in is not needed *)
    val _ =
        if m_off > 0 then
            norm_range_loop(src, off, p0, norm, PrevSpace(), true)
        else
            PrevOther()
    val m_st = buf_len(norm)
    (* why: each range states its own leading space state; the state a range ends in is not needed *)
    val _ =
        if m_cnt > 0 then
            norm_range_loop(src, p0, p1, norm, PrevOther(), false)
        else
            PrevOther()
    val m_en = buf_len(norm)
    (* why: each range states its own leading space state; the state a range ends in is not needed *)
    val _ =
        if p1 < p2 then
            norm_range_loop(src, p1, p2, norm, PrevOther(), true)
        else
            PrevOther()
    val nlen = buf_len(norm)
    val trimmed = trim_sp_back(norm, m_en, nlen)
    val () = buf_truncate(norm, trimmed)
in
    @(m_st, m_en)
end

fun slice_width{s,e:nat}(
    f: !Font,
    r: !Rend,
    b: !Buf,
    st: int(s),
    en: int(e),
    seg: &Buf >> _
): PxNat =
    if st >= en then
        0
    else let
        val () = text_slice(b, st, en, seg)
        val slen = buf_len(seg)
    in
        font_width_buf(f, r, seg, slen)
    end

(* Just past the first space of b[i, e), or e when there is none. *)
fun find_sp_in{c,i,e:nat | i < e; e <= c; c <= SZ_MAX} .<e-i>. (
    b: !BufN(c),
    i: int(i),
    e: int(e)
): [r:int | i < r; r <= e] int(r) = let
    val next = arith_add(i, 1)
in
    if bufn_get(b, i) = 32 then
        next
    else if next >= e then
        e
    else
        find_sp_in(b, next, e)
end

fun find_next_sp{s,e:nat | s < e}(
    b: &Buf >> _,
    i: int(s),
    en: int(e)
): [r:int | s < r; r <= e] int(r) = let
    val () = buf_index_var(b)
    val () = bufn_reserve(b, en)
    val r = find_sp_in(b, i, en)
    val () = buf_unindex_var(b)
in
    r
end

(* The next cut after i: past the next space, else past the current UTF-8 character. *)
fun step_suffix_cut{s,e:nat | s < e; e <= SZ_MAX}(
    b: &Buf >> _,
    i: int(s),
    en: int(e)
): [r:int | s < r; r <= e] int(r) = let
    val sp_nxt = find_next_sp(b, i, en)
    val step = utf8_advance(b, en, i)
    val char_nxt = step.next
in
    if sp_nxt < en then sp_nxt else char_nxt
end

(* Each cut moves i forward (the metric en - i). *)
fun fit_suffix_m{i,e:nat | i <= e; e <= SZ_MAX} .<e-i>. (
    f: !Font,
    r: !Rend,
    b: &Buf >> _,
    i: int(i),
    en: int(e),
    max_w: UiLen,
    seg: &Buf >> _
): [k:int | i <= k; k <= e] int(k) =
    if i >= en then
        en
    else if slice_width(f, r, b, i, en, seg) <= max_w then
        i
    else let
        val nxt = step_suffix_cut(b, i, en)
    in
        fit_suffix_m(f, r, b, nxt, en, max_w, seg)
    end

fun fit_suffix_start{s,e:nat | e <= SZ_MAX}(
    f: !Font,
    r: !Rend,
    b: &Buf >> _,
    st: int(s),
    en: int(e),
    max_w: UiLen,
    seg: &Buf >> _
): [k:nat | k <= e] int(k) =
    if st >= en then
        en
    else if max_w > 0 then
        fit_suffix_m(f, r, b, st, en, max_w, seg)
    else
        en

fun fit_prefix_end{s,e:nat | e <= SZ_MAX}(
    f: !Font,
    r: !Rend,
    b: &Buf >> _,
    st: int(s),
    en: int(e),
    max_w: UiLen,
    seg: &Buf >> _
): [k:nat | k == s || k <= e] int(k) =
    if st >= en then
        st
    else if max_w <= 0 then
        st
    else let
        val () = text_slice(b, st, en, seg)
        val slen = buf_len(seg)
        val fit = ui_fit_str_bytes(f, r, buf_ptr(seg), slen, max_w)
    in
        if fit = 0 then
            st
        else if fit >= arith_sub(en, st) then
            en
        else let
            val cut = arith_add(st, fit)
            val sp = buf_rfind_byte(b, st, arith_add(cut, 1), 32)
        in
            if sp >= st then sp else cut
        end
    end

fun draw_buf_range{s,e:nat}(
    f: !Font,
    r: !Rend,
    b: !Buf,
    st: int(s),
    en: int(e),
    x: DrawPlace,
    y: DrawPlace,
    col: uint,
    seg: &Buf >> _
): void =
    if st < en then let
        val () = text_slice(b, st, en, seg)
        val slen = buf_len(seg)
    in
        (* why: the drawn width is not needed after painting *)
        seen_int(font_draw_buf(f, r, x, y, seg, slen, col))
    end else
        ()

(* The text of a result card: its left edge and its width. *)
typedef CardX = [v:nat | v <= 2 * PX_MAX] int(v)
typedef CardW = [v:int | 24 <= v; v <= PX_MAX] int(v)

(* The top of a line of a card: the card's own top and at most two text lines on. *)
typedef CardY = [v:nat | v <= SEARCH_PX_MAX + 3 * PX_MAX] int(v)

fun draw_match_pre{m:nat | m <= SZ_MAX}(
    f: !Font,
    r: !Rend,
    norm: &Buf >> _,
    m_st: int(m),
    tx: CardX,
    ty0: CardY,
    ty1: CardY,
    tw: CardW,
    mx: CardX,
    seg: &Buf >> _
): void = let
    val left_w = arith_sub(mx, tx)
    val s1 = (
        if m_st > 0 andalso left_w > 4 then
            fit_suffix_start(f, r, norm, 0, m_st, left_w, seg)
        else
            m_st
    ): natLte(m)
    val pw1 = slice_width(f, r, norm, s1, m_st, seg)
    val () = draw_buf_range(f, r, norm, s1, m_st, max(tx, arith_sub(mx, pw1)), ty1, col_text(), seg)
    val e0 = trim_sp_back(norm, 0, s1)
    val s0 = (
        if e0 > 0 then
            fit_suffix_start(f, r, norm, 0, e0, tw, seg)
        else
            0
    ): Nat
in
    if s0 < e0 then
        draw_buf_range(f, r, norm, s0, e0, tx, ty0, col_muted(), seg)
    else
        ()
end

fun draw_match_post{m,n:nat | n <= SZ_MAX}(
    f: !Font,
    r: !Rend,
    norm: &Buf >> _,
    m_en: int(m),
    nlen: int(n),
    tx: CardX,
    ty1: CardY,
    ty2: CardY,
    tw: CardW,
    rx: PxSumNat,
    seg: &Buf >> _
): void = let
    (* clamp: a keyword that fills the card width ends at or past the card edge and leaves no room after it *)
    val rw = max(0, arith_sub(arith_add(tx, tw), rx))
    val e1 = (
        if m_en < nlen andalso rw > 4 then
            fit_prefix_end(f, r, norm, m_en, nlen, rw, seg)
        else
            m_en
    ): [k:nat | k == m || k <= n] int(k)
    val () = draw_buf_range(f, r, norm, m_en, e1, rx, ty1, col_text(), seg)
    val s2 = skip_sp_fwd(norm, e1, nlen)
    val e2 = (
        if s2 < nlen then
            fit_prefix_end(f, r, norm, s2, nlen, tw, seg)
        else
            s2
    ): Nat
in
    if s2 < e2 then
        draw_buf_range(f, r, norm, s2, e2, tx, ty2, col_muted(), seg)
    else
        ()
end

(* A row of the search table: where the match begins in its text (~1: the header of a file), where
   the text lies in the hits, and the length of the match (of a header: the matches of its file). *)
typedef SearchRow = @{
    match_at = [m:int | ~1 <= m] int(m),
    text_off = Nat,
    length = Nat,
    match_length = Nat
}

(* The report of a match row that cannot be drawn: one of its fields is negative. *)
fun search_match_rejected{m,l,k:int}(
    row: MetaRow,
    match_at: int(m),
    length: int(l),
    match_length: int(k)
): void =
    println!(
        "event=search_match status=rejected reason=negative_row_field row=",
        row,
        " match_at=",
        match_at,
        " length=",
        length,
        " match_length=",
        match_length
    )

(* The report of a row whose words are no such values; no writer of the table makes one. *)
fun search_row_broken{m,l,k:int}(
    row: MetaRow,
    match_at: int(m),
    length: int(l),
    match_length: int(k)
): void =
    if match_at = ~1 then (
        if match_length < 0 then
            println!(
                "event=search_header status=rejected reason=negative_match_count row=",
                row,
                " value=",
                match_length
            )
        else
            println!("event=search_header status=rejected reason=range_outside_limit")
    ) else
        search_match_rejected(row, match_at, length, match_length)

(* The one gate of a stored search row: its four words (SEARCH_RESULT_MATCH, _TEXT, _LENGTH and
   _MATCH_LENGTH, in that order) parsed once. None when the table holds no such row, or holds a
   broken one, which is reported. *)
fun search_row_in{n:nat}(m: !BufN(n), row: MetaRow): Option_vt(SearchRow) = let
    val r = meta_at(m, row)
in
    if r < 0 then
        None_vt()
    else let
        val match_at = bufn_get32(m, arith_mul(4, r))
        val text_off = bufn_get32(m, arith_add(arith_mul(4, r), 1))
        val length = bufn_get32(m, arith_add(arith_mul(4, r), 2))
        val match_length = bufn_get32(m, arith_add(arith_mul(4, r), 3))
    in
        if (match_at >= ~1) * (text_off >= 0) * (length >= 0) * (match_length >= 0) then
            Some_vt(@{
                match_at = match_at,
                text_off = text_off,
                length = length,
                match_length = match_length
            })
        else let
            val () = search_row_broken(row, match_at, length, match_length)
        in
            None_vt()
        end
    end
end

fun search_result_row(hmeta: &Buf >> _, row: MetaRow): Option_vt(SearchRow) = let
    val () = buf_index_var(hmeta)
    val found = search_row_in(hmeta, row)
    val () = buf_unindex_var(hmeta)
in
    found
end

(* The name a file header shows: its path inside the vault. *)
fun search_header_label(s: &App_record, off: Nat, length: Nat, label: &Buf >> _): void = let
    val root = buf_len(s.vault)
    val relative = length > root andalso buf_range_eq(s.hits, off, s.vault, 0, root)
    val skip = (if relative then arith_add(root, 1) else 0): [k:nat | k <= SZ_MAX + 1] int(k)
    val () = buffer_clear(label)
    (* the range is a place in the hits: both words are at most SZ_MAX, or no range is read *)
    val () =
        if off > SZ_MAX_VALUE then
            println!("event=search_header status=rejected reason=range_outside_limit")
        else if length > SZ_MAX_VALUE then
            println!("event=search_header status=rejected reason=range_outside_limit")
        else
            append_stored(
                label,
                s.hits,
                arith_add(off, skip),
                arith_sub(length, skip),
                "search_header"
            )
in
    if length = 0 then
        buffer_append_string(label, "Adsız belge")
    else
        ()
end

fun draw_search_header_row{w:nat}(
    f: !Font,
    r: !Rend,
    s: &App_record,
    row: int(w),
    y: SearchPx,
    hit: SearchRow
): void = let
    val match_cnt = hit.match_length
    var label: Buf = buf_make(0)
    val () = search_header_label(s, hit.text_off, hit.length, label)
    var cbuf: Buf = buf_make(16)
    val () = buffer_append_integer(cbuf, match_cnt)
    val expanded =
        if row < buf_len(s.ixq) then
            not(buf_byte_is(s.ixq, row, 1))
        else
            true
    val row_h = (s.search_layout).rowHeight
    val hdr_h = min(row_h, arith_add(font_line_h(f), 10))
    val hdr_y = arith_add(y, arith_ndiv(arith_sub(row_h, hdr_h), 2))
    val is_sel = row = s.selected_search_row
    val () = ui_cell(
        f,
        r,
        SEARCH_LEFT_PIXELS,
        hdr_y,
        arith_sub(s.sidew, arith_mul(2, SEARCH_LEFT_PIXELS)),
        hdr_h,
        0,
        On,
        toggle_of(expanded),
        UI_ICON_NONE,
        buffer_c_string(label),
        buffer_c_string(cbuf),
        toggle_of(is_sel),
        Off
    )
    val () = buf_free(cbuf)
in
    buf_free(label)
end

fun draw_search_header{w:nat}(f: !Font, r: !Rend, s: &App_record, row: int(w), y: SearchPx): void =
    case+ search_result_row(s.hmeta, row) of
    | ~Some_vt(hit) => draw_search_header_row(f, r, s, row, y, hit)
    | ~None_vt() => ()

fun draw_search_card_box(
    r: !Rend,
    cx: CardX,
    cy: CardY,
    cw: PxNat,
    ch: SearchPx,
    sel: Toggle
): void = let
    val bg = (
        case+ sel of
        | On() => col_surface()
        | Off() => col_bg()
    ): uint
    val bcol = (
        case+ sel of
        | On() => col_accent()
        | Off() => col_line()
    ): uint
in
    rend_rrect_ex(r, cx, cy, cw, ch, 6, 6, 6, 6, bg, bg, 1, bcol, 1)
end

fun draw_search_card_keyword(
    f: !Font,
    r: !Rend,
    kbuf: !Buf,
    klen: Sz,
    tx: CardX,
    ty1: CardY,
    tw: CardW,
    lh: PxPos,
    mx: CardX,
    kw_w: PxNat
): void =
    if klen > 0 then let
        val () = rend_rrect(
            r,
            max(tx, arith_sub(mx, 2)),
            ty1,
            min(tw, arith_add(kw_w, 4)),
            lh,
            3,
            col_match_badge()
        )
    in
        (* why: the drawn width is not needed after painting *)
        seen_int(font_draw_buf(f, r, mx, ty1, kbuf, klen, col_match_badge_text()))
    end else
        ()

fun fit_keyword_end{e:int}(
    f: !Font,
    r: !Rend,
    b: !Buf,
    st: Sz,
    en: int(e),
    mw: CardW,
    seg: &Buf >> _
): Nat =
    if st >= en then
        st
    else let
        val () = text_slice(b, st, en, seg)
        val slen = buf_len(seg)
    in
        arith_add(st, ui_fit_str_bytes(f, r, buf_ptr(seg), slen, mw))
    end

fun draw_search_card_lines{a,b:nat | a <= SZ_MAX}(
    f: !Font,
    r: !Rend,
    norm: &Buf >> _,
    m_st: int(a),
    m_en: int(b),
    tx: [v:nat | v <= 20] int(v),
    cy: [v:nat | v <= SEARCH_PX_MAX + 2] int(v),
    tw: CardW,
    text_lh: PxPos,
    seg: &Buf >> _
): void = let
    val kfit = fit_keyword_end(f, r, norm, m_st, m_en, tw, seg)
    val kw_w = slice_width(f, r, norm, m_st, kfit, seg)
    (* clamp: a keyword as wide as the card text (or wider, when one glyph does not fit) starts at the text origin *)
    val mx = arith_add(tx, arith_ndiv(max(0, arith_sub(tw, kw_w)), 2))
    val ty0 = arith_add(cy, 4)
    val ty1 = arith_add(ty0, text_lh)
    val ty2 = arith_add(ty1, text_lh)
    val () = draw_match_pre(f, r, norm, m_st, tx, ty0, ty1, tw, mx, seg)
    val nlen = buf_len(norm)
    val () = draw_match_post(f, r, norm, m_en, nlen, tx, ty1, ty2, tw, arith_add(mx, kw_w), seg)
    val () =
        if m_st < kfit then
            text_slice(norm, m_st, kfit, seg)
        else
            buffer_clear(seg)
    val klen = buf_len(seg)
in
    draw_search_card_keyword(f, r, seg, klen, tx, ty1, tw, text_lh, mx, kw_w)
end

fun draw_search_match_row(
    f: !Font,
    r: !Rend,
    s: &App_record,
    row: Nat,
    y: SearchPx,
    off: Sz,
    length: Sz,
    match_at: Nat,
    match_length: Nat
): void = let
    val match = min(length, match_at)
    val count = min(arith_sub(length, match), match_length)
    val g = s.search_layout
    val cx = arith_add(SEARCH_LEFT_PIXELS, 4)
    val cy = arith_add(y, 2)
    val cw = max(48, arith_sub(s.sidew, arith_add(arith_mul(2, SEARCH_LEFT_PIXELS), 8)))
    val ch = max(16, arith_sub(g.rowHeight, 4))
    val () = draw_search_card_box(r, cx, cy, cw, ch, toggle_of(row = s.selected_search_row))
    val text_lh = min(max(1, font_line_h(f)), arith_ndiv(max(12, arith_sub(ch, 8)), 3))
    var norm: Buf = buffer_make_spare(length, 8, 16)
    var seg: Buf = buffer_make_spare(length, 8, 16)
    val @(m_st, m_en) = normalize_snippet(s.hits, off, length, match, count, norm)
    val () = draw_search_card_lines(
        f,
        r,
        norm,
        m_st,
        m_en,
        arith_add(cx, 8),
        cy,
        max(24, arith_sub(cw, 16)),
        text_lh,
        seg
    )
    val () = buf_free(seg)
in
    buf_free(norm)
end

(* The text range of a row is a place in the hits, whose size is at most SZ_MAX. *)
fun search_match_out_of_range(row: Nat, hit: SearchRow): void =
    println!(
        "event=search_match status=rejected reason=range_outside_limit row=",
        row,
        " text_off=",
        hit.text_off,
        " length=",
        hit.length
    )

fun draw_search_match(f: !Font, r: !Rend, s: &App_record, row: Nat, y: SearchPx): void =
    case+ search_result_row(s.hmeta, row) of
    | ~Some_vt(hit) => let
            val match_at = hit.match_at
            val length = hit.length
            val match_length = hit.match_length
            val text_off = hit.text_off
        in
            if match_at < 0 then
                search_match_rejected(row, match_at, length, match_length)
            else if text_off > SZ_MAX_VALUE then
                search_match_out_of_range(row, hit)
            else if length > SZ_MAX_VALUE then
                search_match_out_of_range(row, hit)
            else
                draw_search_match_row(f, r, s, row, y, text_off, length, match_at, match_length)
        end
    | ~None_vt() => ()

fun draw_search_row{w:nat}(f: !Font, r: !Rend, s: &App_record, row: int(w), y: SearchPx): void = let
    val (pf_clip | outer) = rend_clip_push(
        r,
        SEARCH_LEFT_PIXELS,
        y,
        arith_sub(s.sidew, arith_mul(2, SEARCH_LEFT_PIXELS)),
        s.search_layout.rowHeight
    )
    val () =
        if search_row_is_header(s.hmeta, row) then
            draw_search_header(f, r, s, row, y)
        else
            draw_search_match(f, r, s, row, y)
in
    rend_clip_pop(pf_clip | r, outer)
end

(* The rows from index on that fit whole in the room left below y; a row is row_h tall. *)
fun search_rows{m,y,i,h:nat | 15 <= h; y + m <= SEARCH_PX_MAX; i + m <= SEARCH_PX_MAX} .<m>. (
    room: int(m),
    f: !Font,
    r: !Rend,
    s: &App_record,
    index: int(i),
    y: int(y),
    row_h: int(h)
): void =
    if room < row_h then
        ()
    else let
        val source = search_source_row(s.hmeta, s.ixq, arith_add(s.hscroll, index))
        val () =
            if source >= 0 then
                draw_search_row(f, r, s, source, y)
            else
                ()
    in
        if source < 0 then
            ()
        else
            search_rows(
                arith_sub(room, row_h),
                f,
                r,
                s,
                arith_add(index, 1),
                arith_add(y, row_h),
                row_h
            )
    end

fun search_status_text(state: SearchState, hn: natLte(200), qlen: Sz, scope: SearchScope): string =
    if qlen = 0 then
        ""
    else
        case+ state of
        | SEARCH_RUNNING() => "Aranıyor..."
        | SEARCH_UNAVAILABLE() => "Arama başlatılamadı"
        | SEARCH_PARTIAL() => "Kısmi sonuç (sınır/okuma)"
        | SEARCH_IDLE() =>
            if hn = 0 then
                "Sonuç bulunamadı"
            else if is_scope_document(scope) then
                "Belge içi (Enter: sonraki)"
            else
                "Arama tamamlandı"

(* A bar beside the results only when they do not all fit, as the file tree's. *)
fun draw_search_scroll_bar(r: !Rend, s: &App_record, total: Sz, sidew: PxPos, h: PxPos): void = let
    val g = s.search_layout
    val hover =
        s.hoverx >= arith_sub(sidew, UI_SCROLLBAR_HIT_WIDTH)
            andalso s.hoverx < sidew
            andalso s.hovery >= g.resultsTop
    val dragged = is_drag_search_scroll(s.drag)
in
    if g.rows > 0 andalso total > g.rows then
        ui_scroll_bar(
            r,
            arith_sub(sidew, 8),
            g.resultsTop,
            8,
            arith_sub(h, g.resultsTop),
            Vertical,
            llint_of_int(total),
            g.rows,
            llint_of_int(s.hscroll),
            toggle_of(hover),
            toggle_of(dragged)
        )
    else
        ()
end

fun query_ink(): QueryInk =
    @{text = col_text(), selection = col_sel(), caret = col_caret(), placeholder = col_muted()}

fun draw_sidebar_search(f: !Font, r: !Rend, s: &App_record, sidew: PxPos, h: PxPos): void = let
    val qrows = query_rows(f, s.query, sidew)
    val g = search_geometry_ex(
        font_pane_document_line_px(f, font_line_h(f)),
        s.tb_h,
        sidew,
        min(PX_MAX_VALUE, side_end(s, h)),
        query_row_count(qrows),
        (if is_on(s.narrow) then UI_TOUCH_SIZE else 0)
    )
    val () = s.search_layout := g
    val total = search_visible_count(s.hmeta, s.ixq)
    (* clamp: fewer results than rows fit in the panel have no scroll range *)
    val () = s.hscroll := min(s.hscroll, max(0, arith_sub(total, g.rows)))
    val qn = buf_len(s.query)
    (* the query shows its caret and selection while it takes the keys (no prompt over it) *)
    val query_keys = is_on(s.qfocus) andalso is_prompt_none(s.prompt) andalso is_off(s.vault_select)
    val qcaret =
        if query_keys then
            edit_line_caret(s.query, s.line_sel)
        else
            qn
    val qmark =
        if query_keys then
            edit_line_mark(s.query, s.line_sel)
        else
            qn
    val hov_seg = search_scope_hit(g, s.hoverx, s.hovery)
    val () = ui_segmented_pair(
        f,
        r,
        SEARCH_LEFT_PIXELS,
        g.buttonTop,
        arith_sub(sidew, arith_mul(2, SEARCH_LEFT_PIXELS)),
        g.buttonHeight,
        "Kasa",
        "Belge",
        toggle_of(is_scope_document(s.scope)),
        hov_seg
    )
    val ph = (
        if is_scope_document(s.scope) then
            "Belgede ara (Enter: bul)..."
        else
            "Kasada ara..."
    ): string
    val () = ui_search_input_frame(
        f,
        r,
        SEARCH_LEFT_PIXELS,
        g.queryTop,
        arith_sub(sidew, arith_mul(2, SEARCH_LEFT_PIXELS)),
        g.queryHeight,
        g.buttonHeight,
        s.qfocus
    )
    val () = query_box_draw(
        f,
        r,
        qrows,
        @{caret = qcaret, mark = qmark},
        g,
        query_ink(),
        sidew,
        h,
        s.qfocus,
        ph,
        s.scratch
    )
    val () = visual_rows_dispose(qrows)
    val st = search_status_text(s.search_state, s.hn, qn, s.scope)
    val () =
        if not(cstr_is_empty(st)) then
            draw_s(f, r, SEARCH_LEFT_PIXELS, g.statusTop, st, col_muted())
        else
            ()
    val top = g.resultsTop
    (* a panel shorter than the results top has no room for a row: nothing to draw *)
    val () =
        if top <= h then
            search_rows(arith_sub(h, top), f, r, s, 0, top, g.rowHeight)
        else
            ()
in
    draw_search_scroll_bar(r, s, total, sidew, h)
end

(* The top of a drawn row. The rows drawn are a page and one more; they end a page and two rows
   below the tree's top at most. *)
stadef TREE_ROWS_END = PX_SUM_MAX + 2 * PX_MAX + 30 + 2 * OPT_VALUE_MAX
typedef TreeRowY = [y:nat | y <= TREE_ROWS_END] int(y)

(* left = guides still to draw (depth - d). *)
fun draw_inline_guides_m{d,n:nat | d + n <= TREE_DEPTH_MAX} .<n>. (
    left: int(n),
    r: !Rend,
    y: TreeRowY,
    h: PxNat,
    d: int(d),
    indent: OptValue
): void =
    if left = 0 then
        ()
    else let
        val gx = arith_add(18, tree_indent_w(d, indent))
        val () = rend_rect(r, gx, y, 1, h, col_tree_guide())
    in
        draw_inline_guides_m(left - 1, r, y, h, arith_add(d, 1), indent)
    end

(* The name a tree row shows: the last part of its path, a note without ".md". *)
fun tree_row_label(tree: !Buf, off: Sz, n: Sz, mark: DirMark, dst: &Buf >> _): void = let
    var base = buf_make(DRAW_TREE_ROW_BASE_INITIAL_BYTES)
    val () = append_stored(base, tree, off, n, "tree_path")
    val () = base_name(base, dst)
    val () =
        if is_dir_mark(mark, DirNo) then
            strip_md_ext(dst)
        else
            ()
in
    buf_free(base)
end

(* A row of the sidebar that has the whole of a narrow window, its name in s.scratch: a folder has its picture before the
   name and tells at the right end whether it is open. *)
fun draw_tree_row_wide(
    f: !Font,
    r: !Rend,
    s: &App_record,
    source: TreeSource,
    row_y: TreeRowY,
    sidew: PxPos,
    row: TreeRow
): void = let
    val row_h = tree_row_h(s)
    val chosen = s.sel = source
    val folder = is_dir_mark(row.dir, DirYes)
    val () =
        if chosen then
            rend_rrect(
                r,
                6,
                arith_add(row_y, 2),
                max(1, arith_sub(sidew, 12)),
                arith_sub(row_h, 4),
                8,
                col_accent()
            )
        else
            ()
    val x = arith_add(18, tree_indent_w(row.depth, s.run.tree_indent))
    val name_x = arith_add(x, 24)
    val room = max(1, arith_sub(arith_sub(sidew, 40), name_x))
    val col = if chosen then col_white() else col_text()
    val () = ui_draw_fitted_buf(f, r, name_x, row_y, room, row_h, 0, 0, Off, s.scratch, col)
in
    if folder then let
        val () = ui_draw_icon(
            f,
            r,
            UI_ICON_FOLDER,
            x,
            arith_add(row_y, arith_ndiv(arith_sub(row_h, 16), 2)),
            16,
            col_muted()
        )
        val way =
            if tree_row_is_open(s, source) then
                UI_ICON_DOWN_ARROW
            else
                UI_ICON_RIGHT_ARROW
    in
        ui_draw_icon(
            f,
            r,
            way,
            arith_sub(sidew, 32),
            arith_add(row_y, arith_ndiv(arith_sub(row_h, 10), 2)),
            10,
            col_muted()
        )
    end else
        ()
end

fun draw_tree_row_at(
    f: !Font,
    r: !Rend,
    s: &App_record,
    source: TreeSource,
    row_y: TreeRowY,
    sidew: PxPos,
    row: TreeRow
): void = let
    val depth = row.depth
    val mark = row.dir
    val off = row.text_off
    val n = row.text_len
    val is_sel = s.sel = source
    val row_h = tree_row_h(s)
in
    if is_prompt_rename(s.prompt) andalso is_sel then let
        val () = rend_rrect(
            r,
            6,
            arith_add(row_y, 2),
            max(1, arith_sub(sidew, 12)),
            arith_sub(row_h, 4),
            6,
            col_accent_soft()
        )
        val indent = tree_indent_w(depth, s.run.tree_indent)
        val () = draw_inline_guides_m(depth, r, row_y, row_h, 0, s.run.tree_indent)
        val exp_x = arith_add(14, indent)
        val () =
            if is_dir_mark(mark, DirYes) then
                ui_expander(
                    f,
                    r,
                    exp_x,
                    arith_add(row_y, arith_ndiv(arith_sub(row_h, 8), 2)),
                    toggle_of(tree_row_is_open(s, source)),
                    Off
                )
            else
                ()
        val edit_x = arith_add(22, indent)
        val edit_w = max(48, arith_sub(arith_sub(sidew, 10), edit_x))
        val caret = edit_line_caret(s.promptb, s.line_sel)
        val mark = edit_line_mark(s.promptb, s.line_sel)
    in
        ui_line_edit_draw(
            f,
            r,
            edit_x,
            arith_add(row_y, 3),
            edit_w,
            arith_sub(row_h, 6),
            s.promptb,
            caret,
            mark,
            On,
            ""
        )
    end else let
        val () = tree_row_label(s.tree, off, n, mark, s.scratch)
        val icon = UI_ICON_NONE
        val is_hov =
            s.hoverx >= 6
                andalso s.hoverx < arith_sub(sidew, 6)
                andalso s.hovery >= row_y
                andalso s.hovery < arith_add(row_y, row_h)
        val () =
            if is_on(s.narrow) then
                draw_tree_row_wide(f, r, s, source, row_y, sidew, row)
            else
                ui_cell(
                    f,
                    r,
                    6,
                    row_y,
                    arith_sub(sidew, 12),
                    row_h,
                    depth,
                    toggle_of(is_dir_mark(mark, DirYes)),
                    toggle_of(tree_row_is_open(s, source)),
                    icon,
                    buffer_c_string(s.scratch),
                    "",
                    toggle_of(is_sel),
                    toggle_of(is_hov)
                )
        val flashing =
            source = s.tree_flash_row
                andalso s.tree_flash_until_ns > 0LL
                andalso s.now < s.tree_flash_until_ns
    in
        if flashing then
            rend_rect(
                r,
                6,
                arith_add(row_y, 1),
                arith_sub(sidew, 12),
                arith_sub(row_h, 2),
                col_row_flash()
            )
        else
            ()
    end
end

fun draw_tree_row(
    f: !Font,
    r: !Rend,
    s: &App_record,
    source: TreeSource,
    row_y: TreeRowY,
    sidew: PxPos
): void =
    case+ tree_meta_row(s.tmeta, source) of
    | ~Some_vt(row) => draw_tree_row_at(f, r, s, source, row_y, sidew, row)
    | ~None_vt() => ()

(* left = rows still to draw, the next of them viewrow with its top at row_y: all of them end at
   TREE_ROWS_END at most. *)
fun file_rows_with_fuel
    {n,v,h,y:nat | n + v <= PX_SUM_MAX + 1; h <= OPT_VALUE_MAX}
    {b:int | y + b <= TREE_ROWS_END}
    .<n>.
(
    pf: MUL(n, h, b) | left: int(n),
    f: !Font,
    r: !Rend,
    s: &App_record,
    viewrow: int(v),
    row_y: int(y),
    row_h: int(h),
    sidew: PxPos
): void =
    if left = 0 then
        ()
    else let
        prval MULind(pf1) = pf
        prval () = mul_nat_nat_nat(pf1)
        val source = tree_source_for_view(s, arith_add(s.treescroll, viewrow))
    in
        if source >= 0 then (
            draw_tree_row(f, r, s, source, row_y, sidew);
            file_rows_with_fuel(
                pf1 | left - 1,
                f,
                r,
                s,
                arith_add(viewrow, 1),
                arith_add(row_y, row_h),
                row_h,
                sidew
            )
        ) else
            ()
    end

fun draw_sidebar_files(f: !Font, r: !Rend, s: &App_record, sidew: PxPos, h: PxSumPos): void = let
    val top_y = tree_top_y_of(s)
    (* clamp: a window shorter than the tree top leaves no height for rows *)
    val end_y = side_end(s, h)
    val visible_h = max(0, arith_sub(end_y, top_y))
    val () = tree_clamp_scroll(s, h)
    val row_h = tree_row_h(s)
    val (pf | rows) = tree_page(arith_sub(end_y, top_y), row_h)
    val total = tree_visible_count(s)
    (* one more than the page: the row the window edge cuts is drawn, as it can be clicked *)
    val () = file_rows_with_fuel(MULind(pf) | arith_add(rows, 1), f, r, s, 0, top_y, row_h, sidew)
    val shover =
        s.hoverx >= arith_sub(sidew, UI_SCROLLBAR_HIT_WIDTH)
            andalso s.hoverx < sidew
            andalso s.hovery >= top_y
    val sdrag = is_drag_tree_scroll(s.drag)
in
    if total > rows then
        ui_scroll_bar(
            r,
            arith_sub(sidew, 8),
            top_y,
            8,
            visible_h,
            Vertical,
            llint_of_int(total),
            rows,
            llint_of_int(s.treescroll),
            toggle_of(shover),
            toggle_of(sdrag)
        )
    else
        ()
end

(* The sidebar's ground and edge, drawn inside its clip; the caller pops the clip once the sidebar
   is drawn. *)
fun draw_side_frame(r: !Rend, s: &App_record, h: PxSumPos): ClipPushed = let
    val body_h = arith_sub(h, s.tb_h)
    val (pf_clip | outer) = rend_clip_push(r, 0, s.tb_h, s.sidew, body_h)
    val () = rend_rect(r, 0, s.tb_h, s.sidew, body_h, col_side())
    val () =
        if is_side_search(s.side) orelse is_on(s.narrow) then
            ()
        else
            ui_divider(r, 0, doc_top_y_of(s), s.sidew, Horizontal)
    val active_div =
        is_drag_split(s.drag) orelse (not(is_drag_file(s.drag)) andalso side_divider_hovered(s))
    val () =
        if is_on(s.narrow) then
            ()
        else if active_div then
            rend_rect(r, arith_sub(s.sidew, 3), s.tb_h, 3, body_h, col_accent())
        else
            ui_divider(r, arith_sub(s.sidew, 1), s.tb_h, body_h, Vertical)
in
    (pf_clip | outer)
end

fun side_title(sd: Sidebar): string =
    if is_side_files(sd) then
        "Gezgin"
    else if is_side_search(sd) then
        "Genel Arama"
    else
        "Ayarlar"

fun draw_side_title(f: !Font, r: !Rend, s: &App_record): void =
    ui_draw_fitted_text(
        f,
        r,
        0,
        s.tb_h,
        s.sidew,
        s.hdr_h,
        12,
        12,
        Off,
        side_title(s.side),
        col_heading()
    )
