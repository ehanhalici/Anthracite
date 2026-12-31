(* ---- The layout of a narrow window -------------------------------------------------------

   As narrow as a phone's, a window shows one note at a time. The bar on top names it; the one at the bottom has what the
   wide layout keeps on top, and the formats while a keyboard is up. The sidebar, the cards of the open notes and the
   settings each take the whole window, and a menu is a sheet that comes from below (sheet.hats). The width alone decides
   (UI_NARROW_BELOW), so a wider window of the same system has the usual layout. *)

(* ---- From one layout to the other ---- *)

(* The page that has the focus stays, alone. *)
fun one_page(s: &App_record >> _): void = let
    val () = s.active := pane_of(s.focus, s.active, s.righti)
    val () = s.split := Off
    val () = s.focus := Off
in
    s.cursor_pane := 0
end

(* The merge window has another layout in each. *)
fun merge_laid_anew(s: &App_record >> _): void =
    case+ s.merge of
    | MergeClosed() => ()
    | @MergeShown(_, _, _, _, width, _) => let
            val () = width := ~1
            prval () = fold@(s.merge)
        in
        end

fun narrow_begins(s: &App_record >> _): void = let
    val () = s.wide := @{side = s.side, sidew = s.sidew, split = s.split}
    val () = s.narrow := On
    val () = merge_laid_anew(s)
    val () = s.side := SideNone
    val () = s.qfocus := Off
    val () = s.menu := MenuNone
    val () = s.menu_sub := SubNone
    val () = s.drag := DragNone
    val () = s.list_open := Off
    val () = s.name_open := Off
    (* the bars are measured anew (ensure_chrome) *)
    val () = s.btnw := 0
in
    one_page(s)
end

(* What the wide layout had is there again, and an open sidebar stays open. *)
fun narrow_ends(s: &App_record >> _): void = let
    val () = s.narrow := Off
    val () = merge_laid_anew(s)
    val () =
        if is_side_none(s.side) then
            s.side := s.wide.side
        else
            ()
    val () = s.sidew := s.wide.sidew
    val () = s.split := s.wide.split
    val () = s.menu := MenuNone
    val () = s.menu_sub := SubNone
    val () = s.list_open := Off
    val () = s.name_open := Off
    val () = s.btnw := 0
    val count = tabs_len(s.tabs)
in
    validate_panes_len(s, count)
end

fun layout_fit(s: &App_record >> _, w: PxPos): void =
    if w >= UI_NARROW_BELOW then
        (if is_on(s.narrow) then narrow_ends(s) else ())
    else let
        val () = if is_off(s.narrow) then narrow_begins(s) else ()
        val () =
            if is_on(s.split) then (
                (* the settings asked for two pages: for a wide window *)
                s.wide.split := On;
                one_page(s)
            ) else
                ()
    in
        s.sidew := w
    end

fun app_layout_fit(a: !App, w: PxPos): void =
    case+ a of
    | @APP(s) => let
            val () = layout_fit(s, w)
        in
            fold@(a)
        end

(* The sidebar goes once a note was chosen in it. *)
fun drawer_shut(s: &App_record >> _): void =
    if is_on(s.narrow) then
        (s.side := SideNone; s.qfocus := Off)
    else
        ()

(* A keyboard of the system takes its place from the window: at the same width it is that much lower than it was. *)
#define KEYBOARD_LEAST 100

fun window_measured(s: &App_record >> _, w: PxPos, h: PxPos): void =
    if s.tall_w <> w then
        (s.tall_w := w; s.tall_h := h)
    else if h > s.tall_h then
        s.tall_h := h
    else
        ()

fun keyboard_up(s: &App_record): bool = arith_add(s.last_h, KEYBOARD_LEAST) <= s.tall_h

(* ---- The bar on top ---- *)

fun draw_bar_button(
    f: !Font,
    r: !Rend,
    s: &App_record,
    icon: UiIcon,
    x: Px,
    active: bool
): void = let
    val y = px_half(arith_sub(s.tb_h, UI_TOUCH_SIZE))
    val over = in_rect(s.hoverx, s.hovery, x, y, UI_TOUCH_SIZE, UI_TOUCH_SIZE)
    val lit = toggle_of(over andalso is_off(s.touch.seen))
in
    ui_icon_only_button(f, r, icon, x, y, UI_TOUCH_SIZE, toggle_of(active), lit)
end

(* The button beside the note's menu goes to the other view, and shows it: a book while the note is written, a pencil
   while it is read. *)
fun view_button_x(w: PxPos): Px = arith_sub(w, 2 * UI_TOUCH_SIZE)

fun draw_view_button(f: !Font, r: !Rend, s: &App_record, w: PxPos): void = let
    val icon =
        if is_view_edit(s.viewmode) then
            UI_ICON_BOOK
        else
            UI_ICON_PENCIL
in
    draw_bar_button(f, r, s, icon, view_button_x(w), false)
end

(* ---- The note's name ----

   One too long for the bar is cut there; a press on it lays the whole of it below the bar until the next press. *)
#define NAME_PAD_X 16
#define NAME_PAD_Y 12

(* Between the button of the sidebar and the two on the right. *)
fun draw_note_name(f: !Font, r: !Rend, s: &App_record, w: PxPos): void = let
    val room = max(1, w - 3 * UI_TOUCH_SIZE)
    val col =
        if is_on(s.name_open) then
            col_accent_hi()
        else
            col_heading()
    var name: Buf = buf_make(128)
    val () = tabs_get_title(s.tabs, s.active, name)
    val () = ui_draw_fitted_buf(f, r, UI_TOUCH_SIZE, 0, room, s.tb_h, 4, 4, On, name, col)
in
    buf_free(name)
end

(* A name the bar shows whole does not open. *)
fun draw_whole_name(f: !Font, r: !Rend, s: &App_record >> _, w: PxPos, name: &Buf >> _): void = let
    val () = font_set_px(f, s.fontpx)
    val n = buf_len(name)
in
    if font_width_buf(f, r, name, n) <= max(0, w - 3 * UI_TOUCH_SIZE - 8) then
        s.name_open := Off
    else let
        var seg: Buf = buf_make(128)
        val room = max(1, w - 2 * NAME_PAD_X)
        val @(lines, _) = name_tip_measure(TREE_LINES_MAX, f, r, name, 0, room, seg, 0, 0)
        val lh = min(TREE_LINE_MOST, font_line_h(f))
        val (pf | tall) = arith_mul_bounded{TREE_LINES_MAX,TREE_LINE_MOST}(lines, lh)
        prval () = mul_nat_nat_nat(pf)
        val h = tall + 2 * NAME_PAD_Y
        val () = rend_rect(r, 0, s.tb_h, w, h, col_surface())
        val () = ui_divider(r, 0, s.tb_h + h - 1, w, Horizontal)
        val y = pen_of(s.tb_h + NAME_PAD_Y)
        val () = name_tip_paint(lines, f, r, name, 0, room, seg, NAME_PAD_X, y, col_heading())
    in
        buf_free(seg)
    end
end

fun draw_name_opened(f: !Font, r: !Rend, s: &App_record >> _, w: PxPos): void =
    if is_off(s.name_open) then
        ()
    else let
        var name: Buf = buf_make(128)
        val () = tabs_get_title(s.tabs, s.active, name)
        val () = draw_whole_name(f, r, s, w, name)
    in
        buf_free(name)
    end

(* How wide the vault's name may be: up to the buttons of the files, when they are there. *)
fun vault_name_room(s: &App_record): PxNat = let
    val right = (
        if is_side_files(s.side) then
            explorer_button_x(s, 0)
        else
            s.sidew
    ): Px
in
    max(0, arith_sub(right, UI_TOUCH_SIZE))
end

fun draw_vault_name(f: !Font, r: !Rend, s: &App_record): void = let
    val room = vault_name_room(s)
    var name: Buf = buf_make(128)
    val () = base_name(s.vault, name)
    val () =
        ui_draw_fitted_buf(f, r, UI_TOUCH_SIZE, 0, room, s.tb_h, 4, 20, Off, name, col_heading())
    val () = buf_free(name)
    val x = max(0, UI_TOUCH_SIZE + room - 18)
in
    ui_draw_icon(f, r, UI_ICON_DOWN_ARROW, x, px_half(arith_sub(s.tb_h, 10)), 10, col_muted())
end

fun draw_narrow_top(f: !Font, r: !Rend, s: &App_record, w: PxPos): void =
    if is_side_none(s.side) then let
        val () = draw_bar_button(f, r, s, UI_ICON_SIDEBAR, 0, false)
        val () = draw_note_name(f, r, s, w)
        val () = draw_view_button(f, r, s, w)
    in
        draw_bar_button(f, r, s, UI_ICON_MORE, arith_sub(w, UI_TOUCH_SIZE), false)
    end else let
        val () = draw_bar_button(f, r, s, UI_ICON_SIDEBAR, 0, true)
        val () = draw_vault_name(f, r, s)
    in
        if is_side_files(s.side) then
            draw_explorer_buttons(f, r, s)
        else
            ()
    end

(* ---- The bar at the bottom ---- *)

(* The page's height in a window h tall, without that bar. *)
fun page_height(s: &App_record, h: PxPos): PxPos =
    if is_on(s.narrow) then
        max(1, h - UI_TOUCH_SIZE)
    else
        h

(* The formats stand there while a note is written with a keyboard of the system. *)
fun formats_shown(s: &App_record): bool =
    is_on(s.narrow)
        andalso is_view_edit(s.viewmode)
        andalso is_on(s.editor_focused)
        andalso keyboard_up(s)

datatype Format =
    | FormatHeading
    | FormatBold
    | FormatList
    | FormatTask
    | FormatLink
    | FormatUndo

(* What stands there else. *)
datatype Tool =
    | ToolBack
    | ToolForward
    | ToolSearch
    | ToolNew
    | ToolNotes
    | ToolMenu

(* Each of the two has so many buttons, as wide as each other. *)
#define BAR_PLACES 6
typedef BarPlace = natLt(BAR_PLACES)

fun format_at(i: BarPlace): Format =
    if i = 0 then
        FormatHeading()
    else if i = 1 then
        FormatBold()
    else if i = 2 then
        FormatList()
    else if i = 3 then
        FormatTask()
    else if i = 4 then
        FormatLink()
    else
        FormatUndo()

fun tool_at(i: BarPlace): Tool =
    if i = 0 then
        ToolBack()
    else if i = 1 then
        ToolForward()
    else if i = 2 then
        ToolSearch()
    else if i = 3 then
        ToolNew()
    else if i = 4 then
        ToolNotes()
    else
        ToolMenu()

fun bar_place(w: PxPos, x: Px): BarPlace = let
    val at = arith_ndiv(max(0, x), max(1, w / BAR_PLACES))
in
    if at < 0 then
        0
    else if at >= BAR_PLACES then
        BAR_PLACES - 1
    else
        at
end

fun draw_tool_icon(
    f: !Font,
    r: !Rend,
    icon: UiIcon,
    x: PxNat,
    y: PxNat,
    one: PxNat,
    col: uint
): void = ui_draw_icon(f, r, icon, x + max(0, one - 18) / 2, y + 15, 18, col)

fun draw_format(f: !Font, r: !Rend, form: Format, x: PxNat, y: PxNat, one: PxNat): void = let
    fn drawn(f: !Font, r: !Rend, x: PxNat, y: PxNat, one: PxNat, label: string): void =
        ui_draw_fitted_text(f, r, x, y, one, UI_TOUCH_SIZE, 2, 2, On, label, col_text())
in
    case+ form of
    | FormatHeading() => drawn(f, r, x, y, one, "H")
    | FormatBold() => drawn(f, r, x, y, one, "B")
    | FormatList() => drawn(f, r, x, y, one, "•")
    | FormatTask() => drawn(f, r, x, y, one, "☑")
    | FormatLink() => draw_tool_icon(f, r, UI_ICON_LINK, x, y, one, col_text())
    | FormatUndo() => drawn(f, r, x, y, one, "↶")
end

(* left = the buttons still to draw, the next of them at x, each one wide. *)
fun draw_formats{n:nat | n <= BAR_PLACES} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    x: PxNat,
    y: PxNat,
    one: PxNat
): void =
    if left = 0 then
        ()
    else let
        val () = draw_format(f, r, format_at(BAR_PLACES - left), x, y, one)
    in
        draw_formats(left - 1, f, r, min(PX_MAX_VALUE, x + one), y, one)
    end

(* How many notes are open, in a box. *)
fun draw_tool_notes(f: !Font, r: !Rend, s: &App_record, x: PxNat, y: PxNat, one: PxNat): void = let
    var text: Buf = buf_make(16)
    val () = buffer_append_integer(text, tabs_len(s.tabs))
    val box = 24
    val bx = x + max(0, one - box) / 2
    val ground = col_bar()
    val () = rend_rrect_ex(r, bx, y + 12, box, box, 5, 5, 5, 5, ground, ground, 2, col_text(), 1)
    val () = font_set_px(f, UI_FONT_PX_MIN)
    val () = ui_draw_fitted_buf(f, r, bx, y + 12, box, box, 2, 2, On, text, col_text())
    val () = font_set_px(f, s.fontpx)
in
    buf_free(text)
end

fun draw_tool(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    tool: Tool,
    x: PxNat,
    y: PxNat,
    one: PxNat
): void =
    case+ tool of
    | ToolBack() => let
            val goes = nav_leads(s, s.active, NavBack())
            val col = if goes then col_text() else col_gutter_faint()
        in
            draw_tool_icon(f, r, UI_ICON_LEFT_ARROW, x, y, one, col)
        end
    | ToolForward() => let
            val goes = nav_leads(s, s.active, NavForward())
            val col = if goes then col_text() else col_gutter_faint()
        in
            draw_tool_icon(f, r, UI_ICON_RIGHT_ARROW, x, y, one, col)
        end
    | ToolSearch() => draw_tool_icon(f, r, UI_ICON_SEARCH, x, y, one, col_text())
    | ToolNew() => let
            val bx = x + max(0, one - 40) / 2
            val () = rend_rrect(r, bx, y + 4, 40, 40, 10, col_accent())
        in
            draw_tool_icon(f, r, UI_ICON_PLUS, x, y, one, col_white())
        end
    | ToolNotes() => draw_tool_notes(f, r, s, x, y, one)
    | ToolMenu() => draw_tool_icon(f, r, UI_ICON_MENU, x, y, one, col_text())

fun draw_tools{n:nat | n <= BAR_PLACES} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    x: PxNat,
    y: PxNat,
    one: PxNat
): void =
    if left = 0 then
        ()
    else let
        val () = draw_tool(f, r, s, tool_at(BAR_PLACES - left), x, y, one)
    in
        draw_tools(left - 1, f, r, s, min(PX_MAX_VALUE, x + one), y, one)
    end

(* Below the sidebar: which of its two it shows, then the settings. *)
datatype SideFoot =
    | FootFiles
    | FootSearch
    | FootSettings

fun side_foot_half(w: PxPos): [v:nat | 2 * v + 16 <= PX_MAX] int(v) =
    max(0, w - UI_TOUCH_SIZE - 16) / 2

fun side_foot_at(w: PxPos, x: Px): SideFoot =
    if x >= arith_sub(w, UI_TOUCH_SIZE + 8) then
        FootSettings()
    else if x >= 8 + side_foot_half(w) then
        FootSearch()
    else
        FootFiles()

fun draw_side_choice(
    f: !Font,
    r: !Rend,
    x: PxNat,
    y: PxNat,
    w: PxNat,
    label: string,
    chosen: Toggle
): void = let
    val () =
        if is_on(chosen) then
            rend_rrect(r, x, y + 6, w, 36, 18, col_accent())
        else
            ()
    val col = if is_on(chosen) then col_white() else col_muted()
in
    ui_draw_fitted_text(f, r, x, y, w, UI_TOUCH_SIZE, 4, 4, On, label, col)
end

fun draw_side_foot(f: !Font, r: !Rend, s: &App_record, w: PxPos, y: PxNat): void = let
    val half = side_foot_half(w)
    val () = draw_side_choice(f, r, 8, y, half, "Dosyalar", toggle_of(is_side_files(s.side)))
    val () = draw_side_choice(f, r, 8 + half, y, half, "Ara", toggle_of(is_side_search(s.side)))
    val x = max(0, w - UI_TOUCH_SIZE)
in
    draw_tool_icon(f, r, UI_ICON_SETTINGS, x, y, UI_TOUCH_SIZE, col_text())
end

fun draw_narrow_bottom(f: !Font, r: !Rend, s: &App_record >> _, w: PxPos, h: PxPos): void = let
    val y = page_height(s, h)
    val () = rend_rect(r, 0, y, w, UI_TOUCH_SIZE, col_bar())
    val () = ui_divider(r, 0, y, w, Horizontal)
    val () = font_set_px(f, s.fontpx)
in
    if not(is_side_none(s.side)) then
        draw_side_foot(f, r, s, w, y)
    else if formats_shown(s) then let
        (* signs, not words: larger than the text of the interface *)
        val () = font_set_px(f, min(UI_FONT_PX_MAX, s.fontpx + 6))
        val () = draw_formats(BAR_PLACES, f, r, 0, y, w / BAR_PLACES)
    in
        font_set_px(f, s.fontpx)
    end else
        draw_tools(BAR_PLACES, f, r, s, 0, y, w / BAR_PLACES)
end
