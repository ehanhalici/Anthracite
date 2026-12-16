(* An owned copy of a borrowed table, so it can be indexed without touching the borrow. *)
fun conf_copy_of(b: !Buf): Buf = let
    val n = buf_len(b)
    var c: Buf = buf_make(imax(1, iadd(n, 1)))
    val () = buf_append_at(c, b, 0, n)
in
    c
end

fun append_vault_dir(dst: &Buf >> Buf, found: bool, cdir: !Buf): void =
    if found then
        buffer_append_all(dst, cdir)
    else
        buffer_append_string(dst, "v_0")

implement conf_vault_dir_name(content, vault, dst) = let
    var cdir = buf_make(BUF_SZ_NAME)
    val found = find_vault_conf_dir_impl(content, vault, cdir)
    val () = append_vault_dir(dst, found, cdir)
in
    buf_free(cdir)
end

(* The pane of tab i: the table holds one byte per tab it knows; later tabs keep pane 0. *)
fun pane_at{c,i:nat}(tab_pane: !BufN(c), i: int(i)): int = let
    val m = bufn_len(tab_pane)
in
    if i < m then bufn_get(tab_pane, i) else 0
end

(* A scroll as the session file holds it, a 32-bit number: one past its range is written as the
   greatest one. *)
fun session_scroll(sc: TabScroll): int =
    if sc < 2147483647LL then
        int_of_llint(sc)
    else
        2147483647

fun tabs_to_json_walk{n,c,i:nat} .<n>. (
    ts: !TabList(n),
    tab_pane: !BufN(c),
    dst: &Buf >> Buf,
    i: int(i)
): void =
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

(* The borrowed pane table is read through an owned copy that is indexed once. *)
fun tabs_to_json(ts: !Tabs, tab_pane: !Buf, dst: &Buf >> Buf): void = let
    val panes = buf_index_open(conf_copy_of(tab_pane))
    val () = tabs_to_json_walk(ts, panes, dst, 0)
in
    bufn_free(panes)
end

fun session_head_base(
    json: &Buf >> Buf,
    font_px: int,
    doc_font_px: int,
    viewmode: int,
    split: int
): void = let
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

fun session_json_head(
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
): void = let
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

fun open_dirs_item{n,c,e:nat | c <= e; e <= n}(
    dst: &Buf >> Buf,
    open_dirs: !BufN(n),
    cur: int(c),
    e: int(e),
    idx: int
): void = let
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
fun open_dirs_walk{n,m,c:nat | c <= m; m <= n} .<m-c>. (
    open_dirs: !BufN(n),
    m: int(m),
    dst: &Buf >> Buf,
    cur: int(c),
    idx: int
): void =
    if cur >= m then
        ()
    else let
        val e = scan_char(open_dirs, m, cur, CHAR_LF)
        val is_nonempty = (e > cur)
        val () =
            if is_nonempty then
                open_dirs_item(dst, open_dirs, cur, e, idx)
            else
                ()
        val nxt_idx = if is_nonempty then iadd(idx, 1) else idx
    in
        if e < m then
            open_dirs_walk(open_dirs, m, dst, e + 1, nxt_idx)
        else
            ()
    end

fun open_dirs_to_json(open_dirs: !Buf, dst: &Buf >> Buf): void = let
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
