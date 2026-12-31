fun menu_hover_update(
    s: &App_record >> _,
    f: !Font,
    r: !Rend,
    x: Px,
    y: PxSum,
    w: PxPos,
    h: PxSumPos
): void =
    if is_menu_none(s.menu) then
        ()
    else if is_on(s.touch.seen) orelse is_on(s.narrow) then
    (* a finger rests over nothing: its tap opens the submenu, which would else lie under it before the press *)
    () else let
        val mw = menu_width_shown(s)
        val in_sub =
            not(is_sub_none(s.menu_sub))
                andalso menu_hit_sub(
                    s.menu_sub,
                    s.menu_sub_x,
                    s.menu_sub_y,
                    s.menu_sub_w,
                    x,
                    y,
                    menu_rows_of(s)
                )
                    >= 0
    in
        if in_sub then
            ()
        else let
            val [n:int] mv = s.menu_var
            val hit_r = menu_hit_root(mv, s.menux, s.menuy, mw, x, y, menu_rows_of(s))
        in
            if hit_r >= 0 then let
                val next_sub = menu_var_submenu(mv, hit_r)
            in
                if not(is_sub_none(next_sub)) then let
                    val () = font_set_px(f, s.fontpx)
                    val sw = menu_sub_measure_width(f, r, next_sub)
                in
                    s.menu_sub := next_sub;
                    menu_sub_pos(
                        s.menu_var,
                        next_sub,
                        s.menux,
                        s.menuy,
                        mw,
                        sw,
                        w,
                        h,
                        s.menu_sub_x,
                        s.menu_sub_y,
                        s.menu_sub_w,
                        menu_rows_of(s)
                    )
                end else
                    s.menu_sub := SubNone
            end else
                ()
        end
    end

(* Markdown edits: every one changes the buffer, then syncs the virtual file. *)
fun md_synced(pf: !Ingress | ts: Tabs, idx: TabIx): Tabs = let
    val () = app_tabs_sync(pf | ts, idx)
in
    ts
end

(* A mark too long to be a size (os/cstr.sats) leaves the tabs as they are. *)
fun md_wrap(pf: !Ingress | ts: Tabs, idx: TabIx, left: string, right: string): Tabs =
    case+ strlen_of(left) of
    | ~StrlenFits(l) => (
            case+ strlen_of(right) of
            | ~StrlenFits(n) => md_synced(pf | tabs_wrap(ts, idx, left, l, right, n), idx)
            | ~StrlenTooLong() => ts
        )
    | ~StrlenTooLong() => ts

fun md_prefix{n:nat | n <= LINE_PREFIX_MAX}(
    pf: !Ingress | ts: Tabs,
    idx: TabIx,
    marker: string(n)
): Tabs = md_synced(pf | tabs_set_line_prefix(ts, idx, marker), idx)

(* A text too long to be a size (os/cstr.sats) inserts nothing. *)
fun tabs_ins_lit(ts: Tabs, idx: TabIx, s: string): Tabs =
    case+ strlen_of(s) of
    | ~StrlenFits(n) => tabs_ins(ts, idx, c_str_ptr(s), n)
    | ~StrlenTooLong() => ts

fun md_insert(pf: !Ingress | ts: Tabs, idx: TabIx, text: string): Tabs =
    md_synced(pf | tabs_ins_lit(ts, idx, text), idx)

fun exec_wrap_edit(pf: !Ingress | ts: Tabs, idx: TabIx, e: WrapEdit): Tabs =
    case+ e of
    | WrapWikiLink() => md_wrap(pf | ts, idx, "[[", "]]")
    | WrapExtLink() => md_wrap(pf | ts, idx, "[", "](https://)")
    | WrapBold() => md_wrap(pf | ts, idx, "**", "**")
    | WrapItalic() => md_wrap(pf | ts, idx, "*", "*")
    | WrapStrike() => md_wrap(pf | ts, idx, "~~", "~~")
    | WrapHighlight() => md_wrap(pf | ts, idx, "==", "==")
    | WrapFootnote() => md_wrap(pf | ts, idx, "[^", "]")
    | WrapCodeBlock() => md_wrap(pf | ts, idx, "```\n", "\n```")
    | WrapMathBlock() => md_wrap(pf | ts, idx, "$$\n", "\n$$")

fun exec_prefix_edit(pf: !Ingress | ts: Tabs, idx: TabIx, e: PrefixEdit): Tabs =
    case+ e of
    | PrefixBulletList() => md_prefix(pf | ts, idx, "- ")
    | PrefixNumberList() => md_prefix(pf | ts, idx, "1. ")
    | PrefixTaskList() => md_prefix(pf | ts, idx, "- [ ] ")
    | PrefixHeading1() => md_prefix(pf | ts, idx, "# ")
    | PrefixHeading2() => md_prefix(pf | ts, idx, "## ")
    | PrefixHeading3() => md_prefix(pf | ts, idx, "### ")
    | PrefixHeading4() => md_prefix(pf | ts, idx, "#### ")
    | PrefixHeading5() => md_prefix(pf | ts, idx, "##### ")
    | PrefixHeading6() => md_prefix(pf | ts, idx, "###### ")

fun exec_insert_edit(pf: !Ingress | ts: Tabs, idx: TabIx, e: InsertEdit): Tabs =
    case+ e of
    | InsertTable() => md_insert(pf | ts, idx, "| Sütun 1 | Sütun 2 |\n| --- | --- |\n|  |  |\n")
    | InsertCallout() => md_insert(pf | ts, idx, "\n> [!note] Başlık\n> ")
    | InsertHr() => md_insert(pf | ts, idx, "\n---\n")

fun exec_cut(
    pf: !Ingress | s: &App_record >> _,
    fx: &MouseEffects >> _,
    ts: Tabs,
    idx: TabIx
): Tabs = let
    val () = copy_if(ts, idx, s.clip, On)
    val () = fx.own_selection := On
    val ts2 = tabs_cmd(ts, idx, CMD_CUT)
    val () = app_tabs_sync(pf | ts2, idx)
in
    ts2
end

fun exec_copy(s: &App_record >> _, fx: &MouseEffects >> _, ts: Tabs, idx: TabIx): Tabs = let
    val () = copy_if(ts, idx, s.clip, On)
    val fallback = buf_len(s.clip) = 0 andalso s.hiti >= 0
    val () =
        if not(fallback) then
            ()
        else if idx >= 0 then
            copy_fallback_node_walk(ts, idx, s.hiti, s.clip)
        else
            ()
    val () = fx.own_selection := On
in
    ts
end

fun exec_clip_action(
    pf: !Ingress | s: &App_record >> _,
    fx: &MouseEffects >> _,
    ts: Tabs,
    idx: TabIx,
    act: ClipAction
): Tabs =
    case+ act of
    | ClipCut() => exec_cut(pf | s, fx, ts, idx)
    | ClipCopy() => exec_copy(s, fx, ts, idx)
    | ClipPaste() => (s.paste_plain := Off; s.paste := On; fx.request_paste := On; ts)
    | ClipPastePlain() => (s.paste_plain := On; s.paste := On; fx.request_paste := On; ts)
    | ClipSelectAll() => tabs_cmd(ts, idx, CMD_SELECT_ALL)
    | ClipImgCopy() =>
        (clip_image(pf | ts, idx, s.hiti, s.vault, s.clip, On); fx.own_selection := On; ts)
    | ClipImgReveal() => (s.side := SideFiles; ts)
    | ClipImgRemove() => del_go(ts, idx, s.hiti, On)

fun prefill_rename_prompt(s: &App_record >> _): void = let
    val row = s.menu_tree_idx
    val () = s.side := SideFiles
    val () = s.qfocus := Off
    val () = s.editor_focused := Off
    val () = if row >= 0 then tree_select(s, row) else ()
    val () = begin_prompt(s, PromptRename)
in
    if row >= 0 andalso row < s.tn then let
        var cur = buf_make(256)
        val () = tree_path_of(s.tree, s.tmeta, row, cur)
        val () = base_name(cur, s.promptb)
        val () =
            if is_dir_mark(meta_dir(s.tmeta, row), DirNo) then
                strip_md_ext(s.promptb)
            else
                ()
        (* the current name fills the field; the caret goes after it *)
        val () = line_selection_reset(s)
    in
        buf_free(cur)
    end else
        ()
end

implement app_tree_rename_begin(pf | a, row) =
    case+ a of
    | @APP(s) => let
            val () = s.side := SideFiles
            val () = ensure_tree_fresh(pf | s)
            val () = s.menu_tree_idx := row
            val () = prefill_rename_prompt(s)
        in
            fold@(a)
        end

fun exec_tree_duplicate(pf: !Ingress | s: &App_record >> _): void = let
    val row = s.menu_tree_idx
in
    if row >= 0 andalso row < s.tn then let
        var cur = buf_make(256)
        var outp = buf_make(256)
        val () = tree_path_of(s.tree, s.tmeta, row, cur)
        val is_d = is_dir_mark(meta_dir(s.tmeta, row), DirYes)
        val () = app_save_unsaved(pf | s.notice, s.tabs)
        val () =
            if app_do_duplicate(pf | cur, is_d, outp) then (
                s.treedirty := On;
                s.search_catalog := CatalogStale
            ) else
                ()
        val () = buf_free(cur)
    in
        buf_free(outp)
    end else
        ()
end

(* Of the first left tabs those of the deleted target go, unsaved, the last first: the places of the
   tabs still to be looked at do not change. *)
fun tabs_deleted{n:nat} .<n>. (
    s: &App_record >> _,
    ts: Tabs,
    left: int(n),
    target: !Buf,
    is_dir: Toggle
): Tabs =
    if left = 0 then
        ts
    else let
        val i = left - 1
    in
        if tabs_is_of(ts, i, target, is_dir) then let
            val rest = app_tab_let_go(ts, i, On)
            val () = tab_forget(s, i, tabs_len(rest))
        in
            tabs_deleted(s, rest, i, target, is_dir)
        end else
            tabs_deleted(s, ts, i, target, is_dir)
    end

fun exec_tree_delete(pf: !Ingress | s: &App_record >> _, ts0: Tabs): Tabs = let
    val row = s.menu_tree_idx
in
    if row >= 0 andalso row < s.tn then let
        var cur: Buf = buf_make(256)
        val () = tree_path_of(s.tree, s.tmeta, row, cur)
        val is_d = is_dir_mark(meta_dir(s.tmeta, row), DirYes)
        val () = app_save_unsaved(pf | s.notice, ts0)
        (* what could not be deleted keeps its tabs *)
        val ts1 = (
            if app_do_delete_in_vault(pf | s.vault, cur, is_d) then
                tab_keep_one(tabs_deleted(s, ts0, tabs_len(ts0), cur, toggle_of(is_d)))
            else let
                val () = println!("event=tree_delete status=failed reason=not_deleted")
            in
                ts0
            end
        ): Tabs
        val () = validate_panes_len(s, tabs_len(ts1))
        val () = tree_select(s, ~1)
        val () = (s.menu_tree_idx := ~1; s.treedirty := On; s.search_catalog := CatalogStale)
        val () = buf_free(cur)
    in
        ts1
    end else
        ts0
end

fun exec_tree_action(pf: !Ingress | s: &App_record >> _, ts0: Tabs, act: TreeAction): Tabs =
    case+ act of
    | TreeActNewNote() => (begin_prompt(s, PromptNewFile); ts0)
    | TreeActNewDir() => (begin_prompt(s, PromptNewFolder); ts0)
    | TreeActDuplicate() => (exec_tree_duplicate(pf | s); ts0)
    | TreeActRename() => (prefill_rename_prompt(s); ts0)
    | TreeActDelete() => exec_tree_delete(pf | s, ts0)

(* The files of the vault with the row of the note at path chosen and in sight, when it has one. *)
fun side_shows_files(pf: !Ingress | s: &App_record >> _, path: !Buf): void = let
    val () =
        if is_side_files(s.side) then
            ()
        else
            topbar_toggle_files(pf | s)
    val () = ensure_tree_fresh(pf | s)
    val row = find_tree_row_by_path(s.tree, s.tmeta, s.tn, path)
    val () = tree_select(s, row)
in
    if row < 0 then
        ()
    else let
        val seen = tree_view_index_of_source(s, row)
    in
        if seen >= 0 then
            tree_scroll_to_show(s, seen, s.last_h)
        else
            ()
    end
end

fun exec_shell_action(
    pf: !Ingress | s: &App_record >> _,
    ts0: Tabs,
    idx: TabIx,
    act: ShellAction
): Tabs =
    case+ act of
    | ShellMode() => (topbar_toggle_view(pf | s); ts0)
    | ShellFind() => let
            val () =
                if is_side_search(s.side) then
                    ()
                else
                    topbar_toggle_search(pf | s)
            val () = s.scope := SEARCH_SCOPE_DOCUMENT
            val () = search_job_begin(pf | s)
        in
            ts0
        end
    | ShellCloseNote() => tab_close_at(pf | s, ts0, idx)
    | ShellFiles() => let
            var path = buf_make(256)
            val () = tabs_get_path(ts0, idx, path)
            val () = side_shows_files(pf | s, path)
            val () = buf_free(path)
        in
            ts0
        end
    | ShellVault() => (settings_change_vault(pf | s); ts0)
    | ShellSettings() => (settings_open_window(s); ts0)

fun execute_context_action(
    pf: !Ingress | s: &App_record >> _,
    fx: &MouseEffects >> _,
    ts0: Tabs,
    idx: TabIx,
    act: ContextAction
): Tabs =
    case+ act of
    | ~CtxNone() => ts0
    | ~CtxWrap(e) => exec_wrap_edit(pf | ts0, idx, e)
    | ~CtxPrefix(e) => exec_prefix_edit(pf | ts0, idx, e)
    | ~CtxInsert(e) => exec_insert_edit(pf | ts0, idx, e)
    | ~CtxClip(c) => exec_clip_action(pf | s, fx, ts0, idx, c)
    | ~CtxTree(t) => exec_tree_action(pf | s, ts0, t)
    | ~CtxSort(k) => (apply_tree_sort(s, k); ts0)
    | ~CtxShell(act) => exec_shell_action(pf | s, ts0, idx, act)

(* A press while the menu is a sheet (sheet.hats). *)
fun sheet_pressed(
    pf: !Ingress | s: &App_record >> _,
    fx: &MouseEffects >> _,
    ts0: Tabs,
    idx: TabIx,
    x: Px,
    y: PxSum,
    keep_open: &bool >> _
): Tabs = let
    val [n:int] mv = s.menu_var
    val [m:int] sub = s.menu_sub
    val () = keep_open := true
in
    case+ sheet_hit(s, x, y) of
    | ~SheetOutside() => (keep_open := false; ts0)
    | ~SheetNothing() => ts0
    | ~SheetGoBack() => (s.menu_sub := SubNone; s.sheet_at := 0; ts0)
    | ~SheetClip(i) => let
            val row = clip_menu_row(i)
            val () = keep_open := false
        in
            if row < menu_var_count(mv) then
                execute_context_action(pf | s, fx, ts0, idx, menu_var_action(mv, row))
            else
                ts0
        end
    | ~SheetRow(i) =>
        if not(is_sub_none(sub)) then (
            if i < menu_sub_count(sub) then let
                val () = keep_open := false
            in
                execute_context_action(pf | s, fx, ts0, idx, menu_sub_action(sub, i))
            end else
                ts0
        ) else let
            val row = menu_row_of(s, i)
            val next = menu_opens_sub(s, row)
        in
            if not(is_sub_none(next)) then
                (s.menu_sub := next; s.sheet_at := 0; ts0)
            else if row < menu_var_count(mv) then let
                val () = keep_open := false
            in
                execute_context_action(pf | s, fx, ts0, idx, menu_var_action(mv, row))
            end else
                ts0
        end
end

fun handle_menu_click_v2(
    pf: !Ingress | s: &App_record >> _,
    fx: &MouseEffects >> _,
    f: !Font,
    r: !Rend,
    ts0: Tabs,
    idx: TabIx,
    x: Px,
    y: PxSum,
    keep_open: &bool >> _
): Tabs = let
    val [m:int] sub = s.menu_sub
    val hit_s = (
        if is_sub_none(sub) then
            ~1
        else
            menu_hit_sub(sub, s.menu_sub_x, s.menu_sub_y, s.menu_sub_w, x, y, menu_rows_of(s))
    ): MenuRowHit(m)
in
    if hit_s >= 0 then (
        keep_open := false;
        execute_context_action(pf | s, fx, ts0, idx, menu_sub_action(sub, hit_s))
    ) else let
        val mw = menu_width_shown(s)
        val [n:int] mv = s.menu_var
        val hit_r = menu_hit_root(mv, s.menux, s.menuy, mw, x, y, menu_rows_of(s))
    in
        if hit_r >= 0 then let
            val sub_hit = menu_var_submenu(mv, hit_r)
        in
            if not(is_sub_none(sub_hit)) then let
                val () = font_set_px(f, s.fontpx)
                val sw = menu_sub_measure_width(f, r, sub_hit)
            in
                keep_open := true;
                s.menu_sub := sub_hit;
                menu_sub_pos(
                    s.menu_var,
                    sub_hit,
                    s.menux,
                    s.menuy,
                    mw,
                    sw,
                    s.last_w,
                    s.last_h,
                    s.menu_sub_x,
                    s.menu_sub_y,
                    s.menu_sub_w,
                    menu_rows_of(s)
                );
                ts0
            end else (
                keep_open := false;
                execute_context_action(pf | s, fx, ts0, idx, menu_var_action(mv, hit_r))
            )
        end else
            (keep_open := false; ts0)
    end
end
