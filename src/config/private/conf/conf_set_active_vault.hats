(* An owned copy of a borrowed table, so it can be indexed without touching the borrow. *)
fn conf_copy_of(b: !Buf):<1> Buf = buf_clone(b, 1)

(* The directory of the vault, v_0 when it is not listed: a vault that is not found leaves cdir
   empty, so the fallback is the whole name. *)
implement conf_vault_dir_name(content, vault, dst) = let
    var cdir: Buf = buf_make(BUF_SZ_NAME)
    val found = find_vault_conf_dir_impl(content, vault, cdir)
    val () =
        if found then
            ()
        else
            buffer_append_string(cdir, "v_0")
    val () = buffer_append_all(dst, cdir)
in
    buf_free(cdir)
end

(* The pane of tab i: the table holds one byte per tab it knows; later tabs keep pane 0. *)
fn pane_at{c,i:nat}(tab_pane: !BufN(c), i: int(i)):<> int = let
    val m = bufn_len(tab_pane)
in
    if i < m then bufn_get(tab_pane, i) else 0
end

(* A scroll as the session file holds it, a 32-bit number: one past its range is written as the
   greatest one. *)
fn session_scroll(sc: TabScroll):<> int =
    if sc < 2147483647LL then
        int_of_llint(sc)
    else
        2147483647

fun tabs_to_json_walk{n,c,i:nat | i + n <= TABS_MAX} .<n>. (
    ts: !TabList(n),
    tab_pane: !BufN(c),
    dst: &Buf >> Buf,
    i: int(i)
):<1> void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, path, title, sc, rest) => let
            val () =
                if i > 0 then
                    buffer_append_string(dst, ",\n")
                else
                    ()
            val () = buffer_append_string(dst, "    {\"path\": \"")
            val () = buffer_append_all(dst, path)
            val () = buffer_append_string(dst, "\", \"scroll\": ")
            val () = buffer_append_integer(dst, session_scroll(sc))
            val pn = pane_at(tab_pane, i)
            val () = buffer_append_string(dst, ", \"pane\": ")
            val () = buffer_append_integer(dst, pn)
            val () = buffer_append_string(dst, "}")
        in
            tabs_to_json_walk(rest, tab_pane, dst, i + 1)
        end

(* The tab count is bounded by TABS_MAX, so the running tab number is too. *)
fn tabs_to_json_all{n,c:nat}(ts: !TabList(n), tab_pane: !BufN(c), dst: &Buf >> Buf):<1> void = let
    val () = tabs_bounded(ts)
in
    tabs_to_json_walk(ts, tab_pane, dst, 0)
end

(* The borrowed pane table is read through an owned copy that is indexed once. *)
fn tabs_to_json(ts: !Tabs, tab_pane: !Buf, dst: &Buf >> Buf):<1> void = let
    val panes = buf_index_open(conf_copy_of(tab_pane))
    val () = tabs_to_json_all(ts, panes, dst)
in
    bufn_free(panes)
end

fn session_head_base(
    json: &Buf >> Buf,
    font_px: int,
    doc_font_px: int,
    viewmode: int,
    split: int
):<1> void = let
    val () = buffer_append_string(json, "{\n  \"font_px\": ")
    val () = buffer_append_integer(json, font_px)
    val () = buffer_append_string(json, ",\n  \"doc_font_px\": ")
    val () = buffer_append_integer(json, doc_font_px)
    val () = buffer_append_string(json, ",\n  \"viewmode\": ")
    val () = buffer_append_integer(json, viewmode)
    val () = buffer_append_string(json, ",\n  \"split\": ")
    val () = buffer_append_integer(json, split)
in
end

fn session_json_head(
    json: &Buf >> Buf,
    font_px: int,
    doc_font_px: int,
    viewmode: int,
    split: int,
    active: int,
    righti: int,
    side_open: int,
    sidew: int,
    tab_cnt: int
):<1> void = let
    val () = session_head_base(json, font_px, doc_font_px, viewmode, split)
    val () = buffer_append_string(json, ",\n  \"active\": ")
    val () = buffer_append_integer(json, active)
    val () = buffer_append_string(json, ",\n  \"right_active\": ")
    val () = buffer_append_integer(json, righti)
    val () = buffer_append_string(json, ",\n  \"sidebar_open\": ")
    val () = buffer_append_integer(json, side_open)
    val () = buffer_append_string(json, ",\n  \"sidebar_width\": ")
    val () = buffer_append_integer(json, sidew)
    val () = buffer_append_string(json, ",\n  \"tab_count\": ")
    val () = buffer_append_integer(json, tab_cnt)
    val () = buffer_append_string(json, ",\n  \"tabs\": [\n")
in
end

fn open_dirs_item{n,c,e:nat | c <= e; e <= n; e <= SZ_MAX}(
    dst: &Buf >> Buf,
    open_dirs: !BufN(n),
    cur: int(c),
    e: int(e),
    idx: int
):<1> void = let
    val () =
        if igt(idx, 0) then
            buffer_append_string(dst, ",\n")
        else
            ()
    val () = buffer_append_string(dst, "    \"")
    val () = push_range(dst, open_dirs, cur, e)
    val () = buffer_append_string(dst, "\"")
in
end

(* Every entry ends at or after cur and the cursor moves one past it, so m - cur shrinks. *)
fun open_dirs_walk{n,m,c,i:nat | c <= m; m <= n; m <= SZ_MAX; i <= c} .<m-c>. (
    open_dirs: !BufN(n),
    m: int(m),
    dst: &Buf >> Buf,
    cur: int(c),
    idx: int(i)
):<1> void =
    if cur >= m then
        ()
    else let
        val [e:int] e = scan_char(open_dirs, m, cur, CHAR_LF)
        val is_nonempty = (e > cur)
        val () =
            if is_nonempty then
                open_dirs_item(dst, open_dirs, cur, e, idx)
            else
                ()
        val nxt_idx = (if is_nonempty then idx + 1 else idx): [j:nat | j <= e] int(j)
    in
        if e < m then
            open_dirs_walk(open_dirs, m, dst, e + 1, nxt_idx)
        else
            ()
    end

fn open_dirs_to_json(open_dirs: !Buf, dst: &Buf >> Buf):<1> void = let
    val n = buf_len(open_dirs)
    val () = buffer_append_string(dst, ",\n  \"open_dirs\": [")
    val () =
        if igt(n, 0) then let
            val copy = buf_index_open(conf_copy_of(open_dirs))
            val () = buffer_append_string(dst, "\n")
            val () = open_dirs_walk(copy, bufn_len(copy), dst, 0, 0)
            val () = bufn_free(copy)
        in
            buffer_append_string(dst, "\n  ")
        end else
            ()
    val () = buffer_append_string(dst, "]\n")
in
end

implement conf_session_json(
    font_px,
    doc_font_px,
    viewmode,
    split,
    active,
    righti,
    side_open,
    sidew,
    tab_pane,
    open_dirs,
    ts
) = let
    var json = buf_make(BUF_SZ_LARGE)
    val () = session_json_head(
        json,
        font_px,
        doc_font_px,
        viewmode,
        split,
        active,
        righti,
        side_open,
        sidew,
        tabs_len(ts)
    )
    val () = tabs_to_json(ts, tab_pane, json)
    val () = buffer_append_string(json, "\n  ]")
    val () = open_dirs_to_json(open_dirs, json)
    val () = buffer_append_string(json, "}\n")
in
    json
end
