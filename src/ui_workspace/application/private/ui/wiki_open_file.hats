fun tabs_idx_path_eq(ts: !Tabs, idx: TabIx, target: !Buf): bool = let
    var cp = buf_make(256)
    val () = tabs_get_path(ts, idx, cp)
    val same = cstr_same(buffer_c_string(cp), buffer_c_string(target))
    val () = buf_free(cp)
in
    same
end

(* The place tab target was left at (old_p, its scroll and caret) goes behind the note it shows now. *)
fun app_push_tab_hist(
    s: &App_record >> _,
    ts: !Tabs,
    target: TabIx,
    old_p: !Buf,
    old_sc: DocY,
    old_c: Nat
): void =
    if tabs_idx_path_eq(ts, target, old_p) then
        ()
    else let
        var new_p: Buf = buf_make(256)
        val () = tabs_get_path(ts, target, new_p)
        val () =
            if buf_len(new_p) > 0 then let
                val hl = app_take_tab_hists(s)
            in
                app_put_tab_hists(s, tab_hist_push(hl, target, old_p, old_sc, old_c, new_p, 0LL, 0))
            end else
                ()
    in
        buf_free(new_p)
    end

(* The note at path opened in tab idx (a new tab when idx names none). The tab's own note is saved
   first, and its history moves only once the other note is there. *)
fun app_open_replacing(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    idx: TabIx,
    path: Buf
): TabPlaced =
    if app_tab_leave(pf | s.notice, ts, idx, s.vault) then let
        val () = app_sync_tab_hists(s, ts)
        var old_p: Buf = buf_make(256)
        val () = tabs_get_path(ts, idx, old_p)
        val old_sc = tabs_get_scroll(ts, idx)
        val old_c = tabs_caret(ts, idx)
        val placed = app_open_note_at(pf | s.notice, ts, idx, path)
        val () = (
            case+ placed of
            | TabShown(ts2) => app_push_tab_hist(s, ts2, idx, old_p, old_sc, old_c)
            | TabKept(_) => ()
        ): void
        val () = buf_free(old_p)
    in
        placed
    end else let
        val () = buf_free(path)
    in
        TabKept(ts)
    end

fun wiki_open_in_place(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    idx: TabIx,
    anchor: &Buf >> _,
    shown: Buf,
    alen: Nat,
    target_act: &TabIx >> _
): Tabs =
    if tabs_idx_path_eq(ts, idx, shown) then let
        val () = buf_free(shown)
    in
        wiki_open_existing(pf | ts, idx, anchor, alen, target_act)
    end else
        case+ app_open_replacing(pf | s, ts, idx, shown) of
        | ~TabShown(ts2) => let
                val ts3 = tabs_jump_anchor_if(pf | ts2, idx, anchor, alen)
                val () = target_act := idx
            in
                ts3
            end
        | ~TabKept(ts2) => let
                val () = target_act := ~1
            in
                ts2
            end

fun app_wiki_dispatch_in_place(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    idx: TabIx,
    to: WikiTarget,
    alen: Nat,
    anchor: &Buf >> _,
    shown: Buf,
    target_act: &TabIx >> _
): Tabs =
    case+ to of
    | WikiNowhere() => let
            val () = buf_free(shown)
            val () = target_act := ~1
        in
            ts
        end
    | WikiUntold() => let
            val () = notice_link_untold(s.notice, shown)
            val () = buf_free(shown)
            val () = target_act := ~1
        in
            ts
        end
    | WikiHere() => let
            val () = buf_free(shown)
        in
            wiki_open_existing(pf | ts, idx, anchor, alen, target_act)
        end
    | WikiNote() => wiki_open_in_place(pf | s, ts, idx, anchor, shown, alen, target_act)

fun app_wiki_open_in_place(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    idx: TabIx,
    target_act: &TabIx >> _
): Tabs = let
    var anchor = buf_make(APP_WIKI_OPEN_ANCHOR_INITIAL_BYTES)
    var shown = buf_make(APP_WIKI_OPEN_SHOWN_INITIAL_BYTES)
    val to = tabs_wiki_prep(pf | ts, idx, s.vault, anchor, shown)
    val alen = buf_len(anchor)
    val ts_out = app_wiki_dispatch_in_place(pf | s, ts, idx, to, alen, anchor, shown, target_act)
    val () = buf_free(anchor)
in
    ts_out
end

fun app_embedded_dispatch_in_place(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    index: TabIx,
    kind: EmbedNavigationKind,
    path: Buf,
    anchor: &Buf >> _,
    target: &TabIx >> _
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
    | EmbedNavigationUntold() => let
            val () = notice_link_untold(s.notice, path)
            val () = buf_free(path)
            val () = target := ~1
        in
            ts
        end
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
    index: TabIx,
    target: &TabIx >> _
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
    alen: Nat,
    target_act: &TabIx >> _,
    kept: &ClosedDocs >> _
): Tabs = let
    val existing = tabs_find_path(ts, shown)
in
    if existing >= 0 then let
        val () = buf_free(shown)
    in
        wiki_open_existing(pf | ts, existing, anchor, alen, target_act)
    end else
        wiki_open_new(pf | ts, anchor, shown, alen, target_act, kept)
end

fun app_wiki_dispatch(
    pf: !Ingress | notice: &Buf >> _,
    ts: Tabs,
    idx: TabIx,
    to: WikiTarget,
    alen: Nat,
    anchor: &Buf >> _,
    shown: Buf,
    target_act: &TabIx >> _,
    kept: &ClosedDocs >> _
): Tabs =
    case+ to of
    | WikiNowhere() => let
            val () = buf_free(shown)
            val () = target_act := ~1
        in
            ts
        end
    | WikiUntold() => let
            val () = notice_link_untold(notice, shown)
            val () = buf_free(shown)
            val () = target_act := ~1
        in
            ts
        end
    | WikiHere() => let
            val () = buf_free(shown)
        in
            wiki_open_existing(pf | ts, idx, anchor, alen, target_act)
        end
    | WikiNote() => wiki_open_file(pf | ts, anchor, shown, alen, target_act, kept)

(* A link whose note a cut search did not find opens nothing; the notice line says so. *)
fun app_wiki_open(
    pf: !Ingress | notice: &Buf >> _,
    ts: Tabs,
    idx: TabIx,
    vault: !Buf,
    target_act: &TabIx >> _,
    kept: &ClosedDocs >> _
): Tabs = let
    var anchor = buf_make(APP_WIKI_OPEN_ANCHOR_INITIAL_BYTES)
    var shown = buf_make(APP_WIKI_OPEN_SHOWN_INITIAL_BYTES)
    val to = tabs_wiki_prep(pf | ts, idx, vault, anchor, shown)
    val alen = buf_len(anchor)
    val ts_out = app_wiki_dispatch(pf | notice, ts, idx, to, alen, anchor, shown, target_act, kept)
    val () = buf_free(anchor)
in
    ts_out
end

fun wiki_open(pf: !Ingress | ts: Tabs, idx: TabIx, vault: !Buf, kept: &ClosedDocs >> _): Tabs = let
    var dummy: TabIx = 0
    var notice = buf_make(0)
    val opened = app_wiki_open(pf | notice, ts, idx, vault, dummy, kept)
    val () = buf_free(notice)
in
    opened
end

fun app_embedded_navigation(
    pf: !Ingress | notice: &Buf >> _,
    ts: Tabs,
    index: TabIx,
    vault: !Buf,
    cache: &Cache >> _,
    target: &TabIx >> _,
    kept: &ClosedDocs >> _
): Tabs = let
    var anchor: Buf = buf_make(0)
    var path: Buf = buf_make(0)
    val kind = render_embed_navigation(pf | cache, vault, path, anchor)
    val result =
        app_embedded_dispatch(pf | notice, ts, index, vault, kind, path, anchor, target, kept)
    val () = buf_free(anchor)
in
    result
end
and app_embedded_dispatch(
    pf: !Ingress | notice: &Buf >> _,
    ts: Tabs,
    index: TabIx,
    vault: !Buf,
    kind: EmbedNavigationKind,
    path: Buf,
    anchor: &Buf >> _,
    target: &TabIx >> _,
    kept: &ClosedDocs >> _
): Tabs = let
    val length = buf_len(anchor)
in
    case+ kind of
    | EmbedNavigationNone() => let
            val () = buf_free(path)
        in
            app_wiki_open(pf | notice, ts, index, vault, target, kept)
        end
    | EmbedNavigationFile() => wiki_open_file(pf | ts, anchor, path, length, target, kept)
    | EmbedNavigationUntold() => let
            val () = notice_link_untold(notice, path)
            val () = buf_free(path)
            val () = target := ~1
        in
            ts
        end
    | EmbedNavigationExternal() => let
            val () = ingress_open_url(pf | buf_cstr(path))
            val () = buf_free(path)
            val () = target := ~1
        in
            ts
        end
end

fun close_active_tab(pf: !Ingress | ts: Tabs, idx: TabIx, kept: &ClosedDocs >> _): Tabs = let
    val ts2 = app_tabs_drop_kept(pf | ts, idx, kept)
in
    if tabs_len(ts2) = 0 then let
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

fun apply_key_copy(ts: Tabs, idx: TabIx, clip: &Buf >> _, fx: &KeyEffects >> _): Tabs = let
    val () = tabs_copy(ts, idx, clip)
    val () = key_effects_own(fx)
in
    ts
end

fun apply_key_cut(
    pf: !Ingress | ts: Tabs,
    idx: TabIx,
    clip: &Buf >> _,
    fx: &KeyEffects >> _
): Tabs = let
    val ts1 = apply_key_copy(ts, idx, clip, fx)
    val ts2 = tabs_cmd(ts1, idx, CMD_DELETE_SELECTION)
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

fun apply_key_newline(pf: !Ingress | ts: Tabs, idx: TabIx, scratch: &Buf >> _): Tabs = let
    val () = buf_index_var(scratch)
    val () = bufn_reserve(scratch, 1)
    val () = bufn_set(scratch, 0, 10)
    val ts2 = tabs_ins_buf(ts, idx, scratch, 1)
    val () = buf_unindex_var(scratch)
    val () = app_tabs_sync(pf | ts2, idx)
in
    ts2
end

fun apply_key_command(pf: !Ingress | ts: Tabs, idx: TabIx, cmd: Cmd): Tabs = let
    val ts2 = tabs_cmd(ts, idx, cmd)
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
fun apply_key_save(pf: !Ingress | ts: Tabs, idx: TabIx, vault: !Buf): Tabs = let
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
fun apply_key_indent(pf: !Ingress | ts: Tabs, idx: TabIx, run: RunPrefs): Tabs = let
    var spaces: Buf = buf_make(8)
    val () = put_spaces(run.indent, spaces)
    val () = buf_index_var(spaces)
    val ts2 = tabs_ins_bytes(ts, idx, spaces)
    val () = buf_unindex_var(spaces)
    val () = buf_free(spaces)
    val () = app_tabs_sync(pf | ts2, idx)
in
    ts2
end

fun apply_key(
    pf: !Ingress | ts: Tabs,
    idx: TabIx,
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
        tabs_page(ts, idx, cmd, run.page_lines)
    else if is_cmd(cmd, CMD_COPY) then
        apply_key_copy(ts, idx, clip, fx)
    else if is_cmd(cmd, CMD_CUT) then
        apply_key_cut(pf | ts, idx, clip, fx)
    else if is_cmd(cmd, CMD_PASTE) then
        apply_key_paste(ts, paste, fx)
    else if is_cmd(cmd, CMD_NEWLINE) then
        apply_key_newline(pf | ts, idx, scratch)
    else if is_cmd(cmd, CMD_ESCAPE) then
        tabs_cmd(ts, idx, CMD_COLLAPSE_SELECTION)
    else if not(is_cmd(cmd, CMD_NONE)) then
        apply_key_command(pf | ts, idx, cmd)
    else
        ts

(* Text input inserts the typed bytes (ingress filtered them), unless ctrl is held. *)
fun key_dispatch{n:nat}(
    pf: !Ingress | ts: Tabs,
    idx: TabIx,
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
            if bufn_len(text) > 0 then let
                val ts2 = tabs_ins_bytes(ts, idx, text)
                val () = app_tabs_sync(pf | ts2, idx)
            in
                ts2
            end else
                ts
    ) else
        apply_key(pf | ts, idx, cmd, vault, clip, scratch, fx, paste, run)

fun row_if(tree: !Buf, meta: &Buf >> _, sel: TreeSource, cur: &Buf >> _, go: Toggle): void =
    if is_on(go) then
        row_path(tree, meta, sel, cur)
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
        if buf_len(dir) = 0 andalso buf_len(vault) > 0 then
            buffer_append_range_of(dir, vault, 0, buf_len(vault))
        else
            ()
in
end
