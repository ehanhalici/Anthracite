(* ---- Presses in a narrow window (narrow.hats, note_cards.hats, sheet.hats) ---- *)

(* Where a press lands that the wide layout has no place for. *)
fun narrow_zone(s: &App_record, y: Px): Option_vt(DownZone) =
    if is_off(s.narrow) then
        None_vt()
    else if is_on(s.name_open) then
        Some_vt(DownName())
    else if is_on(s.list_open) then
        Some_vt(DownTabList())
    else if y >= arith_sub(s.last_h, UI_TOUCH_SIZE) then
        Some_vt(DownBottom())
    else
        None_vt()

(* Nothing of the press is left for its release. *)
fun press_over(s: &App_record >> _): void = let
    val () = s.drag := DragNone
    val () = s.click_opens := Off
    val () = s.downx := ~1
in
    s.downy := ~1
end

fun list_note_closed(pf: !Ingress | s: &App_record >> _, i: TabCount): void = let
    val ts = s.tabs
    val () = s.tabs := TNil()
    val ts = tab_close_at(pf | s, ts, i)
    val ph = s.tabs
    val () = s.tabs := ts
    val () = pending_work_publish(tabs_free(ph))
in
    list_scroll(s, 0)
end

fun list_note_chosen(pf: !Ingress | s: &App_record >> _, i: TabCount): void = let
    val () = s.active := i
    val () = s.editor_focused := Off
    val () = s.list_open := Off
in
    save_app_session(pf | s)
end

fun list_new_pressed(pf: !Ingress | s: &App_record >> _): void = let
    val ts = s.tabs
    val () = s.tabs := TNil()
    val ts = new_empty_tab(ts)
    val () = app_sync_tab_hists(s, ts)
    val () = sync_tab_pane(s.tab_pane, tabs_len(ts))
    val () = s.active := max(0, tabs_len(ts) - 1)
    val ph = s.tabs
    val () = s.tabs := ts
    val () = pending_work_publish(tabs_free(ph))
    val () = s.editor_focused := Off
    val () = s.list_open := Off
in
    save_app_session(pf | s)
end

fun list_pressed(pf: !Ingress | s: &App_record >> _, hit: DownHit): void =
    if not(is_btn(hit.button, BtnLeft)) then
        ()
    else
        case+ card_at(s, hit.x, hit.y) of
        | ~CardNote(i) => list_note_chosen(pf | s, i)
        | ~CardClose(i) => list_note_closed(pf | s, i)
        | ~CardNew() => list_new_pressed(pf | s)
        | ~CardsShut() => s.list_open := Off
        | ~CardNothing() => ()

(* ---- The bar on top ---- *)

fun begin_explorer_prompt(s: &App_record >> _, kind: PromptKind): void = let
    val () = s.qfocus := Off
    val () = s.editor_focused := Off
in
    begin_prompt(s, kind)
end

fun narrow_shows_files(pf: !Ingress | s: &App_record >> _): void = let
    var path = buf_make(256)
    val () = tabs_get_path(s.tabs, s.active, path)
    val () = side_shows_files(pf | s, path)
in
    buf_free(path)
end

(* The sort button's menu is left to the renderer, as in the wide layout. *)
fun narrow_top_pressed(pf: !Ingress | s: &App_record >> _, hit: DownHit): PressRest = let
    val () = s.editor_focused := Off
    val shut = is_side_none(s.side)
in
    if not(is_btn(hit.button, BtnLeft)) then
        PressDone
    else if hit.x < UI_TOUCH_SIZE then let
        val () =
            if shut then
                narrow_shows_files(pf | s)
            else
                drawer_shut(s)
        val () = save_app_session(pf | s)
    in
        PressDone
    end else if shut then let
        val () =
            if hit.x >= arith_sub(s.last_w, UI_TOUCH_SIZE) then
                sheet_begin(s, MenuVarNote)
            else if hit.x >= view_button_x(s.last_w) then
                topbar_toggle_view(pf | s)
            else
                s.name_open := On
    in
        PressDone
    end else
        case+ explorer_button_at(s, hit.x, hit.y) of
        | ExplorerNewNote() => (begin_explorer_prompt(s, PromptNewFile); PressDone)
        | ExplorerNewDir() => (begin_explorer_prompt(s, PromptNewFolder); PressDone)
        | ExplorerSort() => PressSidebarSort
        | ExplorerNone() => let
                val () =
                    if hit.x < arith_add(UI_TOUCH_SIZE, vault_name_room(s)) then
                        settings_change_vault(pf | s)
                    else
                        ()
            in
                PressDone
            end
end

(* ---- The bar at the bottom ---- *)

fun format_put(pf: !Ingress | ts: Tabs, idx: TabIx, form: Format): Tabs =
    case+ form of
    | FormatHeading() => exec_prefix_edit(pf | ts, idx, PrefixHeading2())
    | FormatBold() => exec_wrap_edit(pf | ts, idx, WrapBold())
    | FormatList() => exec_prefix_edit(pf | ts, idx, PrefixBulletList())
    | FormatTask() => exec_prefix_edit(pf | ts, idx, PrefixTaskList())
    | FormatLink() => exec_wrap_edit(pf | ts, idx, WrapWikiLink())
    | FormatUndo() => md_synced(pf | tabs_cmd(ts, idx, CMD_UNDO), idx)

fun format_pressed(pf: !Ingress | s: &App_record >> _, form: Format): void = let
    val ts = s.tabs
    val () = s.tabs := TNil()
    val ts = format_put(pf | ts, s.active, form)
    val ph = s.tabs
    val () = s.tabs := ts
in
    pending_work_publish(tabs_free(ph))
end

fun note_step(pf: !Ingress | s: &App_record >> _, way: NavWay): void = let
    val ts = s.tabs
    val () = s.tabs := TNil()
    val ts = tabs_nav_step(pf | s, ts, 0, way)
    val ph = s.tabs
    val () = s.tabs := ts
in
    pending_work_publish(tabs_free(ph))
end

fun tool_pressed(pf: !Ingress | s: &App_record >> _, tool: Tool): void = let
    val () = s.editor_focused := Off
in
    case+ tool of
    | ToolBack() => note_step(pf | s, NavBack())
    | ToolForward() => note_step(pf | s, NavForward())
    | ToolSearch() => topbar_toggle_search(pf | s)
    | ToolNew() => list_new_pressed(pf | s)
    | ToolNotes() => list_toggle(s)
    | ToolMenu() => sheet_begin(s, MenuVarProgram)
end

fun side_foot_pressed(pf: !Ingress | s: &App_record >> _, foot: SideFoot): void =
    case+ foot of
    | FootFiles() =>
        if is_side_files(s.side) then
            ()
        else
            narrow_shows_files(pf | s)
    | FootSearch() =>
        if is_side_search(s.side) then
            ()
        else
            topbar_toggle_search(pf | s)
    | FootSettings() => settings_open_window(s)

fun bottom_pressed(pf: !Ingress | s: &App_record >> _, hit: DownHit): void =
    if not(is_btn(hit.button, BtnLeft)) then
        ()
    else if not(is_side_none(s.side)) then
        side_foot_pressed(pf | s, side_foot_at(s.last_w, hit.x))
    else if formats_shown(s) then
        format_pressed(pf | s, format_at(bar_place(s.last_w, hit.x)))
    else
        tool_pressed(pf | s, tool_at(bar_place(s.last_w, hit.x)))
