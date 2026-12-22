(* In place: clears tab idx; the tabs before it are touched. *)
fun clear_node_walk{n,i:nat} .<n>. (ts: &TabList(n) >> TabList(n), idx: int(i)): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, sc, rest) =>
        if idx = 0 then let
            val () = clear_doc(doc)
            prval () = fold@(ts)
        in
            ()
        end else let
            val () = doc_touch(doc)
            val () = clear_node_walk(rest, arith_sub(idx, 1))
            prval () = fold@(ts)
        in
            ()
        end

fun clear_node(ts: Tabs, idx: int): Tabs = let
    val i = tab_ix(idx)
in
    if i < 0 then
        ts
    else let
        var cells = ts
        val () = clear_node_walk(cells, i)
    in
        cells
    end
end

fun clear_go(ts: Tabs, idx: int, go: Toggle): Tabs = if is_on(go) then clear_node(ts, idx) else ts

(* How far a fold toggle reaches: the node alone, or the node and every node below it. *)
datatype ToggleDepth =
    | ToggleShallow
    | ToggleDeep

fun toggle_go(ts: Tabs, idx: int, ni: int, depth: ToggleDepth, go: Toggle): Tabs =
    if is_on(go) then (
        case+ depth of
        | ToggleDeep() => tabs_toggle_deep(ts, tab_ix(idx), tab_ix(ni))
        | ToggleShallow() => tabs_toggle(ts, tab_ix(idx), tab_ix(ni))
    ) else
        ts

fun toggle_task_go(pf: !Ingress | ts: Tabs, idx: int, ni: int, go: Toggle): Tabs =
    if is_on(go) then let
        val ts2 = tabs_toggle_task(ts, tab_ix(idx), tab_ix(ni))
        val () = app_tabs_sync(pf | ts2, idx)
    in
        ts2
    end else
        ts

(* The last word of row srow's jump record lies inside the nwords words of the table (64 bits: the
   row may be any int). *)
fun jump_row_inside(srow: int, nwords: int): bool =
    llint_add(llint_mul(llint_of_any_int(srow), llint_of_int(SEARCH_JUMP_WORDS)), 2LL)
        < llint_of_any_int(nwords)

fun open_hit_jump(s: &App_record >> _, srow: int): void = let
    val nwords = arith_ndiv(buf_len(s.hjump), WORD32_BYTES)
in
    if jump_row_inside(srow, nwords) then (
        case+ meta_triple(s.hjump, tab_ix(srow)) of
        | ~Some_vt(j) => let
                val () = s.jump_fid := (
                    if ieq(SEARCH_JUMP_FILE, 0) then
                        j.0
                    else if ieq(SEARCH_JUMP_FILE, 1) then
                        j.1
                    else
                        j.2
                )
                val () = s.jump_line := (
                    if ieq(SEARCH_JUMP_LINE, 0) then
                        j.0
                    else if ieq(SEARCH_JUMP_LINE, 1) then
                        j.1
                    else
                        j.2
                )
                val () = s.jump_col := (
                    if ieq(SEARCH_JUMP_COLUMN, 0) then
                        j.0
                    else if ieq(SEARCH_JUMP_COLUMN, 1) then
                        j.1
                    else
                        j.2
                )
            in
            end
        | ~None_vt() => let
                val () = s.jump_fid := ~1
                val () = s.jump_line := 0
                val () = s.jump_col := 0
            in
            end
    ) else let
        val () = s.jump_fid := ~1
        val () = s.jump_line := 0
        val () = s.jump_col := 0
    in
    end
end

fun open_hit_file(
    pf: !Ingress | ts: Tabs,
    path: !Buf,
    act: &int >> _,
    kept: &ClosedDocs >> _
): Tabs = let
    val existing = tabs_find_path(ts, path)
in
    if ige(existing, 0) then
        (act := existing; ts)
    else let
        val res = app_tabs_open_kept(pf | ts, buffer_clone(path), kept)
        val () = act := arith_sub(tabs_len(res), 1)
    in
        res
    end
end

fun open_hit_target(
    pf: !Ingress | ts: Tabs,
    path: !Buf,
    scope: int,
    active: &int >> _,
    kept: &ClosedDocs >> _
): Tabs =
    if ieq(scope, SEARCH_SCOPE_DOCUMENT) then
        ts
    else
        open_hit_file(pf | ts, path, active, kept)

fun open_hit(pf: !Ingress | s: &App_record >> _, ts: Tabs, srow: Int, go: Toggle): Tabs =
    if is_on(go) then let
        var hitfile: Buf = buf_make(OPEN_HIT_HITFILE_INITIAL_BYTES)
        val found = find_hit_file(s.hmeta, s.hits, srow, hitfile)
        val ts2 = (
            if found then
                open_hit_target(pf | ts, hitfile, s.scope, s.active, s.closed)
            else
                ts
        ): Tabs
        val () =
            if ieq(s.scope, SEARCH_SCOPE_VAULT) then
                s.focus := Off
            else
                ()
        val () = buf_free(hitfile)
        val () = open_hit_jump(s, srow)
        val () = s.selected_search_row := srow
    in
        ts2
    end else
        ts

fun apply_tab_cmd(pf: !Ingress | ts: Tabs, cmd: Cmd, idx: int, kept: &ClosedDocs >> _): Tabs =
    if is_cmd(cmd, CMD_CLOSE_TAB) then
        close_active_tab(pf | ts, idx, kept)
    else if is_cmd(cmd, CMD_NEW_TAB) then
        new_empty_tab(ts)
    else
        ts

(* What a line editor's key asks of the clipboard: after a copy or a cut this program owns
   the selection (the clip buffer answers other clients); a paste asks for the clipboard text,
   which line_paste_arrived inserts. *)
fun line_edit_clipboard(s: &App_record >> _, fx: &KeyEffects >> _, result: EditResult): void =
    if is_edit_clip_filled(result) then
        key_effects_own(fx)
    else if is_edit_paste(result) then (
        s.line_paste := On;
        s.paste := Off;
        key_effects_paste(fx)
    ) else
        ()

fun handle_vault_select_key{n:nat}(
    pf: !Ingress | s: &App_record >> _,
    fx: &KeyEffects >> _,
    k: !KeyPress,
    text: !BufN(n)
): void = let
    val vr = edit_line(s.promptb, s.line_sel, s.clip, s.keymap, ArrowsByText, k, text)
    val () = line_edit_clipboard(s, fx, vr)
in
    if is_edit_submit(vr) andalso igt(buf_len(s.promptb), 0) then let
        val target = buffer_c_string(s.promptb)
        val () = ensure_dir_report(pf | target)
        val () = switch_to_vault(pf | s, target)
    in
    end else if is_edit_cancel(vr) andalso igt(buf_len(s.vault), 0) then
        s.vault_select := Off
    else
        ()
end

fun prompt_fill_paths(pf: !Ingress | s: &App_record, dir: &Buf >> _, cur: &Buf >> _): void = let
    val sel_valid = ige(s.sel, 0) andalso ilt(s.sel, s.tn)
    val () = row_if(s.tree, s.tmeta, s.sel, cur, toggle_of(sel_valid))
    val use_dir = sel_valid andalso is_dir_mark(meta_dir(s.tmeta, tab_ix(s.sel)), DirYes)
    val () = fill_dir(pf | dir, cur, s.vault, toggle_of(use_dir), if sel_valid then s.sel else ~1)
in
end

(* The tab showing a new note: the one already open for it, else a new tab in the focused
   pane; the editor takes the keyboard. *)
fun focus_note_tab(s: &App_record >> _, ts: !Tabs, act: int): void = let
    val pane =
        if is_on(s.split) andalso is_on(s.focus) then
            1
        else
            0
    val () = app_sync_tab_hists(s, ts)
    val () = sync_tab_pane(s.tab_pane, tabs_len(ts))
    val () = tab_pane_put(s.tab_pane, act, pane)
in
    if ieq(pane, 1) then (
        s.righti := act;
        s.cursor_pane := 1;
        s.editor_focused := On
    ) else (
        s.active := act;
        s.cursor_pane := 0;
        s.editor_focused := On
    )
end

fun show_created_note(pf: !Ingress | s: &App_record >> _, path: !Buf): void = let
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val existing = tabs_find_path(ts0, path)
    val count = tabs_len(ts0)
    val ts1 = (
        if ige(existing, 0) then
            ts0
        else
            app_open_note(pf | s.notice, ts0, buffer_clone(path))
    ): Tabs
    val grown = igt(tabs_len(ts1), count)
    val () =
        if ige(existing, 0) then
            focus_note_tab(s, ts1, existing)
        else if grown then
            focus_note_tab(s, ts1, arith_sub(tabs_len(ts1), 1))
        else
            ()
    val ph = s.tabs
    val () = s.tabs := ts1
in
    tabs_free(ph)
end

fun prompt_reset(s: &App_record >> _): void = let
    val () = s.prompt := PromptNone
    val () = app_fsm_step(s, ActDismissPrompt())
    val () = buffer_clear(s.promptb)
in
    line_selection_reset(s)
end

fun trim_ws_l{n:nat}(b: !Buf, n: int(n)): [r:nat | r <= n] int(r) = let
    val r = buf_skip_either(b, 0, n, 32, 9)
in
    if r >= 0 then r else n
end

fun trim_ws_r{s,n:nat | s <= n; n <= SZ_MAX}(
    b: !Buf,
    st: int(s),
    n: int(n)
): [r:int | s <= r; r <= n] int(r) = let
    val r = buf_rskip_either(b, st, n, 32, 9)
in
    if r >= 0 then arith_add(r, 1) else st
end

fun trim_buf_ws(b: &Buf >> _): void = let
    val n = buf_len(b)
    val st = trim_ws_l(b, n)
    val en = trim_ws_r(b, st, n)
in
    if ieq(st, 0) andalso ieq(en, n) then
        ()
    else if ige(st, en) then
        buffer_clear(b)
    else let
        var tmp = buf_make(max(16, arith_sub(en, st)))
        val () = buffer_append_range_of(tmp, b, st, en)
        val () = buffer_clear(b)
        val () = buffer_append_all(b, tmp)
    in
        buf_free(tmp)
    end
end

(* The open tabs and their histories follow a rename of cur to newp. *)
fun apply_rename_tabs(s: &App_record >> _, cur: !Buf, newp: !Buf): void = let
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    val ts1 = tabs_rename_prefix(ts0, cur, newp)
    val ph = s.tabs
    val () = s.tabs := ts1
    val () = tabs_free(ph)
in
    app_rename_tab_hists(s, cur, newp)
end

(* true when cur was renamed to newp. *)
fun submit_rename_inline(
    pf: !Ingress | s: &App_record >> _,
    cur: !Buf,
    newp: &Buf >> Buf
): bool = let
    val () = app_save_unsaved(pf | s.tabs)
    val ok = app_do_rename_resolved(pf | cur, s.promptb, newp)
    val () = if ok then apply_rename_tabs(s, cur, newp) else ()
in
    ok
end

fun submit_new_note(pf: !Ingress | s: &App_record >> _, dir: !Buf, made: &Buf >> Buf): bool = let
    val ok = app_do_create(pf | dir, s.promptb, false, made)
    val () = if ok then show_created_note(pf | s, made) else ()
in
    ok
end

(* Runs the prompt; true when made now names the entry to show in the tree. *)
fun dispatch_prompt_action(
    pf: !Ingress | s: &App_record >> _,
    prompt_kind: PromptKind,
    dir: !Buf,
    cur: !Buf,
    made: &Buf >> Buf
): bool =
    if is_prompt_rename(prompt_kind) then
        submit_rename_inline(pf | s, cur, made)
    else if is_prompt_newfile(prompt_kind) then
        submit_new_note(pf | s, dir, made)
    else if is_prompt_newfolder(prompt_kind) then
        app_do_create(pf | dir, s.promptb, true, made)
    else let
        val () = buffer_preserve(made)
    in
        false
    end

(* The new or renamed entry is selected and flashed, its folders opened. *)
fun reveal_path_in_tree(pf: !Ingress | s: &App_record >> _, path: !Buf): void = let
    val root = buf_len(s.vault)
    val len = buf_len(path)
    val inside =
        igt(root, 0)
            andalso igt(len, arith_add(root, 1))
            andalso buf_range_eq(path, 0, s.vault, 0, root)
            andalso buf_byte_is(path, root, CHAR_SLASH)
in
    if inside andalso is_side_files(s.side) then let
        var rel = buf_make(256)
        val () = buffer_append_range_of(rel, path, arith_add(root, 1), len)
        val () = app_reveal_file_in_tree(pf | s, rel)
    in
        buf_free(rel)
    end else
        ()
end

fun handle_prompt_submission(pf: !Ingress | s: &App_record >> _, pr: EditResult): void =
    if is_edit_submit(pr) then let
        val () = trim_buf_ws(s.promptb)
    in
        if igt(buf_len(s.promptb), 0) then let
            var dir = buf_make(HANDLE_PROMPT_SUBMISSION_DIR_INITIAL_BYTES)
            var cur = buf_make(HANDLE_PROMPT_SUBMISSION_CUR_INITIAL_BYTES)
            var made: Buf = buf_make(256)
            val () = prompt_fill_paths(pf | s, dir, cur)
            val prompt_kind = s.prompt
            val shown = dispatch_prompt_action(pf | s, prompt_kind, dir, cur, made)
            val () = s.prompt := PromptNone
            val () = app_fsm_step(s, ActDismissPrompt())
            val () = buffer_clear(s.promptb)
            val () = line_selection_reset(s)
            val () = (s.treedirty := On; s.search_catalog_ready := false)
            val () =
                if shown then
                    reveal_path_in_tree(pf | s, made)
                else
                    ()
            val () = buf_free(made)
            val () = buf_free(dir)
        in
            buf_free(cur)
        end else
            prompt_reset(s)
    end else if is_edit_cancel(pr) then
        prompt_reset(s)
    else
        ()

fun open_search_panel(pf: !Ingress | s: &App_record >> _, sc: int): void = let
    val () = s.side := SideSearch
    val () = s.qfocus := On
    val () = s.scope := sc
    val () = buffer_clear(s.query)
    val () = line_selection_reset(s)
in
    search_job_begin(pf | s)
end

fun begin_prompt(s: &App_record >> _, kind: PromptKind): void = let
    val () = s.prompt := kind
    val () = app_fsm_step(s, ActFocusPrompt(kind))
    val () = buffer_clear(s.promptb)
in
    line_selection_reset(s)
end

fun toggle_view_mode(pf: !Ingress | s: &App_record >> _): void = let
    val vm =
        if is_view_edit(s.viewmode) then
            ViewRead
        else
            ViewEdit
    val () = s.viewmode := vm
in
    save_app_session(pf | s)
end

fun escape_sidebar_state(s: &App_record >> _): void = let
    val () = s.menu := MenuNone
    val () = s.menu_sub := SubNone
    val () = s.menu_tree_idx := ~1
    val () = s.paste_plain := Off
    val () = s.qfocus := Off
    val () = s.prompt := PromptNone
    val () = app_fsm_step(s, ActEscape())
    val () = buffer_clear(s.promptb)
in
    line_selection_reset(s)
end

fun apply_doc_font_delta(
    pf: !Ingress | s: &App_record >> _,
    delta: [d:int | ~2 <= d; d <= 2] int(d)
): void = let
    val next = max(UI_FONT_PX_MIN, min(UI_FONT_PX_MAX, arith_add(s.doc_fontpx, delta)))
in
    if ine(next, s.doc_fontpx) then
        (s.doc_fontpx := next; save_app_session(pf | s))
    else
        ()
end

fun handle_sidebar_shortcut_cmd(pf: !Ingress | s: &App_record >> _, cmd: Cmd, k: !KeyPress): void =
    if is_cmd(cmd, CMD_OPEN_DOC_SEARCH) then
        open_search_panel(pf | s, 1)
    else if is_cmd(cmd, CMD_OPEN_SEARCH) then let
        val kc = key_press_char(k)
        val is_doc = ieq(kc, 102) orelse ieq(kc, 70)
    in
        open_search_panel(pf | s, if is_doc then 1 else 0)
    end else if is_cmd(cmd, CMD_NEW_FILE) then
        begin_prompt(s, PromptNewFile)
    else if is_cmd(cmd, CMD_NEW_FOLDER) then
        begin_prompt(s, PromptNewFolder)
    else if is_cmd(cmd, CMD_TOGGLE_VIEW) then
        toggle_view_mode(pf | s)
    else if is_cmd(cmd, CMD_SPLIT_TOGGLE) then
        toggle_split_pane(pf | s)
    else if is_cmd(cmd, CMD_RELOAD_KEYBINDINGS) then
        config_load_keybindings(pf | s.keymap)
    else if is_cmd(cmd, CMD_DOC_FONT_INCREASE) then
        apply_doc_font_delta(pf | s, 2)
    else if is_cmd(cmd, CMD_DOC_FONT_DECREASE) then
        apply_doc_font_delta(pf | s, ~2)
    else if is_cmd(cmd, CMD_ESCAPE) then
        (escape_sidebar_state(s); s.editor_focused := Off)
    else
        ()

fun tab_select_close_or_new(
    pf: !Ingress | s: &App_record >> _,
    cmd: Cmd,
    ts_inter: !Tabs
): void = let
    val max_i = arith_sub(tabs_len(ts_inter), 1)
    val () =
        if is_cmd(cmd, CMD_NEW_TAB) then
            (s.active := max_i; s.editor_focused := Off)
        else
            (* clamp: closing tabs leaves the active index past the last tab (or no tab at all, max_i = ~1) *)
            s.active := max(0, min(max_i, s.active))
    (* clamp: closing tabs leaves the right pane index past the last tab (or no tab at all) *)
    val () = s.righti := max(0, min(max_i, s.righti))
in
    save_app_session(pf | s)
end
