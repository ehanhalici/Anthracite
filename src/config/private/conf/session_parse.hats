(* ---- Named fallbacks (conf.sats) ---- *)

implement tab_pane_code(p) =
    case+ p of
      PaneLeft() => 0
    | PaneRight() => 1

implement session_fallback_font_px() = SESSION_DEFAULT_FONT_PX

implement session_fallback_doc_font_px(editor) = editor

implement session_fallback_viewmode() = ViewEdit()

implement session_fallback_split() = false

implement session_fallback_side_open() = true

implement session_fallback_sidew() = SIDE_MIN

implement session_fallback_active(n, v) = if ilt(v, 0) then 0 else n - 1

implement session_fallback_scroll() = 0

implement session_fallback_pane() = PaneLeft()

fun rejected_px(
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    why: ConfReason,
    fallback: string,
    fb: FontPx
): FontPx = let
    val () = reject_push(rj, kind, why, fallback)
in
    fb
end

(* A font size between FONT_MIN and FONT_MAX. *)
fun px_value(
    v: int,
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    fallback: string,
    fb: FontPx
): FontPx = let
    val p = airlock_int(v)
in
    if p >= FONT_MIN then (
        if p <= FONT_MAX then
            p
        else
            rejected_px(rj, kind, ConfOutOfRange(), fallback, fb)
    ) else
        rejected_px(rj, kind, ConfOutOfRange(), fallback, fb)
end

fun px_field{n,k:nat}(
    b: !BufN(n),
    key: string,
    klen: int(k),
    kind: string,
    fallback: string,
    fb: FontPx,
    rj: &ConfRejectList >> ConfRejectList
): FontPx =
    case+ int_field(b, key, klen) of
    | ~IntAt(v) => px_value(v, rj, kind, fallback, fb)
    | ~IntBad(why) => rejected_px(rj, kind, why, fallback, fb)

fun rejected_flag(
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    why: ConfReason,
    fallback: string,
    fb: bool
): bool = let
    val () = reject_push(rj, kind, why, fallback)
in
    fb
end

(* A switch saved as 0 or 1. *)
fun flag_field{n,k:nat}(
    b: !BufN(n),
    key: string,
    klen: int(k),
    kind: string,
    fallback: string,
    fb: bool,
    rj: &ConfRejectList >> ConfRejectList
): bool =
    case+ int_field(b, key, klen) of
    | ~IntAt(v) =>
        if ieq(v, 0) then
            false
        else if ieq(v, 1) then
            true
        else
            rejected_flag(rj, kind, ConfOutOfRange(), fallback, fb)
    | ~IntBad(why) => rejected_flag(rj, kind, why, fallback, fb)

fun viewmode_field{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList): ViewMode = let
    val read = flag_field(
        b,
        KEY_VIEWMODE,
        KEY_VIEWMODE_LEN,
        "config.viewmode",
        "session_fallback_viewmode",
        is_view_read(session_fallback_viewmode()),
        rj
    )
in
    if read then ViewRead() else ViewEdit()
end

fun rejected_sidew(
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    why: ConfReason,
    fallback: string
): SideW = let
    val () = reject_push(rj, kind, why, fallback)
in
    session_fallback_sidew()
end

fun sidew_value(v: int, rj: &ConfRejectList >> ConfRejectList, kind: string): SideW = let
    val w = airlock_int(v)
in
    if w >= SIDE_MIN then (
        if w <= PX_MAX_VALUE then
            w
        else
            rejected_sidew(rj, kind, ConfOutOfRange(), "session_fallback_sidew")
    ) else
        rejected_sidew(rj, kind, ConfOutOfRange(), "session_fallback_sidew")
end

fun sidew_field{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList): SideW =
    case+ int_field(b, KEY_SIDEBAR_WIDTH, KEY_SIDEBAR_WIDTH_LEN) of
    | ~IntAt(v) => sidew_value(v, rj, "config.sidew")
    | ~IntBad(why) => rejected_sidew(rj, "config.sidew", why, "session_fallback_sidew")

(* A saved tab index, checked against the c saved tabs (none to check without a tab). *)
fun tab_index_field{n,k,c:nat}(
    b: !BufN(n),
    key: string,
    klen: int(k),
    kind: string,
    fallback: string,
    c: int(c),
    rj: &ConfRejectList >> ConfRejectList
): Option_vt(natLt(c)) =
    if c > 0 then (
        case+ int_field(b, key, klen) of
        | ~IntAt(v) => let
                val i = airlock_int(v)
            in
                if i >= 0 then (
                    if i < c then
                        Some_vt(i)
                    else let
                        val () = reject_push(rj, kind, ConfOutOfRange(), fallback)
                    in
                        Some_vt(session_fallback_active(c, v))
                    end
                ) else let
                    val () = reject_push(rj, kind, ConfOutOfRange(), fallback)
                in
                    Some_vt(session_fallback_active(c, v))
                end
            end
        | ~IntBad(why) => let
                val () = reject_push(rj, kind, why, fallback)
            in
                Some_vt(session_fallback_active(c, 0))
            end
    ) else
        None_vt()

(* ---- The saved tabs ---- *)

fun tab_scroll_in{n:nat}(
    b: !BufN(n),
    from: int,
    before: int,
    rj: &ConfRejectList >> ConfRejectList
): TabScroll =
    case+ int_field_in(b, KEY_SCROLL, KEY_SCROLL_LEN, from, before) of
    | ~IntAt(v) => let
            val s = airlock_int(v)
        in
            if s >= 0 then
                s
            else let
                val () =
                    reject_push(rj, "config.scroll", ConfOutOfRange(), "session_fallback_scroll")
            in
                session_fallback_scroll()
            end
        end
    | ~IntBad(why) => let
            val () = reject_push(rj, "config.scroll", why, "session_fallback_scroll")
        in
            session_fallback_scroll()
        end

fun tab_pane_in{n:nat}(
    b: !BufN(n),
    from: int,
    before: int,
    rj: &ConfRejectList >> ConfRejectList
): TabPane =
    case+ int_field_in(b, KEY_PANE, KEY_PANE_LEN, from, before) of
    | ~IntAt(v) =>
        if ieq(v, 0) then
            PaneLeft()
        else if ieq(v, 1) then
            PaneRight()
        else let
            val () = reject_push(rj, "config.pane", ConfOutOfRange(), "session_fallback_pane")
        in
            session_fallback_pane()
        end
    | ~IntBad(why) => let
            val () = reject_push(rj, "config.pane", why, "session_fallback_pane")
        in
            session_fallback_pane()
        end

fun stabs_rev{a,c:nat} .<a>. (xs: SessionTabs(a), acc: SessionTabs(c)): SessionTabs(a + c) =
    case+ xs of
    | ~STabsNil() => acc
    | ~STabsCons(p, sc, pn, rest) => stabs_rev(rest, STabsCons(p, sc, pn, acc))

fun stabs_free{n:nat} .<n>. (ts: SessionTabs(n)): void =
    case+ ts of
    | ~STabsNil() => ()
    | ~STabsCons(p, sc, pn, rest) => let
            val () = buf_free(p)
        in
            stabs_free(rest)
        end

implement session_tabs_free(ts) = stabs_free(ts)

(* One entry at p: its scroll and pane up to its closing brace; an entry whose path is not
   a closed string is skipped (session_fallback_tab). *)
fun tab_entry{n,c:nat}(
    b: !BufN(n),
    p: int,
    ok: bool,
    path: Buf,
    acc: SessionTabs(c),
    cnt: int(c),
    rj: &ConfRejectList >> ConfRejectList
): [r:nat] @(SessionTabs(r), int(r)) =
    if ok then let
        val rbrace = skip_to_char(b, p, bufn_len(b), CHAR_RBRACE)
        val sc = tab_scroll_in(b, p, rbrace, rj)
        val pn = tab_pane_in(b, p, rbrace, rj)
    in
        @(STabsCons(path, sc, pn, acc), cnt + 1)
    end else let
        val () = buf_free(path)
        val () = reject_push(rj, "config.tab", ConfMalformed(), "session_fallback_tab")
    in
        @(acc, cnt)
    end

(* left bounds the bytes still to scan (len - cursor); every tab entry moves the
   cursor forward by at least KEY_PATH_LEN, so left reaches 0 no later than the
   cursor reaches the end of the content. The tabs are gathered in reverse (acc). *)
fun tabs_left{n,k,c:nat} .<k>. (
    left: int(k),
    b: !BufN(n),
    cursor: int,
    acc: SessionTabs(c),
    cnt: int(c),
    rj: &ConfRejectList >> ConfRejectList
): [r:nat] @(SessionTabs(r), int(r)) =
    if left = 0 then
        @(stabs_rev(acc, STabsNil()), cnt)
    else let
        val p_pos = find_substr(b, KEY_PATH, cursor)
    in
        if p_pos < 0 then
            @(stabs_rev(acc, STabsNil()), cnt)
        else let
            var path = buf_make(BUF_SZ_PATH)
            val ok = extract_str_after(b, p_pos + KEY_PATH_LEN, path)
            val next = p_pos + KEY_PATH_LEN
            val @(acc2, cnt2) = tab_entry(b, p_pos, ok, path, acc, cnt, rj)
        in
            tabs_left(left - 1, b, next, acc2, cnt2, rj)
        end
    end

fun session_tabs_of{n:nat}(
    b: !BufN(n),
    rj: &ConfRejectList >> ConfRejectList
): [r:nat] @(SessionTabs(r), int(r)) = let
    val m = bufn_len(b)
in
    tabs_left(m, b, 0, STabsNil(), 0, rj)
end

(* e bounds the quoted entries, c is the cursor; each entry moves it past its closing quote. *)
fun parse_open_dirs_rec{n,e,c:nat | c <= e; e <= n} .<e-c>. (
    content: !BufN(n),
    e: int(e),
    c: int(c),
    open_dirs: &Buf >> Buf,
    tmp: &Buf >> Buf
): void = let
    val q1 = scan_char(content, e, c, CHAR_QUOTE)
in
    if q1 >= e then
        ()
    else let
        val q2 = scan_char(content, e, q1 + 1, CHAR_QUOTE)
    in
        if q2 >= e then
            ()
        else let
            val () = buffer_clear(tmp)
            val () = push_range(tmp, content, q1 + 1, q2)
            val () =
                if igt(buf_len(tmp), 0) then (
                    buffer_append_all(open_dirs, tmp);
                    buf_push(open_dirs, CHAR_LF)
                ) else
                    ()
        in
            parse_open_dirs_rec(content, e, q2 + 1, open_dirs, tmp)
        end
    end
end

fun parse_open_dirs_in{n,m,p:nat | p <= m; m <= n}(
    content: !BufN(n),
    m: int(m),
    p: int(p),
    open_dirs: &Buf >> Buf
): void = let
    val lb = scan_char(content, m, p, CHAR_LBRACKET)
    val rb = scan_char(content, m, lb, CHAR_RBRACKET)
in
    if lb < rb then (
        if rb < m then let
            var tmp = buf_make(BUF_SZ_PATH)
            val () = parse_open_dirs_rec(content, rb, lb + 1, open_dirs, tmp)
            val () = buf_free(tmp)
        in
        end else
            ()
    ) else
        ()
end

fun parse_open_dirs{n:nat}(content: !BufN(n), open_dirs: &Buf >> Buf): void = let
    val () = buffer_clear(open_dirs)
    val od_pos = find_substr(content, KEY_OPEN_DIRS, 0)
    val m = bufn_len(content)
    val [p:int] p = airlock_int(od_pos)
in
    (* p < 0: the key is not in the file, there are no open directories. *)
    if p >= 0 then (
        if p <= m then
            parse_open_dirs_in(content, m, p, open_dirs)
        else
            ()
    ) else
        ()
end

fun parse_open_dirs{n:nat}(content: !BufN(n), open_dirs: &Buf >> Buf): void = let
    val () = buffer_clear(open_dirs)
    val od_pos = find_substr(content, KEY_OPEN_DIRS, 0)
    val m = bufn_len(content)
in
    (* od_pos < 0: the key is not in the file, there are no open directories. *)
    if od_pos >= 0 then (
        if od_pos <= m then
            parse_open_dirs_in(content, m, od_pos, open_dirs)
        else
            ()
    ) else
        ()
end

fun font_path_field{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList): Buf = let
    var fp = buf_make(BUF_SZ_PATH)
    val pos = find_substr(b, KEY_FONT_PATH, 0)
in
    if pos < 0 then let
        val () = reject_push(rj, "config.font_path", ConfAbsent(), "session_fallback_font_path")
    in
        fp
    end else if extract_str_after(b, pos + KEY_FONT_PATH_LEN, fp) then
        fp
    else let
        val () = buffer_clear(fp)
        val () = reject_push(rj, "config.font_path", ConfMalformed(), "session_fallback_font_path")
    in
        fp
    end
end

implement config_parse(b, rj) = let
    val fp = font_path_field(b, rj)
    val px = px_field(
        b,
        KEY_FONT_PX,
        KEY_FONT_PX_LEN,
        "config.font_px",
        "session_fallback_font_px",
        session_fallback_font_px(),
        rj
    )
    val dpx = px_field(
        b,
        KEY_DOC_FONT_PX,
        KEY_DOC_FONT_PX_LEN,
        "config.doc_font_px",
        "session_fallback_doc_font_px",
        session_fallback_doc_font_px(px),
        rj
    )
    val vm = viewmode_field(b, rj)
    val sp = flag_field(
        b,
        KEY_SPLIT,
        KEY_SPLIT_LEN,
        "config.split",
        "session_fallback_split",
        session_fallback_split(),
        rj
    )
    val so = flag_field(
        b,
        KEY_SIDEBAR_OPEN,
        KEY_SIDEBAR_OPEN_LEN,
        "config.side_open",
        "session_fallback_side_open",
        session_fallback_side_open(),
        rj
    )
    val sw = sidew_field(b, rj)
    val @(tabs, cnt) = session_tabs_of(b, rj)
    val act = tab_index_field(
        b,
        KEY_ACTIVE,
        KEY_ACTIVE_LEN,
        "config.active",
        "session_fallback_active",
        cnt,
        rj
    )
    val ri = tab_index_field(
        b,
        KEY_RIGHT_ACTIVE,
        KEY_RIGHT_ACTIVE_LEN,
        "config.righti",
        "session_fallback_righti",
        cnt,
        rj
    )
    var od = buf_make(BUF_SZ_CONTENT)
    val () = parse_open_dirs(b, od)
in
    SessionOf(fp, px, dpx, vm, sp, so, sw, act, ri, tabs, od)
end

fun session_empty(sidew: SideW): Session =
    SessionOf(
        buf_make(BUF_SZ_PATH),
        session_fallback_font_px(),
        SESSION_DEFAULT_DOC_FONT_PX,
        ViewEdit(),
        false,
        true,
        sidew,
        None_vt(),
        None_vt(),
        STabsNil(),
        buf_make(BUF_SZ_CONTENT)
    )

implement session_missing() = session_empty(SESSION_MISSING_SIDEBAR_WIDTH)

implement session_none() = session_empty(UI_SIDEBAR_WIDTH)

implement session_free(s) =
    case+ s of
    | ~SessionOf(fp, px, dpx, vm, sp, so, sw, act, ri, tabs, od) => let
            val () = buf_free(fp)
            val () = buf_free(od)
            val () = (
                case+ act of
                  ~Some_vt(i) => ()
                | ~None_vt() => ()
            )
            val () = (
                case+ ri of
                  ~Some_vt(i) => ()
                | ~None_vt() => ()
            )
        in
            session_tabs_free(tabs)
        end
