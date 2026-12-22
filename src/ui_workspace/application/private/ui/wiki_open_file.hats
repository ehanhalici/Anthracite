fun tabs_idx_path_eq(ts: !Tabs, idx: int, target: !Buf): bool = let
    var cp = buf_make(256)
    val () = tabs_get_path(ts, tab_ix(idx), cp)
    val same = ieq(c_strcmp(buffer_c_string(cp), buffer_c_string(target)), 0)
    val () = buf_free(cp)
in
    same
end

fun app_push_tab_hist(s: &App_record >> _, ts: !Tabs, target: int, next_path: !Buf): void = let
    val () = app_sync_tab_hists(s, ts)
in
    if not(tabs_idx_path_eq(ts, target, next_path)) then let
        var cp = buf_make(256)
        val () = tabs_get_path(ts, tab_ix(target), cp)
        val csc = tabs_get_scroll(ts, tab_ix(target))
        val cc = tabs_caret(ts, tab_ix(target))
        val hl = app_take_tab_hists(s)
        val () =
            app_put_tab_hists(s, tab_hist_push(hl, tab_ix(target), cp, csc, cc, next_path, 0LL, 0))
    in
        buf_free(cp)
    end else
        ()
end

fun wiki_open_in_place(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    idx: int,
    anchor: &Buf >> _,
    shown: Buf,
    alen: int,
    target_act: &int >> _
): Tabs =
    if tabs_idx_path_eq(ts, idx, shown) then let
        val () = buf_free(shown)
    in
        wiki_open_existing(pf | ts, idx, anchor, alen, target_act)
    end else let
        val () = app_push_tab_hist(s, ts, idx, shown)
        val ts2 = app_open_note_at(pf | s.notice, ts, idx, shown)
        val ts3 = tabs_jump_anchor_if(pf | ts2, idx, anchor, alen)
        val () = target_act := idx
    in
        ts3
    end

fun app_wiki_dispatch_in_place(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    idx: int,
    rlen: int,
    alen: int,
    anchor: &Buf >> _,
    shown: Buf,
    target_act: &int >> _
): Tabs =
    if rlen < 0 then let
        val () = buf_free(shown)
        val () = target_act := ~1
    in
        ts
    end else if ieq(rlen, 0) then let
        val () = buf_free(shown)
    in
        wiki_open_existing(pf | ts, idx, anchor, alen, target_act)
    end else
        wiki_open_in_place(pf | s, ts, idx, anchor, shown, alen, target_act)

fun app_wiki_open_in_place(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    idx: int,
    target_act: &int >> _
): Tabs = let
    var anchor = buf_make(APP_WIKI_OPEN_ANCHOR_INITIAL_BYTES)
    var shown = buf_make(APP_WIKI_OPEN_SHOWN_INITIAL_BYTES)
    val rlen = tabs_wiki_prep(pf | ts, idx, s.vault, anchor, shown)
    val alen = buf_len(anchor)
    val ts_out = app_wiki_dispatch_in_place(pf | s, ts, idx, rlen, alen, anchor, shown, target_act)
    val () = buf_free(anchor)
in
    ts_out
end

fun app_embedded_dispatch_in_place(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    index: int,
    kind: EmbedNavigationKind,
    path: Buf,
    anchor: &Buf >> _,
    target: &int >> _
): Tabs = let
    val length = buf_len(anchor)
in
    case+ kind of
    | EmbedNavigationNone() => let
            val () = buf_free(path)
        in
            app_wiki_open_in_place(pf | s, ts, index, target)
        end
    | EmbedNavigationFile() => wiki_open_in_place(pf | s, ts, index, anchor, path, length, target)
    | EmbedNavigationExternal() => let
            val () = ingress_open_url(pf | buf_cstr(path))
            val () = buf_free(path)
            val () = target := ~1
        in
            ts
        end
end

fun app_embedded_nav_in_place(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    index: int,
    target: &int >> _
): Tabs = let
    var anchor: Buf = buf_make(0)
    var path: Buf = buf_make(0)
    val kind = render_embed_navigation(pf | s.cache, s.vault, path, anchor)
    val result = app_embedded_dispatch_in_place(pf | s, ts, index, kind, path, anchor, target)
    val () = buf_free(anchor)
in
    result
end

fun wiki_open_file(
    pf: !Ingress | ts: Tabs,
    anchor: &Buf >> _,
    shown: Buf,
    alen: int,
    target_act: &int >> _,
    kept: &ClosedDocs >> _
): Tabs = let
    val existing = tabs_find_path(ts, shown)
in
    if ige(existing, 0) then let
        val () = buf_free(shown)
    in
        wiki_open_existing(pf | ts, existing, anchor, alen, target_act)
    end else
        wiki_open_new(pf | ts, anchor, shown, alen, target_act, kept)
end

fun app_wiki_dispatch(
    pf: !Ingress | ts: Tabs,
    idx: int,
    rlen: int,
    alen: int,
    anchor: &Buf >> _,
    shown: Buf,
    target_act: &int >> _,
    kept: &ClosedDocs >> _
): Tabs =
    if rlen < 0 then let
        val () = buf_free(shown)
        val () = target_act := ~1
    in
        ts
    end else if ieq(rlen, 0) then let
        val () = buf_free(shown)
    in
        wiki_open_existing(pf | ts, idx, anchor, alen, target_act)
    end else
        wiki_open_file(pf | ts, anchor, shown, alen, target_act, kept)

fun app_wiki_open(
    pf: !Ingress | ts: Tabs,
    idx: int,
    vault: !Buf,
    target_act: &int >> _,
    kept: &ClosedDocs >> _
): Tabs = let
    var anchor = buf_make(APP_WIKI_OPEN_ANCHOR_INITIAL_BYTES)
    var shown = buf_make(APP_WIKI_OPEN_SHOWN_INITIAL_BYTES)
    val rlen = tabs_wiki_prep(pf | ts, idx, vault, anchor, shown)
    val alen = buf_len(anchor)
    val ts_out = app_wiki_dispatch(pf | ts, idx, rlen, alen, anchor, shown, target_act, kept)
    val () = buf_free(anchor)
in
    ts_out
end

fun wiki_open(pf: !Ingress | ts: Tabs, idx: int, vault: !Buf, kept: &ClosedDocs >> _): Tabs = let
    var dummy: int = 0
in
    app_wiki_open(pf | ts, idx, vault, dummy, kept)
end

fun app_embedded_navigation(
    pf: !Ingress | ts: Tabs,
    index: int,
    vault: !Buf,
    cache: &Cache >> _,
    target: &int >> _,
    kept: &ClosedDocs >> _
): Tabs = let
    var anchor: Buf = buf_make(0)
    var path: Buf = buf_make(0)
    val kind = render_embed_navigation(pf | cache, vault, path, anchor)
    val result = app_embedded_dispatch(pf | ts, index, vault, kind, path, anchor, target, kept)
    val () = buf_free(anchor)
in
    result
end
and app_embedded_dispatch(
    pf: !Ingress | ts: Tabs,
    index: int,
    vault: !Buf,
    kind: EmbedNavigationKind,
    path: Buf,
    anchor: &Buf >> _,
    target: &int >> _,
    kept: &ClosedDocs >> _
): Tabs = let
    val length = buf_len(anchor)
in
    case+ kind of
    | EmbedNavigationNone() => let
            val () = buf_free(path)
        in
            app_wiki_open(pf | ts, index, vault, target, kept)
        end
    | EmbedNavigationFile() => wiki_open_file(pf | ts, anchor, path, length, target, kept)
    | EmbedNavigationExternal() => let
            val () = ingress_open_url(pf | buf_cstr(path))
            val () = buf_free(path)
            val () = target := ~1
        in
            ts
        end
end

fun close_active_tab(pf: !Ingress | ts: Tabs, idx: int, kept: &ClosedDocs >> _): Tabs = let
    val ts2 = app_tabs_drop_kept(pf | ts, idx, kept)
in
    if ieq(tabs_len(ts2), 0) then let
        var d: Doc = doc_open()
        var p = buf_make(CLOSE_ACTIVE_TAB_BUFFER_INITIAL_BYTES)
        var t = buf_make(CLOSE_ACTIVE_TAB_BUFFER_ALTERNATE_INITIAL_BYTES)
        val () = buffer_append_string(t, "Yeni Not")
    in
        app_tabs_put(tabs_add(ts2, d, p, t))
    end else
        ts2
end

fun new_empty_tab(ts: Tabs): Tabs = let
    var d: Doc = doc_open()
    var p = buf_make(NEW_EMPTY_TAB_BUFFER_INITIAL_BYTES)
    var t = buf_make(NEW_EMPTY_TAB_BUFFER_ALTERNATE_INITIAL_BYTES)
    val () = buffer_append_string(t, "Yeni Not")
in
    app_tabs_put(tabs_add(ts, d, p, t))
end

fun key_code_mapped(s: &App_record >> _, k: !KeyPress, act: Toggle): Cmd =
    keymap_resolve(
        s.keymap,
        s.chord_active,
        s.chord_mods,
        s.chord_key,
        keymap_event_mods(key_press_mods(k)),
        key_press_key(k),
        act
    )

fun is_modifying_cmd(cmd: Cmd): bool =
    is_cmd(cmd, CMD_BACKSPACE)
        orelse is_cmd(cmd, CMD_DELETE)
        orelse is_cmd(cmd, CMD_DELETE_SELECTION)
        orelse is_cmd(cmd, CMD_UNDO)
        orelse is_cmd(cmd, CMD_REDO)
        orelse is_cmd(cmd, CMD_KILL_LINE)
        orelse is_cmd(cmd, CMD_WRAP_BOLD)
        orelse is_cmd(cmd, CMD_WRAP_ITALIC)
        orelse is_cmd(cmd, CMD_WRAP_WIKILINK)
        orelse is_cmd(cmd, CMD_INDENT)
        orelse is_cmd(cmd, CMD_DELETE_WORD_LEFT)
        orelse is_cmd(cmd, CMD_DELETE_WORD_RIGHT)

(* A key's effects start empty; the transition records what the shell must do (app_key). *)
fun key_effects_none(): KeyEffects =
    @{own_selection = Off, request_paste = Off, vertical = CMD_NONE, vertical_tab = 0}

(* The clip buffer was filled: this program takes CLIPBOARD and PRIMARY (app_event). *)
fun key_effects_own(fx: &KeyEffects >> _): void = fx.own_selection := On

(* A paste waits: the CLIPBOARD text is asked for (app_event); it arrives as EvPaste. *)
fun key_effects_paste(fx: &KeyEffects >> _): void = fx.request_paste := On

fun apply_key_copy(ts: Tabs, idx: int, clip: &Buf >> _, fx: &KeyEffects >> _): Tabs = let
    val () = tabs_copy(ts, tab_ix(idx), clip)
    val () = key_effects_own(fx)
in
    ts
end

fun apply_key_cut(
    pf: !Ingress | ts: Tabs,
    idx: int,
    clip: &Buf >> _,
    fx: &KeyEffects >> _
): Tabs = let
    val ts1 = apply_key_copy(ts, idx, clip, fx)
    val ts2 = tabs_cmd(ts1, tab_ix(idx), CMD_DELETE_SELECTION)
    val () = app_tabs_sync(pf | ts2, idx)
in
    ts2
end

fun apply_key_paste(ts: Tabs, paste: &Toggle >> _, fx: &KeyEffects >> _): Tabs = let
    val () = paste := On
    val () = key_effects_paste(fx)
in
    ts
end

fun put_newline_byte(scratch: &Buf >> _): void = let
    val () = buf_index_var(scratch)
    val () = bufn_reserve(scratch, 1)
    val () = bufn_set(scratch, 0, 10)
in
    buf_unindex_var(scratch)
end

fun apply_key_newline(pf: !Ingress | ts: Tabs, idx: int, scratch: &Buf >> _): Tabs = let
    val () = put_newline_byte(scratch)
    val ts2 = tabs_ins_buf(ts, tab_ix(idx), scratch, 1)
    val () = app_tabs_sync(pf | ts2, idx)
in
    ts2
end

fun apply_key_command(pf: !Ingress | ts: Tabs, idx: int, cmd: Cmd): Tabs = let
    val ts2 = tabs_cmd(ts, tab_ix(idx), cmd)
    val () =
        if is_modifying_cmd(cmd) then
            app_tabs_sync(pf | ts2, idx)
        else
            ()
in
    ts2
end

(* Ctrl+S writes every changed note at once; untitled tabs with text, and the one being
   edited, are named first. *)
fun apply_key_save(pf: !Ingress | ts: Tabs, idx: int, vault: !Buf): Tabs = let
    val () = app_name_all_untitled(pf | ts, vault)
    val () = app_name_untitled(pf | ts, idx, vault, true)
in
    app_tabs_ensure_paths(pf | ts, vault)
end

fun is_page_cmd(cmd: Cmd): bool =
    is_cmd(cmd, CMD_PAGE_UP)
        orelse is_cmd(cmd, CMD_PAGE_DOWN)
        orelse is_cmd(cmd, CMD_SELECT_PAGE_UP)
        orelse is_cmd(cmd, CMD_SELECT_PAGE_DOWN)

fun put_spaces{k:nat} .<k>. (left: int(k), b: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = buf_push(b, 32)
    in
        put_spaces(left - 1, b)
    end

(* Tab inserts as many spaces as the settings choose. *)
fun apply_key_indent(pf: !Ingress | ts: Tabs, idx: int, run: RunPrefs): Tabs = let
    var spaces: Buf = buf_make(8)
    val () = put_spaces(run.indent, spaces)
    val n = buf_len(spaces)
    val ts2 = tabs_ins_buf(ts, tab_ix(idx), spaces, n)
    val () = buf_free(spaces)
    val () = app_tabs_sync(pf | ts2, idx)
in
    ts2
end

fun apply_key(
    pf: !Ingress | ts: Tabs,
    idx: int,
    cmd: Cmd,
    vault: !Buf,
    clip: &Buf >> _,
    scratch: &Buf >> _,
    fx: &KeyEffects >> _,
    paste: &Toggle >> _,
    run: RunPrefs
): Tabs =
    if is_cmd(cmd, CMD_SAVE) then
        apply_key_save(pf | ts, idx, vault)
    else if is_cmd(cmd, CMD_INDENT) then
        apply_key_indent(pf | ts, idx, run)
    else if is_page_cmd(cmd) then
        tabs_page(ts, tab_ix(idx), cmd, run.page_lines)
    else if is_cmd(cmd, CMD_COPY) then
        apply_key_copy(ts, idx, clip, fx)
    else if is_cmd(cmd, CMD_CUT) then
        apply_key_cut(pf | ts, idx, clip, fx)
    else if is_cmd(cmd, CMD_PASTE) then
        apply_key_paste(ts, paste, fx)
    else if is_cmd(cmd, CMD_NEWLINE) then
        apply_key_newline(pf | ts, idx, scratch)
    else if is_cmd(cmd, CMD_ESCAPE) then
        tabs_cmd(ts, tab_ix(idx), CMD_COLLAPSE_SELECTION)
    else if not(is_cmd(cmd, CMD_NONE)) then
        apply_key_command(pf | ts, idx, cmd)
    else
        ts

(* Text input inserts the typed bytes (ingress filtered them), unless ctrl is held. *)
fun key_dispatch{n:nat}(
    pf: !Ingress | ts: Tabs,
    idx: int,
    cmd: Cmd,
    vault: !Buf,
    clip: &Buf >> _,
    scratch: &Buf >> _,
    fx: &KeyEffects >> _,
    paste: &Toggle >> _,
    ctrl: Toggle,
    text: !BufN(n),
    run: RunPrefs
): Tabs =
    if is_cmd(cmd, CMD_TEXT_INPUT) then (
        case+ ctrl of
        | On() => ts
        | Off() =>
            if igt(bufn_len(text), 0) then let
                val ts2 = tabs_ins_bytes(ts, tab_ix(idx), text)
                val () = app_tabs_sync(pf | ts2, idx)
            in
                ts2
            end else
                ts
    ) else
        apply_key(pf | ts, idx, cmd, vault, clip, scratch, fx, paste, run)

fun row_if(tree: !Buf, meta: &Buf >> _, sel: int, cur: &Buf >> _, go: Toggle): void =
    if is_on(go) then
        row_path(tree, meta, tab_ix(sel), cur)
    else
        buffer_preserve(cur)

fun fill_dir_cwd(pf: !Ingress | dir: &Buf >> _): void =
    case+ ingress_cwd(pf | ) of
    | ~Some_vt(cwd) => let
            val () = buffer_append_string(dir, buf_cstr(cwd))
        in
            buf_free(cwd)
        end
    | ~None_vt() => let
            val () = buffer_preserve(dir)
        in
            println!("event=fill_dir_cwd status=failed reason=cwd_unavailable")
        end

fun fill_dir_from_dirname(dir: &Buf >> _, cur: !Buf, vault: !Buf): void = let
    val () = dirname_of(cur, dir)
    val () =
        if ieq(buf_len(dir), 0) andalso igt(buf_len(vault), 0) then
            buffer_append_range_of(dir, vault, 0, buf_len(vault))
        else
            ()
in
end
