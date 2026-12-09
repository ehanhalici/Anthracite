staload "data_font/text/font_text_draw.sats"

fun tree_expander_hit(s: &App_record, source: int, x: int): bool =
    if ilt(source, 0) then
        false
    else (
        case+ meta_depth(s.tmeta, source) of
        | ~Some_vt(depth) => let
                val expander_x = iadd(14, imul(depth, s.run.tree_indent))
            in
                is_dir_mark(meta_dir(s.tmeta, source), DirYes)
                    andalso ige(x, expander_x)
                    andalso ilt(x, iadd(expander_x, 18))
            end
        | ~None_vt() => false
    )

(* The row n - left and the rows after it compared in order (the measure left); ~1 when none
   matches. *)
fun find_tree_row_by_path_m{left,n:nat | left <= n} .<left>. (
    s: &App_record,
    target: !Buf,
    left: int(left),
    n: int(n)
): [r:int | ~1 <= r; r < n] int(r) =
    if left = 0 then
        ~1
    else let
        val i = arith_sub(n, left)
        var rp = buf_make(256)
        val () = row_path(s.tree, s.tmeta, i, rp)
        val eq = ieq(c_strcmp(buffer_c_string(rp), buffer_c_string(target)), 0)
        val () = buf_free(rp)
    in
        if eq then
            i
        else
            find_tree_row_by_path_m(s, target, arith_sub(left, 1), n)
    end

fun find_tree_row_by_path(s: &App_record, target: !Buf): [r:int | ~1 <= r] int(r) = let
    val rows = app_nat_gate(s.tn)
in
    if rows >= 0 then
        find_tree_row_by_path_m(s, target, rows, rows)
    else let
        val () = println!("event=reveal_in_tree status=rejected reason=negative_row_count")
    in
        ~1
    end
end

(* The tree listed again; the selected row follows its path (rows move when the list or the
   order changes), so a new note still goes where the user last clicked. *)
fun ensure_tree_fresh(pf: !Ingress | s: &App_record >> _): void =
    if is_on(s.treedirty) andalso is_side_files(s.side) then let
        val had_sel = ige(s.sel, 0) andalso ilt(s.sel, s.tn)
        var kept: Buf = buf_make(256)
        val () =
            if had_sel then
                row_path(s.tree, s.tmeta, s.sel, kept)
            else
                buffer_preserve(kept)
        val () =
            if igt(s.tn, 0) then
                sync_open_dirs_from_tree(s)
            else
                ()
        val () = buffer_clear(s.tree)
        val () = buffer_clear(s.tmeta)
        val () = buffer_clear(s.topen)
        val () = s.tn := 0
        val () = app_tree_scan(pf | s.vault, 0, s.tmeta, s.tree, s.tn, s.tree_sort)
        val () = tree_open_defaults(s.tree, s.tmeta, s.open_dirs, s.topen, s.tn)
        val () = s.sel := (
            if had_sel then
                find_tree_row_by_path(s, kept)
            else
                ~1
        )
        val () = buf_free(kept)
    in
        s.treedirty := Off
    end else
        ()

macdef SEARCH_LEFT_PIXELS = 8
macdef SEARCH_CHILD_INDENT_PIXELS = 20

(* text[o, o + left) against vault[i, i + left); both ranges are tested once at the entry. *)
fun relative_prefix_in{c1,c2,o,i,n:nat | o + n <= c1; i + n <= c2} .<n>. (
    text: !BufN(c1),
    o: int(o),
    vault: !BufN(c2),
    i: int(i),
    left: int(n)
): bool =
    if left = 0 then
        true
    else if ieq(bufn_get(text, o), bufn_get(vault, i)) then
        relative_prefix_in(text, o + 1, vault, i + 1, left - 1)
    else
        false

(* Both buffers hold the compared range (bufn_reserve states the capacities as
   static indices; it is a no-op while the lengths are inside the buffers). *)
fun relative_prefix_checked{c1,c2,m:nat}(
    text: &BufN(c1) >> BufN(c1b),
    off: int,
    vault: &BufN(c2) >> BufN(c2b),
    n: int(m)
): #[c1b,c2b:nat] bool = let
    val o = app_nat_gate(off)
in
    if o < 0 then let
        val () = println!("event=relative_prefix status=rejected reason=negative_offset")
    in
        false
    end else let
        val () = bufn_reserve(text, o + n)
        val () = bufn_reserve(vault, n)
    in
        relative_prefix_in(text, o, vault, 0, n)
    end
end

fun search_relative_prefix{m:nat}(
    n: int(m),
    text: &Buf >> _,
    off: int,
    vault: &Buf >> _
): bool = let
    val () = buf_index_var(text)
    val () = buf_index_var(vault)
    val r = relative_prefix_checked(text, off, vault, n)
    val () = buf_unindex_var(vault)
    val () = buf_unindex_var(text)
in
    r
end

fun norm_search_char(b: int): int =
    if ieq(b, 9) orelse ieq(b, 10) orelse ieq(b, 13) then
        32
    else
        b

(* src[i, e) is inside the capacity (stated once by bufn_reserve), so every read is proven. *)
fun norm_range_in{c,i,e:nat | i <= e; e <= c} .<e-i>. (
    src: !BufN(c),
    i: int(i),
    e: int(e),
    dst: &Buf >> _,
    prev_sp: bool,
    collapse: bool
): bool =
    if i >= e then
        prev_sp
    else let
        val c = norm_search_char(bufn_get(src, i))
        val is_sp = ieq(c, 32)
        val next_sp =
            if collapse andalso is_sp then (
                if prev_sp then
                    true
                else
                    (buf_push(dst, 32); true)
            ) else
                (buf_push(dst, c); is_sp)
    in
        norm_range_in(src, i + 1, e, dst, next_sp, collapse)
    end

fun norm_range_loop(
    src: &Buf >> _,
    i: int,
    en: int,
    dst: &Buf >> _,
    prev_sp: bool,
    collapse: bool
): bool = let
    val [s:int] s = airlock_int(i)
    val [e:int] e = airlock_int(en)
in
    if s >= e then
        prev_sp
    else if s < 0 then let
        val () = println!("event=norm_range status=rejected reason=negative_start")
    in
        prev_sp
    end else let
        val () = buf_index_var(src)
        val () = bufn_reserve(src, e)
        val r = norm_range_in(src, s, e, dst, prev_sp, collapse)
        val () = buf_unindex_var(src)
    in
        r
    end
end

(* The end of b[st, en) without its trailing spaces; st when the range is empty. *)
fun trim_back_in{c,s,e:nat | e <= c} .<e>. (
    b: !BufN(c),
    st: int(s),
    en: int(e)
): [r:nat | r == s || r <= e] int(r) =
    if en <= st then
        st
    else if ieq(bufn_get(b, arith_sub(en, 1)), 32) then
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
    else if ieq(bufn_get(b, s), 32) then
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
    off: int,
    len: int,
    match: int,
    count: int,
    norm: &Buf >> _
): @(Sz, Sz) = let
    val () = buffer_clear(norm)
    (* match, count and len are never negative: draw_search_match rejects such a row before it gets here *)
    val m_off = imin(match, len)
    val m_cnt = imin(count, isub(len, m_off))
    val p0 = iadd(off, m_off)
    val p1 = iadd(p0, m_cnt)
    val p2 = iadd(off, len)
    (* why: each range states its own leading space state; the state a range ends in is not needed *)
    val _ =
        if igt(m_off, 0) then
            norm_range_loop(src, off, p0, norm, true, true)
        else
            false
    val m_st = buf_len(norm)
    (* why: each range states its own leading space state; the state a range ends in is not needed *)
    val _ =
        if igt(m_cnt, 0) then
            norm_range_loop(src, p0, p1, norm, false, false)
        else
            false
    val m_en = buf_len(norm)
    (* why: each range states its own leading space state; the state a range ends in is not needed *)
    val _ =
        if ilt(p1, p2) then
            norm_range_loop(src, p1, p2, norm, false, true)
        else
            false
    val nlen = buf_len(norm)
    val trimmed = trim_sp_back(norm, m_en, nlen)
    val () = buf_truncate(norm, trimmed)
in
    @(m_st, m_en)
end

fun slice_width(f: !Font, r: !Rend, b: !Buf, st: int, en: int, seg: &Buf >> _): int =
    if ige(st, en) then
        0
    else let
        val () = buffer_clear(seg)
        val () = buffer_append_range(seg, b, st, en)
        val slen = buf_len(seg)
    in
        font_width_buf(f, r, seg, slen)
    end

(* The scans below read b[i, e): the range is stated once (bufn_reserve), then proven. *)
fun skip_utf8_in{c,i,e:nat | i <= e; e <= c; c <= SZ_MAX} .<e-i>. (
    b: !BufN(c),
    i: int(i),
    e: int(e)
): [r:int | i <= r; r <= e] int(r) =
    if i >= e then
        e
    else let
        val c = bufn_get(b, i)
    in
        if ige(c, 128) andalso ile(c, 191) then
            skip_utf8_in(b, arith_add(i, 1), e)
        else
            i
    end

fun skip_utf8_cont(b: &Buf >> _, i: int, en: int): int = let
    val [s:int] s = airlock_int(i)
    val [e:int] e = airlock_int(en)
in
    if s >= e then
        imin(i, en)
    else if s < 0 then let
        val () = println!("event=skip_utf8_cont status=rejected reason=negative_start")
    in
        imin(i, en)
    end else let
        val () = buf_index_var(b)
        val () = bufn_reserve(b, e)
        val r = skip_utf8_in(b, s, e)
        val () = buf_unindex_var(b)
    in
        r
    end
end

(* skip_utf8_cont on a range whose ends are naturals: the first byte at or after i that is not a
   continuation byte, or en. *)
fun skip_utf8_cont_of{s,e:nat | s <= e}(
    b: &Buf >> _,
    i: int(s),
    en: int(e)
): [r:int | s <= r; r <= e] int(r) =
    if i >= en then
        en
    else let
        val () = buf_index_var(b)
        val () = bufn_reserve(b, en)
        val r = skip_utf8_in(b, i, en)
        val () = buf_unindex_var(b)
    in
        r
    end

(* Just past the first space of b[i, e), or e when there is none. *)
fun find_sp_in{c,i,e:nat | i < e; e <= c; c <= SZ_MAX} .<e-i>. (
    b: !BufN(c),
    i: int(i),
    e: int(e)
): [r:int | i < r; r <= e] int(r) = let
    val next = arith_add(i, 1)
in
    if ieq(bufn_get(b, i), 32) then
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
    val char_nxt = skip_utf8_cont_of(b, arith_add(i, 1), en)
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
    max_w: int,
    seg: &Buf >> _
): [k:int | i <= k; k <= e] int(k) =
    if i >= en then
        en
    else if ile(slice_width(f, r, b, i, en, seg), max_w) then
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
    max_w: int,
    seg: &Buf >> _
): [k:nat | k <= e] int(k) =
    if st < en then (
        if igt(max_w, 0) then
            fit_suffix_m(f, r, b, st, en, max_w, seg)
        else
            en
    ) else
        en

fun fit_prefix_end{s,e:nat | e <= SZ_MAX}(
    f: !Font,
    r: !Rend,
    b: &Buf >> _,
    st: int(s),
    en: int(e),
    max_w: int,
    seg: &Buf >> _
): [k:nat | k == s || k <= e] int(k) =
    if st >= en then
        st
    else if ile(max_w, 0) then
        st
    else let
        val () = buffer_clear(seg)
        val () = buffer_append_range(seg, b, st, en)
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

fun draw_buf_range(
    f: !Font,
    r: !Rend,
    b: !Buf,
    st: int,
    en: int,
    x: int,
    y: int,
    col: uint,
    seg: &Buf >> _
): void =
    if ilt(st, en) then let
        val () = buffer_clear(seg)
        val () = buffer_append_range(seg, b, st, en)
        val slen = buf_len(seg)
    in
        (* why: the drawn width is not needed after painting *)
        seen_int(font_draw_buf(f, r, x, y, seg, slen, col))
    end else
        ()

fun draw_match_pre{m:nat | m <= SZ_MAX}(
    f: !Font,
    r: !Rend,
    norm: &Buf >> _,
    m_st: int(m),
    tx: int,
    ty0: int,
    ty1: int,
    tw: int,
    mx: int,
    seg: &Buf >> _
): void = let
    val left_w = isub(mx, tx)
    val s1 = (
        if igt(m_st, 0) andalso igt(left_w, 4) then
            fit_suffix_start(f, r, norm, 0, m_st, left_w, seg)
        else
            m_st
    ): natLte(m)
    val pw1 = slice_width(f, r, norm, s1, m_st, seg)
    val () = draw_buf_range(f, r, norm, s1, m_st, imax(tx, isub(mx, pw1)), ty1, col_text(), seg)
    val e0 = trim_sp_back(norm, 0, s1)
    val s0 = (
        if igt(e0, 0) then
            fit_suffix_start(f, r, norm, 0, e0, tw, seg)
        else
            0
    ): int
in
    if ilt(s0, e0) then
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
    tx: int,
    ty1: int,
    ty2: int,
    tw: int,
    rx: int,
    seg: &Buf >> _
): void = let
    (* clamp: a keyword that fills the card width ends at or past the card edge and leaves no room after it *)
    val rw = imax(0, isub(iadd(tx, tw), rx))
    val e1 = (
        if ilt(m_en, nlen) andalso igt(rw, 4) then
            fit_prefix_end(f, r, norm, m_en, nlen, rw, seg)
        else
            m_en
    ): [k:nat | k == m || k <= n] int(k)
    val () = draw_buf_range(f, r, norm, m_en, e1, rx, ty1, col_text(), seg)
    val s2 = skip_sp_fwd(norm, e1, nlen)
    val e2 = (
        if ilt(s2, nlen) then
            fit_prefix_end(f, r, norm, s2, nlen, tw, seg)
        else
            s2
    ): int
in
    if ilt(s2, e2) then
        draw_buf_range(f, r, norm, s2, e2, tx, ty2, col_muted(), seg)
    else
        ()
end

typedef SearchRow = @{
    match_at = int,
    text_off = int,
    length = int,
    match_length = int
}

(* One checked row (SEARCH_RESULT_WORDS words), then four proven reads; None when
   the table holds no such row. *)
fun search_result_row(hmeta: &Buf >> _, row: int): Option_vt(SearchRow) = let
    fun pick(q: @(int, int, int, int), k: int): int =
        if ieq(k, 0) then
            q.0
        else if ieq(k, 1) then
            q.1
        else if ieq(k, 2) then
            q.2
        else
            q.3
in
    case+ meta_quad(hmeta, row) of
    | ~Some_vt(q) => Some_vt(@{
            match_at = pick(q, SEARCH_RESULT_MATCH),
            text_off = pick(q, SEARCH_RESULT_TEXT),
            length = pick(q, SEARCH_RESULT_LENGTH),
            match_length = pick(q, SEARCH_RESULT_MATCH_LENGTH)
        })
    | ~None_vt() => None_vt()
end

(* The name a file header shows: its path inside the vault. *)
fun search_header_label(s: &App_record, off: int, length: int, label: &Buf >> _): void = let
    val root = buf_len(s.vault)
    val relative = igt(length, root) andalso search_relative_prefix(root, s.hits, off, s.vault)
    val skip = if relative then arith_add(root, 1) else 0
    val () = buffer_clear(label)
    val () = buffer_append_range(label, s.hits, iadd(off, skip), iadd(off, length))
in
    if ieq(length, 0) then
        buffer_append_string(label, "Adsız belge")
    else
        ()
end

fun draw_search_header_row(
    f: !Font,
    r: !Rend,
    s: &App_record,
    row: int,
    y: int,
    hit: SearchRow
): void = let
    val match_cnt = hit.match_length
    var label: Buf = buf_make(0)
    val () = search_header_label(s, hit.text_off, hit.length, label)
    var cbuf: Buf = buf_make(16)
    val () = buffer_append_integer(cbuf, match_cnt)
    val expanded =
        if ilt(row, buf_len(s.ixq)) then
            not(buf_byte_is(s.ixq, row, 1))
        else
            true
    val g = s.search_layout
    val hdr_h = imin(g.rowHeight, arith_add(font_line_h(f), 10))
    val hdr_y = iadd(y, idiv(isub(g.rowHeight, hdr_h), 2))
    val is_sel = ieq(row, s.selected_search_row)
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

fun draw_search_header(f: !Font, r: !Rend, s: &App_record, row: int, y: int): void =
    case+ search_result_row(s.hmeta, row) of
    | ~Some_vt(hit) =>
        if ilt(hit.match_length, 0) then
            println!(
                "event=search_header status=rejected reason=negative_match_count row=",
                row,
                " value=",
                hit.match_length
            )
        else
            draw_search_header_row(f, r, s, row, y, hit)
    | ~None_vt() => ()

fun draw_search_card_box(r: !Rend, cx: int, cy: int, cw: int, ch: int, sel: Toggle): void = let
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
    klen: int,
    tx: int,
    ty1: int,
    tw: int,
    lh: int,
    mx: int,
    kw_w: int
): void =
    if igt(klen, 0) then let
        val () = rend_rrect(
            r,
            imax(tx, isub(mx, 2)),
            ty1,
            imin(tw, iadd(kw_w, 4)),
            lh,
            3,
            col_match_badge()
        )
    in
        (* why: the drawn width is not needed after painting *)
        seen_int(font_draw_buf(f, r, mx, ty1, kbuf, klen, col_match_badge_text()))
    end else
        ()

fun fit_keyword_end(f: !Font, r: !Rend, b: !Buf, st: int, en: int, mw: int, seg: &Buf >> _): int =
    if ige(st, en) then
        st
    else let
        val () = buffer_clear(seg)
        val () = buffer_append_range(seg, b, st, en)
        val slen = buf_len(seg)
    in
        iadd(st, ui_fit_str_bytes(f, r, buf_ptr(seg), slen, mw))
    end

fun draw_search_card_lines{a,b:nat | a <= SZ_MAX}(
    f: !Font,
    r: !Rend,
    norm: &Buf >> _,
    m_st: int(a),
    m_en: int(b),
    tx: int,
    cy: int,
    tw: int,
    text_lh: int,
    seg: &Buf >> _
): void = let
    val kfit = fit_keyword_end(f, r, norm, m_st, m_en, tw, seg)
    val kw_w = slice_width(f, r, norm, m_st, kfit, seg)
    (* clamp: a keyword as wide as the card text (or wider, when one glyph does not fit) starts at the text origin *)
    val mx = iadd(tx, idiv(imax(0, isub(tw, kw_w)), 2))
    val ty0 = iadd(cy, 4)
    val ty1 = iadd(ty0, text_lh)
    val ty2 = iadd(ty1, text_lh)
    val () = draw_match_pre(f, r, norm, m_st, tx, ty0, ty1, tw, mx, seg)
    val nlen = buf_len(norm)
    val () = draw_match_post(f, r, norm, m_en, nlen, tx, ty1, ty2, tw, iadd(mx, kw_w), seg)
    val () = buffer_clear(seg)
    val () =
        if ilt(m_st, kfit) then
            buffer_append_range(seg, norm, m_st, kfit)
        else
            ()
    val klen = buf_len(seg)
in
    draw_search_card_keyword(f, r, seg, klen, tx, ty1, tw, text_lh, mx, kw_w)
end

fun draw_search_match_row(
    f: !Font,
    r: !Rend,
    s: &App_record,
    row: int,
    y: int,
    hit: SearchRow
): void = let
    val off = hit.text_off
    val length = hit.length
    val match = imin(length, hit.match_at)
    val count = imin(isub(length, match), hit.match_length)
    val g = s.search_layout
    val cx = arith_add(SEARCH_LEFT_PIXELS, 4)
    val cy = iadd(y, 2)
    val cw = imax(48, arith_sub(s.sidew, arith_add(arith_mul(2, SEARCH_LEFT_PIXELS), 8)))
    val ch = imax(16, arith_sub(g.rowHeight, 4))
    val () = draw_search_card_box(r, cx, cy, cw, ch, toggle_of(ieq(row, s.selected_search_row)))
    val text_lh = imin(imax(1, font_line_h(f)), idiv(imax(12, isub(ch, 8)), 3))
    var norm: Buf = buf_make(imax(16, iadd(length, 8)))
    var seg: Buf = buf_make(imax(16, iadd(length, 8)))
    val @(m_st, m_en) = normalize_snippet(s.hits, off, length, match, count, norm)
    val () = draw_search_card_lines(
        f,
        r,
        norm,
        m_st,
        m_en,
        arith_add(cx, 8),
        cy,
        imax(24, isub(cw, 16)),
        text_lh,
        seg
    )
    val () = buf_free(seg)
in
    buf_free(norm)
end

fun draw_search_match(f: !Font, r: !Rend, s: &App_record, row: int, y: int): void =
    case+ search_result_row(s.hmeta, row) of
    | ~Some_vt(hit) =>
        if ilt(hit.match_at, 0) orelse ilt(hit.length, 0) orelse ilt(hit.match_length, 0) then
            println!(
                "event=search_match status=rejected reason=negative_row_field row=",
                row,
                " match_at=",
                hit.match_at,
                " length=",
                hit.length,
                " match_length=",
                hit.match_length
            )
        else
            draw_search_match_row(f, r, s, row, y, hit)
    | ~None_vt() => ()

fun draw_search_row(f: !Font, r: !Rend, s: &App_record, row: int, y: int): void = let
    val () = rend_clip_push(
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
    rend_clip_pop(r)
end

fun search_rows{n:nat} .<n>. (left: int(n), f: !Font, r: !Rend, s: &App_record, index: int): void =
    if left = 0 then
        ()
    else let
        val source = search_source_row(s.hmeta, s.ixq, iadd(s.hscroll, index))
        val y = iadd(s.search_layout.resultsTop, imul(index, s.search_layout.rowHeight))
        val () =
            if ige(source, 0) then
                draw_search_row(f, r, s, source, y)
            else
                ()
    in
        if ilt(source, 0) then
            ()
        else
            search_rows(left - 1, f, r, s, iadd(index, 1))
    end

fun search_status_text(state: int, hn: int, qlen: int, scope: int): string =
    if ieq(qlen, 0) then
        ""
    else if ieq(state, SEARCH_RUNNING) then
        "Aranıyor..."
    else if ieq(state, SEARCH_UNAVAILABLE) then
        "Arama başlatılamadı"
    else if ieq(state, SEARCH_PARTIAL) then
        "Kısmi sonuç (sınır/okuma)"
    else if ieq(hn, 0) then
        "Sonuç bulunamadı"
    else if ieq(scope, 1) then
        "Belge içi (Enter: sonraki)"
    else
        "Arama tamamlandı"

(* A bar beside the results only when they do not all fit, as the file tree's. *)
fun draw_search_scroll_bar(r: !Rend, s: &App_record, total: int, sidew: PxPos, h: PxPos): void = let
    val g = s.search_layout
    val hover =
        ige(s.hoverx, arith_sub(sidew, UI_SCROLLBAR_HIT_WIDTH))
            andalso ilt(s.hoverx, sidew)
            andalso ige(s.hovery, g.resultsTop)
    val dragged = is_drag_search_scroll(s.drag)
in
    if igt(g.rows, 0) andalso igt(total, g.rows) then
        ui_scroll_bar(
            r,
            arith_sub(sidew, 8),
            g.resultsTop,
            8,
            arith_sub(h, g.resultsTop),
            Vertical,
            total,
            g.rows,
            s.hscroll,
            toggle_of(hover),
            toggle_of(dragged)
        )
    else
        ()
end

fun draw_sidebar_search(f: !Font, r: !Rend, s: &App_record, sidew: PxPos, h: PxPos): void = let
    val g = search_geometry_ex(font_document_line_px(f, font_line_h(f)), s.tb_h, sidew, h)
    val () = s.search_layout := g
    val total = search_visible_count(s.hmeta, s.ixq)
    (* clamp: fewer results than rows fit in the panel have no scroll range *)
    val () = s.hscroll := imin(s.hscroll, imax(0, arith_sub(total, g.rows)))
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
    val in_bar =
        ige(s.hovery, g.buttonTop) andalso ilt(s.hovery, arith_add(g.buttonTop, g.buttonHeight))
    val hov_seg =
        if not(in_bar) then
            ~1
        else if ige(s.hoverx, SEARCH_LEFT_PIXELS) andalso ilt(s.hoverx, g.secondX) then
            0
        else if ige(s.hoverx, g.secondX) andalso ilt(s.hoverx, arith_sub(sidew, SEARCH_LEFT_PIXELS))
        then
            1
        else
            ~1
    val () = ui_segmented_pair(
        f,
        r,
        SEARCH_LEFT_PIXELS,
        g.buttonTop,
        arith_sub(sidew, arith_mul(2, SEARCH_LEFT_PIXELS)),
        g.buttonHeight,
        "Kasa",
        "Belge",
        toggle_of(ieq(s.scope, SEARCH_SCOPE_DOCUMENT)),
        hov_seg
    )
    val ph = (
        if ieq(s.scope, 1) then
            "Belgede ara (Enter: bul)..."
        else
            "Kasada ara..."
    ): string
    val () = ui_search_input_draw(
        f,
        r,
        SEARCH_LEFT_PIXELS,
        g.queryTop,
        arith_sub(sidew, arith_mul(2, SEARCH_LEFT_PIXELS)),
        g.queryHeight,
        s.query,
        qcaret,
        qmark,
        s.qfocus,
        ph
    )
    val st = search_status_text(s.search_state, s.hn, qn, s.scope)
    val () =
        if igt(c_strlen(st), 0) then
            draw_s(f, r, SEARCH_LEFT_PIXELS, g.statusTop, st, col_muted())
        else
            ()
    val k = app_nat_gate(g.rows)
    (* No room for a result row (rows at or below 0) is the empty range: nothing to draw. *)
    val () = if k > 0 then search_rows(k, f, r, s, 0) else ()
in
    draw_search_scroll_bar(r, s, total, sidew, h)
end

(* left = guides still to draw (depth - d). *)
fun draw_inline_guides_m{n:nat} .<n>. (
    left: int(n),
    r: !Rend,
    y: int,
    h: int,
    d: int,
    indent: int
): void =
    if left = 0 then
        ()
    else let
        val gx = iadd(18, imul(d, indent))
        val () = rend_rect(r, gx, y, 1, h, col_tree_guide())
    in
        draw_inline_guides_m(left - 1, r, y, h, iadd(d, 1), indent)
    end

(* The name a tree row shows: the last part of its path, a note without ".md". *)
fun tree_row_label(tree: !Buf, off: int, n: int, mark: DirMark, dst: &Buf >> _): void = let
    var base = buf_make(DRAW_TREE_ROW_BASE_INITIAL_BYTES)
    val () = buffer_append_range(base, tree, off, iadd(off, n))
    val () = base_name(base, dst)
    val () =
        if is_dir_mark(mark, DirNo) then
            strip_md_ext(dst)
        else
            ()
in
    buf_free(base)
end

fun draw_tree_row_at(
    f: !Font,
    r: !Rend,
    s: &App_record,
    source: int,
    viewrow: int,
    sidew: int,
    row: TreeRow
): void = let
    val depth = row.depth
    val mark = row.dir
    val off = row.text_off
    val n = row.text_len
    val is_sel = ieq(s.sel, source)
    val row_h = tree_row_h(s)
    val row_y = iadd(tree_top_y_of(s), imul(viewrow, row_h))
in
    if is_prompt_rename(s.prompt) andalso is_sel then let
        val () = rend_rrect(
            r,
            6,
            iadd(row_y, 2),
            imax(1, isub(sidew, 12)),
            imax(1, isub(row_h, 4)),
            6,
            col_accent_soft()
        )
        val dk = app_nat_gate(depth)
        val () =
            if dk > 0 then
                draw_inline_guides_m(dk, r, row_y, row_h, 0, s.run.tree_indent)
            else
                ()
        val exp_x = iadd(14, imul(depth, s.run.tree_indent))
        val () =
            if is_dir_mark(mark, DirYes) then
                ui_expander(
                    f,
                    r,
                    exp_x,
                    iadd(row_y, idiv(isub(row_h, 8), 2)),
                    toggle_of(tree_row_is_open(s, source)),
                    Off
                )
            else
                ()
        val edit_x = iadd(22, imul(depth, s.run.tree_indent))
        val edit_w = imax(48, isub(isub(sidew, 10), edit_x))
        val caret = edit_line_caret(s.promptb, s.line_sel)
        val mark = edit_line_mark(s.promptb, s.line_sel)
    in
        ui_line_edit_draw(
            f,
            r,
            edit_x,
            iadd(row_y, 3),
            edit_w,
            imax(20, isub(row_h, 6)),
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
            ige(s.hoverx, 6)
                andalso ilt(s.hoverx, isub(sidew, 6))
                andalso ige(s.hovery, row_y)
                andalso ilt(s.hovery, iadd(row_y, row_h))
        val () = ui_cell(
            f,
            r,
            6,
            row_y,
            isub(sidew, 12),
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
            ieq(source, s.tree_flash_row)
                andalso s.tree_flash_until_ns > 0L
                andalso s.now < s.tree_flash_until_ns
    in
        if flashing then
            rend_rect(
                r,
                6,
                iadd(row_y, 1),
                isub(sidew, 12),
                imax(1, isub(row_h, 2)),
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
    source: int,
    viewrow: int,
    sidew: PxPos
): void =
    case+ tree_meta_row(s.tmeta, source) of
    | ~Some_vt(row) => draw_tree_row_at(f, r, s, source, viewrow, sidew, row)
    | ~None_vt() => ()

(* left = rows still to draw (limit - viewrow). *)
fun file_rows_with_fuel{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    s: &App_record,
    viewrow: int,
    sidew: PxPos
): void =
    if left = 0 then
        ()
    else let
        val source = tree_source_for_view(s, iadd(s.treescroll, viewrow))
    in
        if ige(source, 0) then (
            draw_tree_row(f, r, s, source, viewrow, sidew);
            file_rows_with_fuel(left - 1, f, r, s, iadd(viewrow, 1), sidew)
        ) else
            ()
    end

fun draw_sidebar_files(f: !Font, r: !Rend, s: &App_record, sidew: PxPos, h: PxSumPos): void = let
    val top_y = tree_top_y_of(s)
    (* clamp: a window shorter than the tree top leaves no height for rows *)
    val visible_h = imax(0, arith_sub(h, top_y))
    val () = tree_clamp_scroll(s, h)
    val rows = tree_page_rows(s, h)
    val total = tree_visible_count(s)
    (* one more than the page: the row the window edge cuts is drawn, as it can be clicked *)
    val rk = app_nat_gate(iadd(rows, 1))
    val () =
        if rk >= 0 then
            file_rows_with_fuel(rk, f, r, s, 0, sidew)
        else
            println!("event=draw_sidebar_files status=rejected reason=negative_row_count")
    val shover =
        ige(s.hoverx, arith_sub(sidew, UI_SCROLLBAR_HIT_WIDTH))
            andalso ilt(s.hoverx, sidew)
            andalso ige(s.hovery, top_y)
    val sdrag = is_drag_tree_scroll(s.drag)
in
    if igt(total, rows) then
        ui_scroll_bar(
            r,
            arith_sub(sidew, 8),
            top_y,
            8,
            visible_h,
            Vertical,
            total,
            rows,
            s.treescroll,
            toggle_of(shover),
            toggle_of(sdrag)
        )
    else
        ()
end

fun draw_side_frame(r: !Rend, s: &App_record, h: int): void = let
    val body_h = isub(h, s.tb_h)
    val () = rend_clip_push(r, 0, s.tb_h, s.sidew, body_h)
    val () = rend_rect(r, 0, s.tb_h, s.sidew, body_h, col_side())
    val () =
        if is_side_search(s.side) then
            ()
        else
            ui_divider(r, 0, doc_top_y_of(s), s.sidew, Horizontal)
    val active_div =
        is_drag_split(s.drag) orelse (not(is_drag_file(s.drag)) andalso side_divider_hovered(s))
in
    if active_div then
        rend_rect(r, arith_sub(s.sidew, 3), s.tb_h, 3, body_h, col_accent())
    else
        ui_divider(r, arith_sub(s.sidew, 1), s.tb_h, body_h, Vertical)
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
