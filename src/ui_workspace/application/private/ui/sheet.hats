(* ---- A menu as a sheet -------------------------------------------------------------------

   In a narrow window (narrow.hats) a menu comes from below and is as wide as the window. A submenu takes its place, with
   a row on top that goes back. The menu of a text has what the clipboard does in one row of pictures. Where the sheet
   would hide the selection the note goes up, so that the selection stands in the middle of what is left of the page, and
   comes back when the sheet goes. *)

macdef MENU_ROWS_MAX = 10

#define SHEET_GRIP_H 20
#define SHEET_CLIPS_H 64
#define SHEET_CLIPS 4
#define SHEET_FOOT 8
(* What stays of the page above a sheet at least. *)
#define SHEET_PAGE_LEAST 96

fun sheet_open(s: &App_record): bool = is_on(s.narrow) andalso not(is_menu_none(s.menu))

fun menu_edits_text(mv: MenuVariant): bool =
    case+ mv of
    | MenuVarEditText() => true
    | MenuVarImage() => false
    | MenuVarReadText() => false
    | MenuVarTreeItem() => false
    | MenuVarTreeEmpty() => false
    | MenuVarSort() => false
    | MenuVarNote() => false
    | MenuVarProgram() => false

fun menu_is_of_text(mv: MenuVariant): bool =
    case+ mv of
    | MenuVarEditText() => true
    | MenuVarImage() => false
    | MenuVarReadText() => true
    | MenuVarTreeItem() => false
    | MenuVarTreeEmpty() => false
    | MenuVarSort() => false
    | MenuVarNote() => false
    | MenuVarProgram() => false

(* The menu's rows in the sheet: those of the text's menu that have no picture above. *)
typedef SheetRows = natLte(MENU_ROWS_MAX)

#define TEXT_ROWS 6

fun sheet_rows(s: &App_record): SheetRows =
    if not(is_sub_none(s.menu_sub)) then
        menu_sub_count(s.menu_sub)
    else if menu_edits_text(s.menu_var) then
        TEXT_ROWS
    else
        menu_var_count(s.menu_var)

(* What is above the rows. *)
fun sheet_head(s: &App_record): natLte(84) =
    if not(is_sub_none(s.menu_sub)) then
        SHEET_GRIP_H + UI_TOUCH_SIZE
    else if menu_edits_text(s.menu_var) then
        SHEET_GRIP_H + SHEET_CLIPS_H
    else
        SHEET_GRIP_H

typedef SheetGeo = @{
    top = PxNat,
    rows_y = PxSumNat,
    (* how far the rows can be scrolled *)
    most = natLte(1000)
}

fun sheet_geo(s: &App_record, h: PxSumPos): SheetGeo = let
    val head = sheet_head(s)
    val tall = head + sheet_rows(s) * UI_TOUCH_SIZE + SHEET_FOOT
    val room = max(head + UI_TOUCH_SIZE, arith_sub(h, arith_add(s.tb_h, SHEET_PAGE_LEAST)))
    val shown = min(tall, room)
    val top = min(PX_MAX_VALUE, max(0, arith_sub(h, shown)))
in
    @{top = top, rows_y = arith_add(top, head), most = tall - shown}
end

fun sheet_scroll(s: &App_record >> _, by: WheelStep, h: PxSumPos): void = let
    val g = sheet_geo(s, h)
in
    s.sheet_at := max(0, min(g.most, arith_add(s.sheet_at, by)))
end

(* The bars' own menus need no place: only a sheet shows them. *)
fun sheet_begin(s: &App_record >> _, mv: MenuVariant): void = let
    val () = s.menu := MenuText
    val () = s.menu_var := mv
    val () = s.menu_sub := SubNone
    val () = s.menu_tree_idx := ~1
    val () = s.sheet_at := 0
in
    app_fsm_step(s, ActOpenMenu(MenuText))
end

(* ---- The note above it ---- *)

fun note_scrolled_to(s: &App_record >> _, idx: TabIx, to: DocY): void = let
    val ts = s.tabs
    val () = s.tabs := TNil()
    val ph = s.tabs
    val () = s.tabs := tabs_set_scroll(ts, idx, to)
in
    pending_work_publish(tabs_free(ph))
end

(* The note is where it was before the sheet came. *)
fun sheet_leaves_note(s: &App_record >> _): void =
    if s.sheet_tab < 0 then
        ()
    else let
        val idx = s.sheet_tab
        val () = s.sheet_tab := ~1
    in
        if idx = s.active then let
            val from = s.sheet_from
            val ts = s.tabs
            val () = s.tabs := TNil()
            val ph = s.tabs
            val () = s.tabs := tabs_to_place(ts, idx, from)
        in
            pending_work_publish(tabs_free(ph))
        end else
            ()
    end

(* How far down the page [top, bottom) has to go in its note, for the rows [a, b) to stand in its middle; not at all when
   they are in sight, or fill it. *)
fun page_shift(a: Px, b: Px, top: Px, bottom: Px): Int =
    if a >= top andalso b <= bottom then
        0
    else if arith_sub(b, a) >= arith_sub(bottom, top) andalso a < bottom andalso b > top then
        0
    else
        arith_sub(px_half(arith_sub(b, 0)), px_half(arith_sub(top, 0)))
            + arith_sub(px_half(arith_sub(a, 0)), px_half(arith_sub(bottom, 0)))

(* A note scrolled further than this is left where it is. *)
macdef SHEET_NOTE_MAX = 1152921504606846976LL

fun sheet_moves_note(s: &App_record >> _, f: !Font, r: !Rend, w: PxPos, h: PxPos): void = let
    val () =
        if s.sheet_tab < 0 then (
            s.sheet_tab := s.active;
            s.sheet_from := tabs_get_place(s.tabs, s.active)
        ) else
            ()
    val at = focused_page(s, f, r, w)
    val ends = page_selection_ends(s, f, r, at)
    val () = font_set_px(f, s.fontpx)
    val from = tabs_place_top(s.tabs, at.idx, s.sheet_from)
    val now = tabs_get_scroll(s.tabs, at.idx)
    (* where the rows are when the note is not moved *)
    val moved = px_near(docpx_offset(now, from))
    val a = px_near(arith_add(px_near(ends.first.y), moved))
    val b = px_near(arith_add(arith_add(px_near(ends.last.y), moved), min(ends.last.row, 4096)))
    val g = sheet_geo(s, h)
    val shift = page_shift(a, b, px_near(at.oy), px_near(g.top))
in
    if not(ends.some) then
        ()
    else if from > SHEET_NOTE_MAX then
        ()
    else let
        val to = from + llint_of_int(px_near(shift))
        (* clamp: a selection near the note's top stands as low as the note lets it *)
        val to = (if to > 0LL then to else 0LL): DocY
    in
        if to = now then
            ()
        else
            note_scrolled_to(s, at.idx, to)
    end
end

fun sheet_settles(s: &App_record >> _, f: !Font, r: !Rend, w: PxPos, h: PxPos): void =
    if sheet_open(s) andalso menu_is_of_text(s.menu_var) andalso tabs_len(s.tabs) > 0 then
        sheet_moves_note(s, f, r, w, h)
    else
        sheet_leaves_note(s)

(* ---- What lies under a finger ---- *)

datavtype SheetHit =
    | SheetOutside
    | SheetNothing
    | SheetGoBack
    | SheetClip of natLt(SHEET_CLIPS)
    | SheetRow of natLt(MENU_ROWS_MAX)

fun sheet_clip_at(w: PxPos, x: Px): natLt(SHEET_CLIPS) = let
    val at = arith_ndiv(max(0, x), max(1, w / SHEET_CLIPS))
in
    if at < 0 then
        0
    else if at >= SHEET_CLIPS then
        SHEET_CLIPS - 1
    else
        at
end

fun sheet_hit(s: &App_record, x: Px, y: PxSum): SheetHit = let
    val g = sheet_geo(s, s.last_h)
in
    if y < g.top then
        SheetOutside()
    else if y < arith_add(g.top, SHEET_GRIP_H) then
        SheetNothing()
    else if y < g.rows_y then (
        if is_sub_none(s.menu_sub) then
            SheetClip(sheet_clip_at(s.last_w, x))
        else
            SheetGoBack()
    ) else let
        val below = arith_add(arith_sub(y, g.rows_y), s.sheet_at)
        val i = arith_ndiv(max(0, below), UI_TOUCH_SIZE)
    in
        if i < 0 then
            SheetNothing()
        else if i >= MENU_ROWS_MAX then
            SheetNothing()
        else if i >= sheet_rows(s) then
            SheetNothing()
        else
            SheetRow(i)
    end
end

(* ---- Drawing ---- *)

(* The row of the text's menu each picture and each row of the sheet stands for. *)
fun clip_menu_row(i: natLt(SHEET_CLIPS)): natLt(MENU_ROWS_MAX) = if i = 3 then 9 else 5 + i

fun text_menu_row(i: natLt(MENU_ROWS_MAX)): natLt(MENU_ROWS_MAX) = if i = 5 then 8 else i

fun menu_row_of(s: &App_record, i: natLt(MENU_ROWS_MAX)): natLt(MENU_ROWS_MAX) =
    if menu_edits_text(s.menu_var) then
        text_menu_row(i)
    else
        i

fun clip_label(i: natLt(SHEET_CLIPS)): string =
    if i = 0 then
        "Kes"
    else if i = 1 then
        "Kopyala"
    else if i = 2 then
        "Yapıştır"
    else
        "Tümü"

fun clip_icon(i: natLt(SHEET_CLIPS)): UiIcon =
    if i = 0 then
        UI_ICON_CUT
    else if i = 1 then
        UI_ICON_COPY
    else if i = 2 then
        UI_ICON_PASTE
    else
        UI_ICON_TEXT

fun draw_sheet_clips{n:nat | n <= SHEET_CLIPS} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    x: PxNat,
    y: PxSumNat,
    one: PxNat
): void =
    if left = 0 then
        ()
    else let
        val i = SHEET_CLIPS - left
        val ix = arith_add(x, max(0, one - 18) / 2)
        val () = ui_draw_icon(f, r, clip_icon(i), ix, arith_add(y, 8), 18, col_text())
        val label = clip_label(i)
        val () = ui_draw_fitted_text(f, r, x, y + 30, one, 28, 0, 0, On, label, col_muted())
    in
        draw_sheet_clips(left - 1, f, r, min(PX_MAX_VALUE, x + one), y, one)
    end

(* The mode's row names the mode it goes to. *)
fun menu_label(s: &App_record, row: natLt(MENU_ROWS_MAX)): string = let
    val [n:int] mv = s.menu_var
    val shows_mode = (
        case+ mv of
        | MenuVarNote() => row = 0
        | MenuVarProgram() => false
        | MenuVarEditText() => false
        | MenuVarImage() => false
        | MenuVarReadText() => false
        | MenuVarTreeItem() => false
        | MenuVarTreeEmpty() => false
        | MenuVarSort() => false
    ): bool
in
    if shows_mode then (
        if is_view_edit(s.viewmode) then
            "Okuma görünümü"
        else
            "Düzenle"
    ) else if row < menu_var_count(mv) then
        menu_var_label(mv, row)
    else
        ""
end

fun menu_opens_sub(s: &App_record, row: natLt(MENU_ROWS_MAX)): SubmenuL1 = let
    val [n:int] mv = s.menu_var
in
    if row < menu_var_count(mv) then
        menu_var_submenu(mv, row)
    else
        SubNone
end

fun menu_row_marked(s: &App_record, row: natLt(MENU_ROWS_MAX)): bool =
    sort_menu_open(s) andalso row = tree_sort_code(s.tree_sort)

fun menu_row_deletes(s: &App_record, row: natLt(MENU_ROWS_MAX)): bool =
    case+ s.menu_var of
    | MenuVarTreeItem() => row = 4
    | MenuVarImage() => row = 2
    | MenuVarEditText() => false
    | MenuVarReadText() => false
    | MenuVarTreeEmpty() => false
    | MenuVarSort() => false
    | MenuVarNote() => false
    | MenuVarProgram() => false

fun draw_sheet_row(
    f: !Font,
    r: !Rend,
    s: &App_record,
    i: natLt(MENU_ROWS_MAX),
    y: PxSum,
    w: PxPos
): void = let
    val [m:int] sub = s.menu_sub
in
    if not(is_sub_none(sub)) then (
        if i < menu_sub_count(sub) then let
            val label = menu_sub_label(sub, i)
        in
            ui_draw_fitted_text(f, r, 0, y, w, UI_TOUCH_SIZE, 20, 20, Off, label, col_text())
        end else
            ()
    ) else let
        val row = menu_row_of(s, i)
        val col =
            if menu_row_deletes(s, row) then
                col_danger()
            else
                col_text()
        val label = menu_label(s, row)
        val () = ui_draw_fitted_text(f, r, 0, y, w, UI_TOUCH_SIZE, 20, 40, Off, label, col)
        val end_x = arith_sub(w, 34)
    in
        if menu_row_marked(s, row) then
            ui_draw_icon(f, r, UI_ICON_TICK, end_x, arith_add(y, 17), 14, col_accent_hi())
        else if not(is_sub_none(menu_opens_sub(s, row))) then
            ui_draw_icon(f, r, UI_ICON_RIGHT_ARROW, end_x, arith_add(y, 19), 10, col_muted())
        else
            ()
    end
end

fun draw_sheet_rows{n:nat | n <= MENU_ROWS_MAX} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    s: &App_record,
    i: SheetRows,
    y: PxSum,
    w: PxPos
): void =
    if left = 0 then
        ()
    else if i >= MENU_ROWS_MAX then
        ()
    else let
        val () = draw_sheet_row(f, r, s, i, y, w)
        val below = min(PX_MAX_VALUE, arith_add(y, UI_TOUCH_SIZE))
    in
        draw_sheet_rows(left - 1, f, r, s, i + 1, below, w)
    end

(* The submenu's name, which goes back to the menu. *)
fun draw_sheet_back(f: !Font, r: !Rend, s: &App_record, y: PxSumNat, w: PxPos): void = let
    val [n:int] mv = s.menu_var
    val row = menu_var_row_for_sub(mv, s.menu_sub)
    val label = (if row >= 0 then menu_var_label(mv, row) else ""): string
    val () = ui_draw_icon(f, r, UI_ICON_LEFT_ARROW, 18, y + 18, 12, col_text())
    val () = ui_draw_fitted_text(f, r, 40, y, w, UI_TOUCH_SIZE, 4, 4, Off, label, col_heading())
in
    ui_divider(r, 0, y + UI_TOUCH_SIZE - 1, w, Horizontal)
end

fun draw_sheet(f: !Font, r: !Rend, s: &App_record >> _, w: PxPos, h: PxPos): void = let
    val () = sheet_scroll(s, 0, h)
    val g = sheet_geo(s, h)
    val tall = max(0, arith_sub(h, g.top))
    (* the text stays readable above its menu *)
    val shade =
        if menu_is_of_text(s.menu_var) then
            col_shadow_strong()
        else
            col_shade()
    val () = rend_rect(r, 0, 0, w, h, shade)
    val ground = col_surface()
    val clear = col_clear()
    val () = rend_rrect_ex(r, 0, g.top, w, tall, 16, 16, 0, 0, ground, ground, 0, clear, 1)
    val () = rend_rrect(r, px_half(arith_sub(w, 36)), g.top + 8, 36, 4, 2, col_muted())
    val () = font_set_px(f, s.fontpx)
    val () =
        if not(is_sub_none(s.menu_sub)) then
            draw_sheet_back(f, r, s, g.top + SHEET_GRIP_H, w)
        else if menu_edits_text(s.menu_var) then let
            val y = g.top + SHEET_GRIP_H
            val () = draw_sheet_clips(SHEET_CLIPS, f, r, 0, y, w / SHEET_CLIPS)
        in
            ui_divider(r, 0, arith_sub(g.rows_y, 1), w, Horizontal)
        end else
            ()
    val room = max(0, arith_sub(h, g.rows_y))
    val (pf_clip | outer) = rend_clip_push(r, 0, g.rows_y, w, room)
    val top = arith_sub(g.rows_y, s.sheet_at)
    val () = draw_sheet_rows(sheet_rows(s), f, r, s, 0, top, w)
in
    rend_clip_pop(pf_clip | r, outer)
end

fun app_draw_menu(f: !Font, r: !Rend, a: !App, w: PxPos, h: PxPos): void = let
    val on_sheet = (
        case+ a of
        | @APP(s) => let
                val open = sheet_open(s)
                val () = if open then draw_sheet(f, r, s, w, h) else ()
            in
                fold@(a);
                open
            end
    ): bool
in
    if on_sheet then () else ui_draw_menu(f, r, a)
end
