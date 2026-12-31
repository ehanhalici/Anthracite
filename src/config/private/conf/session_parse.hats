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

implement session_fallback_active(n, miss) =
    case+ miss of
    | TabBeforeFirst() => 0
    | TabPastLast() => n - 1

implement session_fallback_scroll() = 0LL

implement session_fallback_pane() = PaneLeft()

(* No key is no refusal: only a value that is there and unusable is recorded. *)
fn reason_absent(why: ConfReason):<> bool =
    case+ why of
    | ConfAbsent() => true
    | ConfNotNumber() => false
    | ConfOutOfRange() => false
    | ConfMalformed() => false

fn reject_present(
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    why: ConfReason,
    fallback: string
):<!wrt> void =
    if reason_absent(why) then
        ()
    else
        reject_push(rj, kind, why, fallback)

(* Records an unreadable field and answers the value that stands in for it. *)
fn{a:vt@ype} rejected_or(
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    why: ConfReason,
    fallback: string,
    fb: a
):<!wrt> a = let
    val () = reject_push(rj, kind, why, fallback)
in
    fb
end

(* The same, but a field that is absent is no refusal. *)
fn{a:vt@ype} absent_or(
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    why: ConfReason,
    fallback: string,
    fb: a
):<!wrt> a = let
    val () = reject_present(rj, kind, why, fallback)
in
    fb
end

fn px_refused(
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    fallback: string
):<!wrt> Option_vt(FontPx) = let
    val () = reject_push(rj, kind, ConfOutOfRange(), fallback)
in
    None_vt()
end

(* A font size between FONT_MIN and FONT_MAX; any other is recorded and answers None. *)
fn px_checked{v:int}(
    v: int(v),
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    fallback: string
):<!wrt> Option_vt(FontPx) =
    if v >= FONT_MIN then (
        if v <= FONT_MAX then
            Some_vt(v)
        else
            px_refused(rj, kind, fallback)
    ) else
        px_refused(rj, kind, fallback)

fn px_value{v:int}(
    v: int(v),
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    fallback: string,
    fb: FontPx
):<!wrt> FontPx =
    case+ px_checked(v, rj, kind, fallback) of
    | ~Some_vt(px) => px
    | ~None_vt() => fb

fn px_field{n,k:nat | k <= SZ_MAX}(
    b: !BufN(n),
    key: string,
    klen: int(k),
    kind: string,
    fallback: string,
    fb: FontPx,
    rj: &ConfRejectList >> ConfRejectList
):<1> FontPx =
    case+ int_field(b, key, klen) of
    | ~IntAt(v) => px_value(v, rj, kind, fallback, fb)
    | ~IntBad(why) => rejected_or(rj, kind, why, fallback, fb)

(* A switch saved as 0 or 1. *)
fn flag_field{n,k:nat | k <= SZ_MAX}(
    b: !BufN(n),
    key: string,
    klen: int(k),
    kind: string,
    fallback: string,
    fb: bool,
    rj: &ConfRejectList >> ConfRejectList
):<1> bool =
    case+ int_field(b, key, klen) of
    | ~IntAt(v) =>
        if v = 0 then
            false
        else if v = 1 then
            true
        else
            rejected_or(rj, kind, ConfOutOfRange(), fallback, fb)
    | ~IntBad(why) => rejected_or(rj, kind, why, fallback, fb)

fn viewmode_field{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList):<1> ViewMode = let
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

fn sidew_refused(
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    fallback: string
):<!wrt> Option_vt(SideW) = let
    val () = reject_push(rj, kind, ConfOutOfRange(), fallback)
in
    None_vt()
end

(* A sidebar width between SIDE_MIN and PX_MAX_VALUE; any other is recorded and answers None. *)
fn sidew_checked{v:int}(
    v: int(v),
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    fallback: string
):<!wrt> Option_vt(SideW) =
    if v >= SIDE_MIN then (
        if v <= PX_MAX_VALUE then
            Some_vt(v)
        else
            sidew_refused(rj, kind, fallback)
    ) else
        sidew_refused(rj, kind, fallback)

fn sidew_value{v:int}(v: int(v), rj: &ConfRejectList >> ConfRejectList, kind: string):<!wrt> SideW =
    case+ sidew_checked(v, rj, kind, "session_fallback_sidew") of
    | ~Some_vt(w) => w
    | ~None_vt() => session_fallback_sidew()

fn sidew_field{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList):<1> SideW =
    case+ int_field(b, KEY_SIDEBAR_WIDTH, KEY_SIDEBAR_WIDTH_LEN) of
    | ~IntAt(v) => sidew_value(v, rj, "config.sidew")
    | ~IntBad(why) =>
        rejected_or(rj, "config.sidew", why, "session_fallback_sidew", session_fallback_sidew())

(* A tab index outside the c saved tabs takes the nearest one (session_fallback_active). *)
fn tab_index_nearest{c:pos}(
    kind: string,
    fallback: string,
    c: int(c),
    miss: TabMiss,
    rj: &ConfRejectList >> ConfRejectList
):<1> Option_vt(natLt(c)) = let
    val () = reject_push(rj, kind, ConfOutOfRange(), fallback)
in
    Some_vt(session_fallback_active(c, miss))
end

(* A saved tab index, checked against the c saved tabs (none to check without a tab). *)
fn tab_index_field{n,k,c:nat | k <= SZ_MAX}(
    b: !BufN(n),
    key: string,
    klen: int(k),
    kind: string,
    fallback: string,
    c: int(c),
    rj: &ConfRejectList >> ConfRejectList
):<1> Option_vt(natLt(c)) =
    if c > 0 then (
        case+ int_field(b, key, klen) of
        | ~IntAt(v) =>
            if v >= 0 then (
                if v < c then
                    Some_vt(v)
                else
                    tab_index_nearest(kind, fallback, c, TabPastLast(), rj)
            ) else
                tab_index_nearest(kind, fallback, c, TabBeforeFirst(), rj)
        | ~IntBad(why) =>
            (* an index that cannot be read takes the last tab *)
            rejected_or(rj, kind, why, fallback, Some_vt(session_fallback_active(c, TabPastLast())))
    ) else
        None_vt()

(* ---- The saved tabs ---- *)

(* The line of a tab's place; none in a file of an older version, which is no refusal. *)
fn tab_line_in{n,f,w:nat}(
    b: !BufN(n),
    from: int(f),
    before: int(w),
    rj: &ConfRejectList >> ConfRejectList
):<1> TabLine =
    case+ int_field_in(b, KEY_LINE, KEY_LINE_LEN, from, before) of
    | ~IntAt(v) =>
        if v < 0 then let
            val () = reject_push(rj, "config.line", ConfOutOfRange(), "session_fallback_scroll")
        in
            0
        end else if v >= DOC_LINE_LIMIT then let
            val () = reject_push(rj, "config.line", ConfOutOfRange(), "session_fallback_scroll")
        in
            0
        end else
            v
    | ~IntBad(why) => let
            val () = reject_present(rj, "config.line", why, "session_fallback_scroll")
        in
            0
        end

fn tab_scroll_in{n,f,w:nat}(
    b: !BufN(n),
    from: int(f),
    before: int(w),
    rj: &ConfRejectList >> ConfRejectList
):<1> TabScroll =
    case+ int_field_in(b, KEY_SCROLL, KEY_SCROLL_LEN, from, before) of
    | ~IntAt(v) => let
            val s = llint_of_int(v)
        in
            if s >= 0LL then
                s
            else let
                val () =
                    reject_push(rj, "config.scroll", ConfOutOfRange(), "session_fallback_scroll")
            in
                session_fallback_scroll()
            end
        end
    | ~IntBad(why) =>
        rejected_or(rj, "config.scroll", why, "session_fallback_scroll", session_fallback_scroll())

fn tab_pane_in{n,f,w:nat}(
    b: !BufN(n),
    from: int(f),
    before: int(w),
    rj: &ConfRejectList >> ConfRejectList
):<1> TabPane =
    case+ int_field_in(b, KEY_PANE, KEY_PANE_LEN, from, before) of
    | ~IntAt(v) =>
        if v = 0 then
            PaneLeft()
        else if v = 1 then
            PaneRight()
        else let
            val () = reject_push(rj, "config.pane", ConfOutOfRange(), "session_fallback_pane")
        in
            session_fallback_pane()
        end
    | ~IntBad(why) =>
        rejected_or(rj, "config.pane", why, "session_fallback_pane", session_fallback_pane())

fun stabs_rev{a,c:nat} .<a>. (xs: SessionTabs(a), acc: SessionTabs(c)):<> SessionTabs(a + c) =
    case+ xs of
    | ~STabsNil() => acc
    | ~STabsCons(p, line, sc, pn, rest) => stabs_rev(rest, STabsCons(p, line, sc, pn, acc))

fun stabs_free{n:nat} .<n>. (ts: SessionTabs(n)):<1> void =
    case+ ts of
    | ~STabsNil() => ()
    | ~STabsCons(p, line, sc, pn, rest) => let
            val () = buf_free(p)
        in
            stabs_free(rest)
        end

implement session_tabs_free(ts) = stabs_free(ts)

(* One entry at p: its scroll and pane up to its closing brace. *)
fn tab_entry_read{n,c,p:nat | c + 1 <= SZ_MAX}(
    b: !BufN(n),
    p: int(p),
    path: Buf,
    acc: SessionTabs(c),
    cnt: int(c),
    rj: &ConfRejectList >> ConfRejectList
):<1> @(SessionTabs(c + 1), int(c + 1)) = let
    val rbrace = skip_to_char(b, p, CHAR_RBRACE)
    val line = tab_line_in(b, p, rbrace, rj)
    val sc = tab_scroll_in(b, p, rbrace, rj)
    val pn = tab_pane_in(b, p, rbrace, rj)
in
    @(STabsCons(path, line, sc, pn, acc), cnt + 1)
end

(* An entry whose path is not a closed string is skipped (session_fallback_tab). *)
fn tab_entry_skipped{c:nat}(
    path: Buf,
    acc: SessionTabs(c),
    cnt: int(c),
    rj: &ConfRejectList >> ConfRejectList
):<1> @(SessionTabs(c), int(c)) = let
    val () = buf_free(path)
    val () = reject_push(rj, "config.tab", ConfMalformed(), "session_fallback_tab")
in
    @(acc, cnt)
end

(* left bounds the bytes still to scan (len - cursor); every tab entry moves the
   cursor forward by at least KEY_PATH_LEN, so left reaches 0 no later than the
   cursor reaches the end of the content. The tabs are gathered in reverse (acc);
   a tab is counted after at least one byte of the content, so c + left <= SZ_MAX. *)
fun tabs_left{n,k,c,u:nat | c + k <= SZ_MAX} .<k>. (
    left: int(k),
    b: !BufN(n),
    cursor: int(u),
    acc: SessionTabs(c),
    cnt: int(c),
    rj: &ConfRejectList >> ConfRejectList
):<1> [r:nat] @(SessionTabs(r), int(r)) =
    if left = 0 then
        @(stabs_rev(acc, STabsNil()), cnt)
    else let
        val p_pos = find_substr(b, KEY_PATH, KEY_PATH_LEN, cursor)
    in
        if p_pos < 0 then
            @(stabs_rev(acc, STabsNil()), cnt)
        else let
            var path = buf_make(BUF_SZ_PATH)
            val ok = extract_str_after(b, p_pos + KEY_PATH_LEN, path)
            val next = p_pos + KEY_PATH_LEN
        in
            if ok then let
                val @(acc2, cnt2) = tab_entry_read(b, p_pos, path, acc, cnt, rj)
            in
                tabs_left(left - 1, b, next, acc2, cnt2, rj)
            end else let
                val @(acc2, cnt2) = tab_entry_skipped(path, acc, cnt, rj)
            in
                tabs_left(left - 1, b, next, acc2, cnt2, rj)
            end
        end
    end

fn session_tabs_of{n:nat}(
    b: !BufN(n),
    rj: &ConfRejectList >> ConfRejectList
):<1> [r:nat] @(SessionTabs(r), int(r)) = let
    val m = bufn_len(b)
in
    tabs_left(m, b, 0, STabsNil(), 0, rj)
end

(* e bounds the quoted entries, c is the cursor; each entry moves it past its closing quote. *)
fun parse_open_dirs_rec{n,e,c:nat | c <= e; e <= n; e <= SZ_MAX} .<e-c>. (
    content: !BufN(n),
    e: int(e),
    c: int(c),
    open_dirs: &Buf >> Buf,
    tmp: &Buf >> Buf
):<1> void = let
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
                if buf_len(tmp) > 0 then (
                    buffer_append_all(open_dirs, tmp);
                    buf_push(open_dirs, CHAR_LF)
                ) else
                    ()
        in
            parse_open_dirs_rec(content, e, q2 + 1, open_dirs, tmp)
        end
    end
end

fn parse_open_dirs_in{n,m,p:nat | p <= m; m <= n; m <= SZ_MAX}(
    content: !BufN(n),
    m: int(m),
    p: int(p),
    open_dirs: &Buf >> Buf
):<1> void = let
    val lb = scan_char(content, m, p, CHAR_LBRACKET)
    val rb = scan_char(content, m, lb, CHAR_RBRACKET)
in
    if lb >= rb then
        ()
    else if rb < m then let
        var tmp = buf_make(BUF_SZ_PATH)
        val () = parse_open_dirs_rec(content, rb, lb + 1, open_dirs, tmp)
        val () = buf_free(tmp)
    in
    end else
        ()
end

fn parse_open_dirs{n:nat}(content: !BufN(n), open_dirs: &Buf >> Buf):<1> void = let
    val () = buffer_clear(open_dirs)
    val od_pos = find_substr(content, KEY_OPEN_DIRS, KEY_OPEN_DIRS_LEN, 0)
    val m = bufn_len(content)
in
    (* od_pos < 0: the key is not in the file, there are no open directories. *)
    if od_pos < 0 then
        ()
    else if od_pos <= m then
        parse_open_dirs_in(content, m, od_pos, open_dirs)
    else
        ()
end

implement config_parse(b, rj) = let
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
    SessionOf(px, dpx, vm, sp, so, sw, act, ri, tabs, od)
end

fn session_empty(sidew: SideW):<1> Session =
    SessionOf(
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
    | ~SessionOf(px, dpx, vm, sp, so, sw, act, ri, tabs, od) => let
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
