(* The application's pointer path without a display: app_press, app_release, app_wheel and
   app_motion change the state with no X platform (Plat) and no renderer (Rend) and name what
   they leave to the renderer (PressRest, MotionRest). The cases walk the file tree the way a
   user does: a press on the rename field's own row, a press on another row that opens its
   note, the wheel over the tree and Ctrl with the wheel over the note, a drag of the sidebar's
   divider; then the presses whose hit tests measure text (the tab bar, the editor, the tree's
   context menu) are left to the renderer with the state untouched; last, with sixteen tabs open,
   the wheel and the back arrow scroll the tab strip.

   Each step is checked twice: the state it leaves (app_text, app_view) and the rest it
   names. Expected numbers come from the fixture's default settings and the tree's geometry
   (app_view: the tree's top and row height, the sidebar's width). A failed case prints its name. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "./../support/test_bytes.hats"
staload "mem.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "os/fs.sats"
staload "os/fs_buf.sats"
staload "os/selftest_fixture.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_platform/input.sats"
staload "foundation/pixel.sats"
staload "data_font/resources/font.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/application/ui.sats"
staload "core_runtime/text_engine_startup.sats"
#include "support/test_text_scan.hats"

(* The window the events come from. *)
macdef WIN_W = 1100
macdef WIN_H = 720

(* The tree's rows: alpha.md, beta.md, then the filler notes that make it longer than a page. *)
macdef ALPHA_ROW = 0
macdef BETA_ROW = 1
macdef FILLER_NOTES = 40

(* ---- Pointer events ------------------------------------------------------------------ *)

fun no_mods(): Mods = @{ctrl = false, shift = false, alt = false}

fun ctrl_mods(): Mods = @{ctrl = true, shift = false, alt = false}

(* The cases place the pointer at points read from the view (plain ints); ingress admits a point
   only within PX_MAX of the window, so a case point outside it stops the test. *)
fun case_px(v0: int): Px = let
    val v = airlock_int(v0)
in
    if v >= PX_MIN_VALUE then (
        if v <= PX_MAX_VALUE then
            v
        else
            exit_errmsg(1, "mouse_event: point beyond PX_MAX\n")
    ) else
        exit_errmsg(1, "mouse_event: point beyond PX_MAX\n")
end

fun pointer(btn: Btn, x: int, y: int): Pointer =
    @{btn = btn, x = case_px(x), y = case_px(y), mods = no_mods()}

fun spot(x: int, y: int): Spot = @{x = case_px(x), y = case_px(y), mods = no_mods()}

(* ---- Checks ---------------------------------------------------------------------------- *)

fun expect(name: string, ok: bool): int =
    if ok then
        0
    else let
        val () = println!("event=mouse_event case=", name, " status=failed")
    in
        1
    end

fun press_rest_code(r: PressRest): int =
    case+ r of
    | PressDone() => 0
    | PressDialog() => 1
    | PressMenu() => 2
    | PressTabs() => 3
    | PressSidebar() => 4
    | PressSidebarSort() => 5

fun motion_rest_code(r: MotionRest): int =
    case+ r of
    | MotionDone() => 0
    | MotionMenu() => 1
    | MotionDrag() => 2

(* A press; 1 when it does not leave the expected rest. *)
fun press(pf: !Ingress | a: !App, f: !Font, b: Pointer, want: PressRest, name: string): int = let
    val got = app_press(pf | a, f, b, WIN_W, WIN_H)
    val same = ieq(press_rest_code(got), press_rest_code(want))
    val () =
        if same then
            ()
        else
            println!("event=mouse_event case=", name, " rest=", press_rest_code(got))
in
    expect(name, same)
end

(* A motion; 1 when it does not leave the expected rest. *)
fun motion(pf: !Ingress | a: !App, m: Spot, want: MotionRest, name: string): int = let
    val got = app_motion(pf | a, m, WIN_W)
in
    expect(name, ieq(motion_rest_code(got), motion_rest_code(want)))
end

(* The numbers of the state a case checks. *)
datatype Number =
    | ActiveTab
    | TreeSelection
    | TreeScroll
    | SidebarWidth
    | DocFontPx
    | TreeTop
    | TreeRowHeight
    | TabFirst

fun number_of(a: !App, which: Number): int = let
    val v = app_view(a)
in
    case+ which of
    | ActiveTab() => v.active_tab
    | TreeSelection() => v.tree_selection
    | TreeScroll() => v.tree_scroll
    | SidebarWidth() => v.sidebar_width
    | DocFontPx() => v.doc_font_px
    | TreeTop() => v.tree_top
    | TreeRowHeight() => v.tree_row_height
    | TabFirst() => v.tab_first
end

fun number_matches(got: int, n: int, name: string): bool = let
    val same = ieq(got, n)
    val () =
        if same then
            ()
        else
            println!("event=mouse_event case=", name, " number=", got, " expected=", n)
in
    same
end

(* 1 when the number is not n; the number found is printed with the case. *)
fun number_is(a: !App, which: Number, n: int, name: string): int =
    expect(name, number_matches(number_of(a, which), n, name))

fun is_text(b: !Buf, s: string): bool =
    case+ strlen_of(s) of
    | ~StrlenFits(n) => ieq(buf_len(b), n) andalso (ieq(n, 0) orelse test_text_token_is(b, 0, n, s))
    | ~StrlenTooLong() => false

(* Whether b holds s; when not, the text found is printed with the case. *)
fun text_matches(b: !Buf, s: string, name: string): bool = let
    val same = is_text(b, s)
    val () =
        if same then
            ()
        else
            println!("event=mouse_event case=", name, " text=", buffer_c_string(b), " expected=", s)
in
    same
end

(* 1 when the text is not s. *)
fun text_is(a: !App, which: AppText, s: string, name: string): int = let
    var out = buf_make(16)
    val () = app_text(a, which, out)
    val same = text_matches(out, s, name)
    val () = buf_free(out)
in
    expect(name, same)
end

(* The middle of the tree's row (counted from the first shown row) at x. *)
fun row_y(a: !App, row: int): int = let
    val top = number_of(a, TreeTop)
    val rh = number_of(a, TreeRowHeight)
in
    ((top + (row * rh)) + (rh / 2))
end

(* A point inside the sidebar, left of its scroll bar. *)
fun side_x(a: !App): int = number_of(a, SidebarWidth) / 3

(* ---- The cases --------------------------------------------------------------------------- *)

(* The rename field of alpha.md is open: a press on its own row leaves it open; a press on
   beta.md's row closes it, selects the row and opens the note. The release ends the press. *)
fun tree_row_click(pf: !Ingress | a: !App, f: !Font): int = let
    val () = app_tree_rename_begin(pf | a, ALPHA_ROW)
    val opened = text_is(a, AppTextPrompt, "alpha", "rename_opens_with_name")
    val x = side_x(a)
    val own_row = press(
        pf | a,
        f,
        pointer(BtnLeft, x, row_y(a, ALPHA_ROW)),
        PressDone,
        "rename_row_press_done"
    )
    val () = app_release(pf | a, pointer(BtnLeft, x, row_y(a, ALPHA_ROW)), WIN_W)
    val kept = text_is(a, AppTextPrompt, "alpha", "rename_row_press_keeps_field")
    val other =
        press(pf | a, f, pointer(BtnLeft, x, row_y(a, BETA_ROW)), PressSidebar, "row_press_sidebar")
    val selected = number_is(a, TreeSelection, BETA_ROW, "row_press_selects_row")
    val closed = text_is(a, AppTextPrompt, "", "row_press_closes_rename")
    val note = text_is(a, AppTextNote, "beta\n", "row_press_opens_note")
    val () = app_release(pf | a, pointer(BtnLeft, x, row_y(a, BETA_ROW)), WIN_W)
    val still = number_is(a, TreeSelection, BETA_ROW, "row_release_keeps_selection")
in
    opened + own_row + kept + other + selected + closed + note + still
end

(* The wheel over the tree moves its first shown row by the setting's rows, never above the
   first row; Ctrl with the wheel over the note changes its font size by two pixels. *)
fun wheel_scroll(pf: !Ingress | a: !App): int = let
    val x = side_x(a)
    val y = row_y(a, 2)
    val () = app_wheel(pf | a, pointer(BtnWheelDown, x, y), WIN_H)
    val down = number_is(a, TreeScroll, 3, "wheel_down_scrolls_tree")
    val () = app_wheel(pf | a, pointer(BtnWheelDown, x, y), WIN_H)
    val down2 = number_is(a, TreeScroll, 6, "wheel_down_again")
    val () = app_wheel(pf | a, pointer(BtnWheelUp, x, y), WIN_H)
    val up = number_is(a, TreeScroll, 3, "wheel_up_scrolls_back")
    val () = app_wheel(pf | a, pointer(BtnWheelUp, x, y), WIN_H)
    val () = app_wheel(pf | a, pointer(BtnWheelUp, x, y), WIN_H)
    val top = number_is(a, TreeScroll, 0, "wheel_up_stops_at_first_row")
    val px = number_of(a, DocFontPx)
    val note_x = number_of(a, SidebarWidth) + 200
    val grow = @{btn = BtnWheelUp, x = case_px(note_x), y = 300, mods = ctrl_mods()}: Pointer
    val () = app_wheel(pf | a, grow, WIN_H)
    val larger = number_is(a, DocFontPx, px + 2, "ctrl_wheel_up_enlarges_note")
    val shrink = @{btn = BtnWheelDown, x = case_px(note_x), y = 300, mods = ctrl_mods()}: Pointer
    val () = app_wheel(pf | a, shrink, WIN_H)
    val back = number_is(a, DocFontPx, px, "ctrl_wheel_down_restores_note")
    val tree = number_is(a, TreeScroll, 0, "ctrl_wheel_leaves_tree")
in
    down + down2 + up + top + larger + back + tree
end

(* A press on the sidebar's divider, a motion and a release: the sidebar takes the pointer's
   x as its width; a motion after the release changes nothing. *)
fun divider_drag(pf: !Ingress | a: !App, f: !Font): int = let
    val w0 = number_of(a, SidebarWidth)
    val y = row_y(a, 3)
    val grab = press(pf | a, f, pointer(BtnLeft, w0, y), PressDone, "divider_press_done")
    val moved = motion(pf | a, spot(w0 + 40, y), MotionDone, "divider_motion_done")
    val wider = number_is(a, SidebarWidth, w0 + 40, "divider_drag_widens")
    val () = app_release(pf | a, pointer(BtnLeft, w0 + 40, y), WIN_W)
    val kept = number_is(a, SidebarWidth, w0 + 40, "divider_release_keeps_width")
    val after = motion(pf | a, spot(w0 + 80, y), MotionDone, "motion_after_release_done")
    val same = number_is(a, SidebarWidth, w0 + 40, "motion_after_release_no_resize")
in
    grab + moved + wider + kept + after + same
end

(* The tab bar's and the editor's hit tests measure text, so their presses are left to the
   renderer and the shown tab does not change before it; a right press on a tree row leaves
   the tree's menu (placed at its measured width). *)
fun measured_presses(pf: !Ingress | a: !App, f: !Font): int = let
    val active = number_of(a, ActiveTab)
    val note_x = number_of(a, SidebarWidth) + 60
    val bar = press(pf | a, f, pointer(BtnLeft, note_x, 4), PressTabs, "tab_bar_left_to_renderer")
    val () = app_release(pf | a, pointer(BtnLeft, note_x, 4), WIN_W)
    val same = number_is(a, ActiveTab, active, "tab_bar_press_keeps_tab")
    val editor =
        press(pf | a, f, pointer(BtnLeft, note_x, 400), PressTabs, "editor_left_to_renderer")
    val () = app_release(pf | a, pointer(BtnLeft, note_x, 400), WIN_W)
    val note = text_is(a, AppTextNote, "beta\n", "editor_press_keeps_note")
    val x = side_x(a)
    val menu = press(
        pf | a,
        f,
        pointer(BtnRight, x, row_y(a, ALPHA_ROW)),
        PressSidebar,
        "tree_menu_left_to_renderer"
    )
    val () = app_release(pf | a, pointer(BtnRight, x, row_y(a, ALPHA_ROW)), WIN_W)
    val sel = number_is(a, TreeSelection, BETA_ROW, "right_press_keeps_selection")
in
    bar + same + editor + note + menu + sel
end

(* Ctrl+T, left times: as many new empty tabs. *)
fun new_tabs{n:nat} .<n>. (pf: !Ingress | a: !App, f: !Font, left: int(n)): void =
    if left = 0 then
        ()
    else let
        val k = KeyPressOf(116, Some_vt(116), ctrl_mods())
        val text = buf_index_open(buf_make(1))
        (* a new tab asks nothing of the shell *)
        val _ = app_key(pf | a, f, k, text)
        val () = bufn_free(text)
        val () = key_press_free(k)
    in
        new_tabs(pf | a, f, left - 1)
    end

(* Sixteen tabs overflow the tab strip (it starts at the sidebar's edge and ends before the mode
   button): the wheel over it scrolls it one tab a notch, never before the first tab, and a press on
   its back arrow (the strip's first 20 pixels) one tab back; a wheel left of the strip leaves it. *)
fun tab_strip_scroll(pf: !Ingress | a: !App, f: !Font): int = let
    val () = new_tabs(pf | a, f, 15)
    val start = number_is(a, TabFirst, 0, "strip_starts_at_first_tab")
    val x0 = number_of(a, SidebarWidth)
    val over = x0 + 100
    val () = app_wheel(pf | a, pointer(BtnWheelDown, over, 4), WIN_H)
    val one = number_is(a, TabFirst, 1, "strip_wheel_down_one_tab")
    val () = app_wheel(pf | a, pointer(BtnWheelDown, over, 4), WIN_H)
    val two = number_is(a, TabFirst, 2, "strip_wheel_down_again")
    val () = app_wheel(pf | a, pointer(BtnWheelUp, over, 4), WIN_H)
    val back = number_is(a, TabFirst, 1, "strip_wheel_up_one_tab")
    val arrow_x = x0 + 5
    val arrow =
        press(pf | a, f, pointer(BtnLeft, arrow_x, 4), PressTabs, "strip_arrow_press_tabs_rest")
    val () = app_release(pf | a, pointer(BtnLeft, arrow_x, 4), WIN_W)
    val arrowed = number_is(a, TabFirst, 0, "strip_back_arrow_one_tab")
    val again = press(pf | a, f, pointer(BtnLeft, arrow_x, 4), PressTabs, "strip_arrow_press_again")
    val () = app_release(pf | a, pointer(BtnLeft, arrow_x, 4), WIN_W)
    val stays = number_is(a, TabFirst, 0, "strip_back_arrow_stops_at_first")
    val () = app_wheel(pf | a, pointer(BtnWheelUp, over, 4), WIN_H)
    val top = number_is(a, TabFirst, 0, "strip_wheel_up_stops_at_first")
    val () = app_wheel(pf | a, pointer(BtnWheelDown, 50, 4), WIN_H)
    val outside = number_is(a, TabFirst, 0, "strip_wheel_left_of_strip_leaves_it")
in
    start + one + two + back + arrow + arrowed + again + stays + top + outside
end

fun cases(pf: !Ingress | a: !App, f: !Font): int = let
    val click = tree_row_click(pf | a, f)
    val wheel = wheel_scroll(pf | a)
    val drag = divider_drag(pf | a, f)
    val measured = measured_presses(pf | a, f)
    val strip = tab_strip_scroll(pf | a, f)
in
    click + wheel + drag + measured + strip
end

(* ---- The vault and the application ------------------------------------------------ *)

(* The configuration is the fixture's (selftest_fixture_open sets ANTHRACITE_CONFIG_DIR when it
   is not set); a configuration from outside would be written by the session, so it is refused. *)
fun own_config(root: string): bool = ieq(c_strcmp(c_getenv("ANTHRACITE_CONFIG_DIR"), root), 0)

fun line_with(s: string): Buf = let
    var b = buf_make(16)
    val () = buffer_append_string(b, s)
in
    b
end

(* One note named name in the vault, holding text; 1 when it could not be written. *)
fun write_note(vault: !Buf, name: string, text: string): int = let
    val note = selftest_fixture_path(buf_cstr(vault), name)
    val body = line_with(text)
    val written = fs_write_buf(buf_cstr(note), body, buf_len(body))
    val () = buf_free(body)
    val () = buf_free(note)
in
    if ieq(written, 1) then 0 else 1
end

(* n01.md .. the filler notes, two digits each, left of them still to write from number k on;
   failed plus the count of notes that could not be written. *)
fun write_fillers{n:nat} .<n>. (vault: !Buf, left: int(n), k: int, failed: int): int =
    if left = 0 then
        failed
    else let
        var name = buf_make(8)
        val () = buffer_append_string(name, "n")
        val () = buf_push(name, test_byte(48 + (k / 10)))
        val () = buf_push(name, test_byte(48 + (k % 10)))
        val () = buffer_append_string(name, ".md")
        val missed = write_note(vault, buffer_c_string(name), "filler\n")
        val () = buf_free(name)
    in
        write_fillers(vault, left - 1, k + 1, failed + missed)
    end

fun make_vault(root: string): Buf = let
    val vault = selftest_fixture_path(root, "vault")
    val made = fs_mkdir(buf_cstr(vault))
    val () =
        if ieq(made, 0) then
            ()
        else
            println!("event=mouse_event status=failed reason=mkdir")
    val failed =
        write_note(vault, "alpha.md", "alpha\n")
            + write_note(vault, "beta.md", "beta\n")
            + write_fillers(vault, FILLER_NOTES, 1, 0)
    val () =
        if ieq(failed, 0) then
            ()
        else
            println!("event=mouse_event status=failed reason=vault")
in
    vault
end

fun run(pf: !Ingress | root: string): int = let
    val vault = make_vault(root)
    val a = app_open(pf | buf_cstr(vault))
    val f = font_open()
    val ready = engine_ready(workspace_font_start(pf | f))
    val errors = (
        if ready then
            cases(pf | a, f)
        else
            expect("text_engine", false)
    ): int
    val () = font_free(f)
    val () = app_free(pf | a)
    val () = buf_free(vault)
in
    errors
end

implement main0() = let
    val (pf | ()) = ingress_open()
    var root: Buf = buf_make(1)
    val opened = selftest_fixture_open(root)
    val errors = (
        if not(opened) then
            expect("fixture", false)
        else if not(own_config(buf_cstr(root))) then
            expect("config_dir_is_the_fixture", false)
        else
            run(pf | buf_cstr(root))
    ): int
    val () = buf_free(root)
    prval () = ingress_close(pf)
    val () = println!("event=mouse_event_contracts errors=", errors)
in
    if errors > 0 then exit(1) else ()
end
