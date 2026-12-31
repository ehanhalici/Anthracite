(* ---- The way back, on a system that has a gesture for it (win/system_news.sats NewsBack) ----

   What came up last goes first: a submenu's sheet, the menu, an open window (of the settings first the category) or
   prompt, the whole name of the note, the cards of the notes, the sidebar of a narrow window. Then the note goes: to the one before it in its tab, or its tab is closed. With nothing left the program goes behind the others. *)
datatype BackStep =
    | BackMenu
    (* what the Escape key closes *)
    | BackEscape
    | BackName
    | BackList
    | BackDrawer
    | BackNote
    | BackLeave

fun back_window(s: &App_record): BackStep =
    if is_on(s.name_open) then
        BackName()
    else if is_on(s.list_open) then
        BackList()
    else if is_on(s.narrow) andalso not(is_side_none(s.side)) then
        BackDrawer()
    else if nav_leads(s, pane_of(s.focus, s.active, s.righti), NavBack) then
        BackNote()
    else if tabs_len(s.tabs) > 1 then
        BackNote()
    else
        BackLeave()

fun back_step(s: &App_record): BackStep =
    case+ app_modal(s) of
    | ModalMerge() => BackEscape()
    | ModalSettings() => BackEscape()
    | ModalVault() =>
        (* without a vault there is nothing behind the picker *)
        if buf_len(s.vault) > 0 then BackEscape() else BackLeave()
    | ModalNone() =>
        if not(is_menu_none(s.menu)) then
            BackMenu()
        else if not(is_prompt_none(s.prompt)) then
            BackEscape()
        else
            back_window(s)

fun back_note(pf: !Ingress | s: &App_record >> _): void = let
    val pane = (if is_on(s.focus) then 1 else 0): PaneIx
    val idx = pane_tab_ix(s, pane)
    val goes = nav_leads(s, idx, NavBack)
    val ts = s.tabs
    val () = s.tabs := TNil()
    val ts = (
        if goes then
            tabs_nav_step(pf | s, ts, pane, NavBack)
        else
            tab_close_at(pf | s, ts, idx)
    ): Tabs
    val ph = s.tabs
    val () = s.tabs := ts
    val () = pending_work_publish(tabs_free(ph))
in
    s.editor_focused := Off
end

(* The step, done here when it is one of the layout; the shell does the others. *)
fun app_back(pf: !Ingress | a: !App): BackStep =
    case+ a of
    | @APP(s) => let
            val step = back_step(s)
            val () = (
                case+ step of
                | BackMenu() =>
                    if is_on(s.narrow) andalso not(is_sub_none(s.menu_sub)) then
                        (s.menu_sub := SubNone; s.sheet_at := 0)
                    else let
                        val () = s.menu := MenuNone
                        val () = s.menu_sub := SubNone
                        val () = s.menu_tree_idx := ~1
                    in
                        app_fsm_step(s, ActDismissMenu())
                    end
                | BackEscape() => ()
                | BackName() => s.name_open := Off
                | BackList() => s.list_open := Off
                | BackDrawer() => drawer_shut(s)
                | BackNote() => back_note(pf | s)
                | BackLeave() => ()
            ): void
        in
            fold@(a);
            step
        end

fun on_back(pf: !Ingress | a: !App, p: !Plat, f: !Font, r: !Rend): void =
    case+ app_back(pf | a) of
    | BackEscape() => let
            val mods = @{ctrl = false, shift = false, alt = false}: Mods
        in
            on_key_alone(pf | a, p, f, r, KeyPressOf(key_code(KeyEscape()), None_vt(), mods))
        end
    | BackLeave() => plat_go_behind(p)
    | BackMenu() => ()
    | BackName() => ()
    | BackList() => ()
    | BackDrawer() => ()
    | BackNote() => ()
