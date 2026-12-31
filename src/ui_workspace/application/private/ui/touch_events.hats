(* ---- What a finger does (win/touch.sats) ---------------------------------------------

   A short touch comes as a press of the left button. Here are the others: a finger that lies still asks for the menu
   and selects the word under it, one that pulls moves what is under it, and two make the text of the notes larger or
   smaller. *)

(* The strip of tabs goes one tab on for so many pixels. *)
#define TAB_PULL 80
(* The most steps between two messages. *)
#define STEPS_MOST 3000

fun touch_pointer(x: Px, y: Px, btn: Btn): Pointer =
    @{btn = btn, x = x, y = y, mods = @{ctrl = false, shift = false, alt = false}}

fun touch_spot(x: Px, y: Px): Spot =
    @{x = x, y = y, mods = @{ctrl = false, shift = false, alt = false}}

fun nothing_over_page(s: &App_record): bool =
    modal_is_none(app_modal(s)) andalso is_menu_none(s.menu)

(* ---- What a pull moves ---- *)

(* A finger within reach of the middle of an end. *)
fun on_knob(k: Knob, x: Px, y: Px): bool = let
    val round = END_SIZE / 2
in
    px_apart(x, px_near(arith_add(k.x, round))) <= END_REACH
        andalso px_apart(y, px_near(arith_add(k.y, round))) <= END_REACH
end

(* The end is taken: the selection goes on from the other one, and the finger holds the middle of the end's row. *)
fun end_taken(
    s: &App_record >> _,
    at: FocusedPage,
    taken: SelectionEnd,
    other: SelectionEnd,
    x: Px,
    y: Px
): void = let
    val ts = s.tabs
    val () = s.tabs := TNil()
    val ph = s.tabs
    val () = s.tabs := tabs_select_span(ts, at.idx, other.at, taken.at)
    val () = pending_work_publish(tabs_free(ph))
    val middle = arith_add(taken.y, arith_ndiv(taken.row, 2))
    val () = s.touch.off_x := px_near(arith_sub(px_near(taken.x), x))
    val () = s.touch.off_y := px_near(arith_sub(px_near(middle), y))
in
    s.touch.aim := AimEnd()
end

(* Whether the pull takes an end of the selection. *)
fun end_takes(s: &App_record >> _, f: !Font, r: !Rend, x: Px, y: Px, w: PxPos): bool =
    if not(ends_shown(s)) then
        false
    else let
        val at = focused_page(s, f, r, w)
        val ends = page_selection_ends(s, f, r, at)
        val () = font_set_px(f, s.fontpx)
    in
        if not(ends.some) then
            false
        else if on_knob(knob_of(ends.last, EndLast()), x, y) then (
            end_taken(s, at, ends.last, ends.first, x, y);
            true
        ) else if on_knob(knob_of(ends.first, EndFirst()), x, y) then (
            end_taken(s, at, ends.first, ends.last, x, y);
            true
        ) else
            false
    end

fun aim_on_page(s: &App_record, x: Px, y: Px): TouchAim =
    if side_grab_hit(s, x, y) then
        AimMouse()
    else if is_on(s.list_open) then
        AimList()
    else if y < s.tb_h then
        (if is_on(s.narrow) then AimNone() else AimStrip())
    else if x >= side_reach(s) then
        AimNote()
    else if is_side_search(s.side) then
        AimResults()
    else if is_side_files(s.side) then
        AimTree()
    else
        AimNone()

fun aim_at(s: &App_record >> _, f: !Font, r: !Rend, x: Px, y: Px, w: PxPos, h: PxPos): TouchAim =
    case+ app_modal(s) of
    | ModalMerge() => AimMerge()
    | ModalVault() => AimNone()
    | ModalSettings() =>
        if settings_slider_at(s, f, r, x, y, w, h) then
            AimMouse()
        else
            AimSettings()
    | ModalNone() =>
        if not(is_menu_none(s.menu)) then
            AimMenu()
        else if end_takes(s, f, r, x, y, w) then
            AimEnd()
        else
            aim_on_page(s, x, y)

(* The pull begins at (x, y); true when it is one of the mouse. *)
fun pull_begins(a: !App, f: !Font, r: !Rend, x: Px, y: Px, w: PxPos, h: PxPos): bool =
    case+ a of
    | @APP(s) => let
            val () = s.last_w := w
            val () = s.last_h := h
            val aim = aim_at(s, f, r, x, y, w, h)
            val () = s.touch.aim := aim
            val () = s.name_open := Off
            val () = s.touch.x := x
            val () = s.touch.y := y
            val () = s.touch.part := 0
            (* with two pages side by side the one under the finger moves *)
            val () = hover_focus_pane(s, x, y, w)
            val mouse = (
                case+ aim of
                | AimMouse() => true
                | AimNone() => false
                | AimEnd() => false
                | AimNote() => false
                | AimTree() => false
                | AimResults() => false
                | AimStrip() => false
                | AimSettings() => false
                | AimMerge() => false
                | AimMenu() => false
                | AimList() => false
            ): bool
        in
            fold@(a);
            mouse
        end

(* ---- How far ---- *)

(* The whole steps of size in what is left of the last ones and by more; the rest stays for the next. *)
fun steps_taken(
    s: &App_record >> _,
    by: DragPos,
    size: [n:pos | n <= WINDOW_Y_MAX] int(n)
): WheelStep = let
    val whole = arith_add(s.touch.part, by)
    val back = whole < 0
    val far = (if back then arith_neg(whole) else whole): Int
    (* clamp: no finger goes further between two messages *)
    val far = min(max(0, far), PX_MAX_VALUE)
    val n = max(0, arith_ndiv(far, size))
    val rest = arith_nmod(far, size)
    val () = s.touch.part := (if back then arith_neg(rest) else rest)
    val n = min(n, STEPS_MOST)
in
    if back then arith_neg(n) else n
end

fun strip_pulled(s: &App_record >> _, n: WheelStep, x: Px, y: Px): void =
    if n = 0 then
        ()
    else let
        val dir = (if n < 0 then TabStepBack() else TabStepForward()): TabStep
        (* whether the strip had tabs out of sight *)
        val _ = wheel_strip(s, touch_pointer(x, y, BtnLeft()), dir)
    in
    end

fun end_pulled(s: &App_record >> _, f: !Font, r: !Rend, x: Px, y: Px, w: PxPos): void = let
    (* the finger may go any way from where it took the end *)
    val () = s.downx := ~1000
    val () = s.downy := ~1000
    val to_x = px_near(arith_add(x, s.touch.off_x))
    val to_y = px_near(arith_add(y, s.touch.off_y))
    val () = motion_editor_drag(s, f, r, to_x, to_y, w)
    val () = s.downx := ~1
    val () = s.downy := ~1
in
    font_set_px(f, s.fontpx)
end

(* A menu taller than the window goes with the finger, as far as shows its last row; an open submenu goes alone. *)
fun menu_place_pulled(
    top: PxSum,
    up: DragPos,
    tall: [t:nat | t <= 514] int(t),
    h: PxPos
): PxSum = let
    val least = min(4, h - tall - 4)
in
    if tall + 8 <= h then
        top
    else
        max(least, min(4, top - up))
end

fun menu_pulled(s: &App_record >> _, up: DragPos, h: PxPos): void = let
    val rows = menu_rows_of(s)
in
    if is_on(s.narrow) then let
        val by = steps_taken(s, up, 1)
    in
        sheet_scroll(s, by, h)
    end else if is_sub_none(s.menu_sub) then
        s.menuy := menu_place_pulled(s.menuy, up, menu_var_height(s.menu_var, rows), h)
    else
        s.menu_sub_y := menu_place_pulled(s.menu_sub_y, up, menu_sub_height(s.menu_sub, rows), h)
end

(* The page goes with the finger: down shows what is above. *)
fun pulled_to(s: &App_record >> _, f: !Font, r: !Rend, x: Px, y: Px, w: PxPos, h: PxPos): void = let
    val up = arith_sub(s.touch.y, y)
    val back = arith_sub(s.touch.x, x)
    val () = s.touch.x := x
    val () = s.touch.y := y
in
    case+ s.touch.aim of
    | AimNone() => ()
    | AimMouse() => ()
    | AimEnd() => end_pulled(s, f, r, x, y, w)
    | AimNote() => let
            val by = steps_taken(s, up, 1)
        in
            scroll_document(s, by)
        end
    | AimTree() => let
            (* the row that goes out of sight, or comes into it *)
            val passed = (
                if up > 0 then
                    s.treescroll
                else
                    arith_sub(s.treescroll, 1)
            ): Int
            val source = tree_source_for_view(s, passed)
            val row = tree_row_tall(s, source)
            val rows = steps_taken(s, up, row)
        in
            scroll_tree(s, rows, h)
        end
    | AimResults() => let
            val row = s.search_layout.rowHeight
            val rows = steps_taken(s, up, row)
        in
            scroll_search(s, rows)
        end
    | AimList() => let
            val by = steps_taken(s, up, 1)
        in
            list_scroll(s, by)
        end
    | AimMenu() => menu_pulled(s, up, h)
    | AimStrip() => let
            val tabs = steps_taken(s, back, TAB_PULL)
        in
            strip_pulled(s, tabs, x, y)
        end
    | AimSettings() => let
            val by = steps_taken(s, up, 1)
        in
            settings_scroll_by(s, by)
        end
    | AimMerge() => let
            val by = steps_taken(s, up, 1)
        in
            merge_scroll_by(s, by)
        end
end

(* The mouse's drag goes on; any other pull is done here. *)
fun pull_goes(a: !App, f: !Font, r: !Rend, x: Px, y: Px, w: PxPos, h: PxPos): bool =
    case+ a of
    | @APP(s) => let
            val mouse = (
                case+ s.touch.aim of
                | AimMouse() => true
                | AimNone() => false
                | AimEnd() => false
                | AimNote() => false
                | AimTree() => false
                | AimResults() => false
                | AimStrip() => false
                | AimSettings() => false
                | AimMerge() => false
                | AimMenu() => false
                | AimList() => false
            ): bool
            val () =
                if mouse then
                    ()
                else
                    pulled_to(s, f, r, x, y, w, h)
        in
            fold@(a);
            mouse
        end

fun pull_ends(a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = s.touch.aim := AimNone()
        in
            fold@(a)
        end

(* ---- A finger that lies ---- *)

fun holds_text(on: PointOn): bool =
    case+ on.what of
    | PointNothing() => true
    | PointLink() => true
    | PointTask() => false
    | PointEmbed() => false
    | PointImage() => false

(* The word under (x, y), or the selection as it was when the point is in it. *)
fun word_held(s: &App_record >> _, f: !Font, r: !Rend, x: Px, y: Px, w: PxPos): void = let
    val at = focused_page(s, f, r, w)
    val anchor = tabs_anchor(s.tabs, at.idx)
    val caret = tabs_caret(s.tabs, at.idx)
    (* why: written by the click walk only; nothing reads it here *)
    var hiti: int = 0
    val ts = s.tabs
    val () = s.tabs := TNil()
    val ts =
        tabs_click_oy(f, r, ts, at.idx, x, y, at.ox, at.oy, at.half, at.lh, s.scratch, Off, hiti)
    val under = tabs_caret(ts, at.idx)
    val inside =
        anchor <> caret andalso under >= min(anchor, caret) andalso under <= max(anchor, caret)
    val ts = (
        if inside then
            tabs_select_span(ts, at.idx, anchor, caret)
        else
            tabs_select_word_at(ts, at.idx, under)
    ): Tabs
    (* the keys go to the page now, though no keyboard comes up for it *)
    val () = s.editor_focused := On
    val () = s.cursor_pane := (
        if is_on(s.split) andalso is_on(s.focus) then
            1
        else
            0
    )
    val () = tabs_sync_cursor_focus(ts, true, at.idx)
    val ph = s.tabs
    val () = s.tabs := ts
    val () = pending_work_publish(tabs_free(ph))
in
    font_set_px(f, s.fontpx)
end

(* The press of the right button came first: it opened the menu and told what lies under the finger. *)
fun hold_selects(a: !App, f: !Font, r: !Rend, x: Px, y: Px, w: PxPos): void =
    case+ a of
    | @APP(s) => let
            val on_page =
                is_zone_editor(s.press_hit.zone)
                    andalso modal_is_none(app_modal(s))
                    andalso not(is_menu_none(s.menu))
                    andalso tabs_len(s.tabs) > 0
                    andalso y >= s.doc_top_y
            val () =
                if on_page andalso holds_text(s.press_on) then
                    word_held(s, f, r, x, y, w)
                else
                    ()
        in
            fold@(a)
        end

fun on_hold(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    x: Px,
    y: Px,
    w: PxPos,
    h: PxPos
): void = let
    val b = touch_pointer(x, y, BtnRight())
    val () = on_press(pf | a, p, f, r, b, w, h)
    val () = hold_selects(a, f, r, x, y, w)
in
    app_release(pf | a, b, w)
end

(* ---- Every gesture ---- *)

fun touch_seen(a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = s.touch.seen := On
        in
            fold@(a)
        end

fun text_sized(pf: !Ingress | a: !App, by: [d:int | ~2 <= d; d <= 2] int(d)): void =
    case+ a of
    | @APP(s) => let
            val () =
                if nothing_over_page(s) then
                    apply_doc_font_delta(pf | s, by)
                else
                    ()
        in
            fold@(a)
        end

fun on_pull(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    x: Px,
    y: Px,
    w: PxPos,
    h: PxPos
): void =
    if pull_begins(a, f, r, x, y, w, h) then
        on_press(pf | a, p, f, r, touch_pointer(x, y, BtnLeft()), w, h)
    else
        ()

fun on_pulled(pf: !Ingress | a: !App, f: !Font, r: !Rend, x: Px, y: Px, w: PxPos, h: PxPos): void =
    if pull_goes(a, f, r, x, y, w, h) then
        on_motion(pf | a, f, r, touch_spot(x, y), w)
    else
        ()

fun on_left(
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    x: Px,
    y: Px,
    w: PxPos,
    h: PxPos
): void = let
    val () =
        if pull_goes(a, f, r, x, y, w, h) then (
            app_release(pf | a, touch_pointer(x, y, BtnLeft()), w);
            on_motion(pf | a, f, r, touch_spot(~1, ~1), w)
        ) else
            ()
in
    pull_ends(a)
end

fun on_gesture(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    g: Gesture,
    w: PxPos,
    h: PxPos
): void = let
    val () = touch_seen(a)
in
    case+ g.kind of
    | GestureNone() => ()
    (* a press and a release of the left button *)
    | GestureTap() => ()
    | GestureHold() => on_hold(pf | a, p, f, r, g.x, g.y, w, h)
    | GesturePull() => on_pull(pf | a, p, f, r, g.x, g.y, w, h)
    | GesturePulled() => on_pulled(pf | a, f, r, g.x, g.y, w, h)
    | GestureLeft() => on_left(pf | a, f, r, g.x, g.y, w, h)
    | GestureWider() => text_sized(pf | a, 2)
    | GestureCloser() => text_sized(pf | a, ~2)
end
