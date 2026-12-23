fun tab_cycle_next(pf: !Ingress | s: &App_record >> _, ts_inter: !Tabs): void = let
    val ntabs = tabs_len(ts_inter)
in
    if ntabs > 1 then let
        val () = s.active := cycle_next(s.active, ntabs)
    in
        save_app_session(pf | s)
    end else
        ()
end

fun tab_cycle_prev(pf: !Ingress | s: &App_record >> _, ts_inter: !Tabs): void = let
    val ntabs = tabs_len(ts_inter)
in
    if ntabs > 1 then let
        val () = s.active := cycle_prev(s.active, ntabs)
    in
        save_app_session(pf | s)
    end else
        ()
end

fun handle_tab_nav_cmd(pf: !Ingress | s: &App_record >> _, cmd: Cmd, ts_inter: !Tabs): void =
    if is_cmd(cmd, CMD_CLOSE_TAB) orelse is_cmd(cmd, CMD_NEW_TAB) then (
        app_sync_tab_hists(s, ts_inter);
        tab_select_close_or_new(pf | s, cmd, ts_inter)
    ) else if is_cmd(cmd, CMD_NEXT_TAB) then
        tab_cycle_next(pf | s, ts_inter)
    else if is_cmd(cmd, CMD_PREV_TAB) then
        tab_cycle_prev(pf | s, ts_inter)
    else
        ()

fun run_query_refresh(pf: !Ingress | s: &App_record >> _): void = search_job_begin(pf | s)

fun search_query_edit(pf: !Ingress | s: &App_record >> _, qr: EditResult): void = let
    val changed = is_on(s.qfocus) andalso is_edit_changed(qr)
    val () = if changed then run_query_refresh(pf | s) else ()
    val () =
        if is_on(s.qfocus) andalso is_edit_cancel(qr) then
            s.qfocus := Off
        else
            ()
in
end

fun search_hit_focus(pf: !Ingress | s: &App_record >> _): void = let
    val () =
        if is_scope_vault(s.scope) then
            s.qfocus := Off
        else
            ()
in
    save_app_session(pf | s)
end

fun resolve_search_enter(
    pf: !Ingress | s: &App_record >> _,
    ts0: Tabs,
    hit_go: Toggle,
    step: intBtwe(~1, 1)
): Tabs =
    if is_on(hit_go) then let
        val row = search_next_result(s.hmeta, s.selected_search_row, step)
        val () = s.editor_focused := On
        val () = s.cursor_pane := (
            if is_on(s.split) andalso is_on(s.focus) then
                1
            else
                0
        )
    in
        open_hit(pf | s, ts0, row, toggle_of(row >= 0))
    end else
        ts0

fun embedded_key_command(s: &App_record >> _, fx: &KeyEffects >> _, cmd: Cmd): Cmd =
    if is_cmd(cmd, CMD_COPY) then let
        val copied = cache_copy_embed_selection(s.cache, s.clip)
        val () = if copied then key_effects_own(fx) else ()
    in
        if copied then CMD_NONE else cmd
    end else if cache_embed_selection_active(s.cache)
        andalso (is_modifying_cmd(cmd) orelse is_cmd(cmd, CMD_TEXT_INPUT))
    then
        CMD_NONE
    else let
        val () =
            if not(is_cmd(cmd, CMD_NONE)) then
                cache_clear_embed_selection(s.cache)
            else
                ()
    in
        cmd
    end

fun apply_nav_history_cmd(pf: !Ingress | s: &App_record >> _, cmd: Cmd, ts: Tabs): Tabs =
    if is_cmd(cmd, CMD_NAV_BACK) then
        tabs_nav_step(pf | s, ts, if is_on(s.focus) then 1 else 0, NavBack)
    else if is_cmd(cmd, CMD_NAV_FORWARD) then
        tabs_nav_step(pf | s, ts, if is_on(s.focus) then 1 else 0, NavForward)
    else
        ts

(* An up / down move needs the renderer's visual rows (tabs_visual_vertical): it is left to the
   shell (app_key_effects_apply, after the key) with its tab; any other command goes on here.
   Moving it after the rest of the key changes nothing: the dispatch below does nothing with
   CMD_NONE, what follows acts only on other commands (closing a tab, saving), and the shell
   gives the plain command to the dispatch when the rows do not take it, as here before. *)
fun key_vertical_defer(fx: &KeyEffects >> _, idx: TabIx, cmd: Cmd): Cmd =
    if visual_vertical_cmd(cmd) then (
        fx.vertical := cmd;
        fx.vertical_tab := idx;
        CMD_NONE
    ) else
        cmd

fun key_tabs_step{n:nat}(
    pf: !Ingress | s: &App_record >> _,
    fx: &KeyEffects >> _,
    f: !Font,
    k: !KeyPress,
    text: !BufN(n),
    requested: Cmd,
    hit_go: Toggle
): void = let
    val cmd = embedded_key_command(s, fx, requested)
    val () = font_set_px(f, s.doc_fontpx)
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    (* Shift+Enter steps back through the results, Enter forward. *)
    val step = (if key_press_shift(k) then ~1 else 1): intBtwe(~1, 1)
    val ts: Tabs = resolve_search_enter(pf | s, ts0, hit_go, step)
    val idx = pane_of(s.focus, s.active, s.righti)
    val edit_idx =
        if is_on(s.split) andalso s.cursor_pane = 1 then
            s.righti
        else
            s.active
    (* a closed tab is saved; an untitled one with text gets its file first *)
    val () =
        if is_cmd(cmd, CMD_CLOSE_TAB) then
            app_name_untitled(pf | ts, idx, s.vault, false)
        else
            ()
    val ts_tab = apply_tab_cmd(pf | ts, cmd, idx, s.closed)
    var ts_inter: Tabs = apply_nav_history_cmd(pf | s, cmd, ts_tab)
    val () = handle_tab_nav_cmd(pf | s, cmd, ts_inter)
    val doc_cmd = if is_on(s.editor_focused) then cmd else CMD_NONE
    val (ts_source, source_cmd) = tabs_source_edit(f, ts_inter, edit_idx, doc_cmd, s.scratch)
    val remaining = key_vertical_defer(fx, edit_idx, source_cmd)
    val ts2 = key_dispatch(
        pf | ts_source,
        edit_idx,
        remaining,
        s.vault,
        s.clip,
        s.scratch,
        fx,
        s.paste,
        toggle_of(key_press_ctrl(k)),
        text,
        s.run
    )
    val () =
        if is_cmd(cmd, CMD_CLOSE_TAB) then
            trim_closed(s)
        else
            ()
    val ph = s.tabs
    val () = s.tabs := ts2
    val () = tabs_free(ph)
in
end

(* A key on the query: up and down go through its rows, every other key edits its text. *)
fun query_key{n:nat}(s: &App_record >> _, f: !Font, k: !KeyPress, text: !BufN(n)): EditResult =
    case+ visual_vertical_of(keymap_key_cmd(s.keymap, k)) of
    | ~Some_vt(edit) => let
            val () = query_vertical(f, s.query, s.line_sel, s.sidew, edit, s.scratch)
        in
            EditNone
        end
    | ~None_vt() => edit_line(s.query, s.line_sel, s.clip, s.keymap, ArrowsOnScreen, k, text)

fun key_editor_step{n:nat}(
    pf: !Ingress | s: &App_record >> _,
    fx: &KeyEffects >> _,
    f: !Font,
    k: !KeyPress,
    text: !BufN(n)
): void = let
    val act = is_prompt_none(s.prompt) andalso is_off(s.qfocus)
    val pr =
        if not(is_prompt_none(s.prompt)) then
            edit_line(s.promptb, s.line_sel, s.clip, s.keymap, ArrowsByText, k, text)
        else
            EditNone
    val qr =
        if is_on(s.qfocus) andalso is_prompt_none(s.prompt) then
            query_key(s, f, k, text)
        else
            EditNone
    val () = line_edit_clipboard(s, fx, pr)
    val () = line_edit_clipboard(s, fx, qr)
    val () = search_query_edit(pf | s, qr)
    val hit_go = is_on(s.qfocus) andalso is_edit_submit(qr) andalso s.hn > 0
    val () = if hit_go then search_hit_focus(pf | s) else ()
    val () = handle_prompt_submission(pf | s, pr)
    val cmd = key_code_mapped(s, k, toggle_of(act))
    val () =
        if is_cmd(cmd, CMD_ESCAPE) then
            app_fsm_step(s, ActEscape())
        else if is_modifying_cmd(cmd) orelse is_cmd(cmd, CMD_TEXT_INPUT) then
            app_fsm_step(s, ActTypeKey())
        else
            ()
    val () = handle_sidebar_shortcut_cmd(pf | s, cmd, k)
    val () = key_tabs_step(pf | s, fx, f, k, text, cmd, toggle_of(hit_go))
    val () =
        if is_cmd(cmd, CMD_SAVE) then let
            (* a watcher that tells of every change tells of this save too, and knows it (watch_poll) *)
            val () =
                if ingress_watch_complete(s.watch) then
                    ()
                else (
                    s.treedirty := On;
                    s.search_catalog := CatalogStale
                )
            val () = save_app_session(pf | s)
        in
        end else
            ()
in
end

fun on_key{n:nat}(
    pf: !Ingress | a: !App,
    fx: &KeyEffects >> _,
    f: !Font,
    k: !KeyPress,
    text: !BufN(n)
): void =
    case+ a of
    | @APP(s) =>
        case+ app_modal(s) of
        | ModalMerge() => let
                val () = merge_key(pf | s, k)
            in
                fold@(a)
            end
        | ModalSettings() => let
                val () = settings_key(pf | s, k)
            in
                fold@(a)
            end
        | ModalVault() => let
                val () = handle_vault_select_key(pf | s, fx, k, text)
            in
                fold@(a)
            end
        | ModalNone() => let
                val () = key_editor_step(pf | s, fx, f, k, text)
            in
                fold@(a)
            end

fun select_vault_row(pf: !Ingress | s: &App_record >> _, vi: TabIx): void =
    if vi >= 0 andalso vi < s.vcnt then (
        case+ path_meta_row(s.vmeta, vi) of
        | ~Some_vt(row) => let
                val poff = row.path_off
                val plen = row.path_len
                var pbuf = buf_make(SELECT_VAULT_ROW_PBUF_INITIAL_BYTES)
                val () = buffer_append_sized(pbuf, s.vpaths, poff, plen)
                val target = buffer_c_string(pbuf)
                val () = switch_to_vault(pf | s, target)
                val () = buf_free(pbuf)
            in
            end
        | ~None_vt() => ()
    ) else
        ()

fun vault_open_from_prompt(pf: !Ingress | s: &App_record >> _): void = let
    val target = buffer_c_string(s.promptb)
    val () = ensure_dir_report(pf | target)
in
    switch_to_vault(pf | s, target)
end

fun topbar_toggle_files(pf: !Ingress | s: &App_record >> _): void = let
    val () = s.side := (
        if is_side_files(s.side) then
            SideNone
        else
            SideFiles
    )
    val () = s.qfocus := Off
in
    save_app_session(pf | s)
end
