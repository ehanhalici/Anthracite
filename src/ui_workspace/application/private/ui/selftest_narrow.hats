(* The layout of a narrow window (narrow.hats), pressed as a finger does it: the sidebar takes the window, the bar at the
   bottom opens the cards of the notes and the menu, the formats stand there while a keyboard makes the window lower, the
   settings are a list and then a page, the way back closes them one by one, and a wide window has again what it had. *)
macdef NARROW_TEST_W = 360
macdef NARROW_TEST_H = 700
(* The same window with a keyboard below it. *)
macdef NARROW_TEST_KEYS_H = 420
macdef NAMES_TEST_LONG =
    "names-vault/2026 yılı üçüncü çeyrek bütçe toplantısı notları ve alınan kararlar.md"

fun selftest_narrow_frame(
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    w: PxPos,
    h: PxPos
): void = let
    val () = rend_begin(r, w, h)
in
    app_draw(pf | a, f, r, w, h)
end

fun selftest_narrow_press_in(
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    x: Px,
    y: Px,
    h: PxPos
): void = let
    val b = selftest_click_pointer(x, y)
    val rest = app_press(pf | a, f, b, NARROW_TEST_W, h)
    val fx = app_press_rest(pf | a, f, r, b, NARROW_TEST_W, h, rest)
    val () = app_release(pf | a, b, NARROW_TEST_W)
in
    selftest_narrow_frame(pf | a, f, r, NARROW_TEST_W, h)
end

fun selftest_narrow_press(pf: !Ingress | a: !App, f: !Font, r: !Rend, x: Px, y: Px): void =
    selftest_narrow_press_in(pf | a, f, r, x, y, NARROW_TEST_H)

(* The middle of a button of the bar at the bottom. *)
fun selftest_narrow_tool(pf: !Ingress | a: !App, f: !Font, r: !Rend, place: BarPlace): void =
    selftest_narrow_press(pf | a, f, r, place * 60 + 30, NARROW_TEST_H - 24)

(* What the layout shows. *)
typedef NarrowSeen = @{
    narrow = bool,
    drawer = bool,
    split = bool,
    list = bool,
    menu = bool,
    settings = bool,
    notes = TabCount,
    active = TabIx
}

fun selftest_narrow_seen(a: !App): NarrowSeen =
    case+ a of
    | @APP(s) => let
            val seen = @{
                narrow = is_on(s.narrow),
                drawer = not(is_side_none(s.side)),
                split = is_on(s.split),
                list = is_on(s.list_open),
                menu = not(is_menu_none(s.menu)),
                settings = is_on(s.settings_open),
                notes = tabs_len(s.tabs),
                active = s.active
            }: NarrowSeen
            prval () = fold@(a)
        in
            seen
        end

fun selftest_narrow_searches(a: !App): bool =
    case+ a of
    | @APP(s) => let
            val searching = is_side_search(s.side)
            prval () = fold@(a)
        in
            searching
        end

fun selftest_narrow_told(label: string, ok: bool): bool = let
    val () = println!("event=narrow_layout case=", label, " ok=", ok)
in
    ok
end

(* The two pages and the sidebar go, and one page stays. *)
fun selftest_narrow_begins(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val () = selftest_narrow_frame(pf | a, f, r, 1000, NARROW_TEST_H)
    val wide = selftest_narrow_seen(a)
    val () = selftest_narrow_frame(pf | a, f, r, NARROW_TEST_W, NARROW_TEST_H)
    val seen = selftest_narrow_seen(a)
in
    selftest_narrow_told(
        "begins",
        not(wide.narrow)
            andalso wide.drawer
            andalso wide.split
            andalso seen.narrow
            andalso not(seen.drawer)
            andalso not(seen.split)
    )
end

(* The first button opens the sidebar and closes it; the choice below it changes what it shows. *)
fun selftest_narrow_drawer(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val () = selftest_narrow_press(pf | a, f, r, 24, 24)
    val opened = selftest_narrow_seen(a)
    val () = selftest_narrow_press(pf | a, f, r, 220, NARROW_TEST_H - 24)
    val searching = selftest_narrow_searches(a)
    val () = selftest_narrow_press(pf | a, f, r, 24, 24)
    val closed = selftest_narrow_seen(a)
in
    selftest_narrow_told("drawer", opened.drawer andalso searching andalso not(closed.drawer))
end

(* Two cards stand in a row, CARD_PITCH apart below the bar, which is UI_TOUCH_SIZE tall at this size of the text. *)
fun selftest_narrow_list(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val () = selftest_narrow_tool(pf | a, f, r, 4)
    val opened = selftest_narrow_seen(a)
    val () = selftest_narrow_press(pf | a, f, r, 240, 48 + 12 + 100)
    val second = selftest_narrow_seen(a)
    val () = selftest_narrow_tool(pf | a, f, r, 3)
    val made = selftest_narrow_seen(a)
    val () = selftest_narrow_tool(pf | a, f, r, 4)
    val () = selftest_narrow_press(pf | a, f, r, 154, 48 + CARD_GAP + CARD_PITCH + 20)
    val shut = selftest_narrow_seen(a)
    val () = selftest_narrow_press(pf | a, f, r, NARROW_TEST_W - 20, 20)
    val again = selftest_narrow_seen(a)
    val () = selftest_narrow_tool(pf | a, f, r, 4)
    val () = selftest_narrow_press(pf | a, f, r, 154, 48 + CARD_GAP + CARD_PITCH + 20)
    val () = selftest_narrow_press(pf | a, f, r, 20, 20)
    val left = selftest_narrow_seen(a)
in
    selftest_narrow_told(
        "list",
        opened.list
            andalso not(second.list)
            andalso second.active = 1
            andalso made.notes = 3
            andalso made.active = 2
            andalso not(made.list)
            andalso shut.notes = 2
            andalso shut.list
            andalso again.notes = 3
            andalso not(again.list)
            andalso left.notes = 2
            andalso not(left.list)
    )
end

fun selftest_card_pages{n:nat} .<n>. (pages: !CardPages(n), held: natLte(9)): natLte(9) =
    case+ pages of
    | CardPagesNil() => held
    | CardPagesCons(_, page, rest) => let
            val one = (
                case+ page of
                | CardPageNone() => 0
                | CardPageHeld(d, _, _) => if doc_nnodes(d) > 0 then 1 else 0
            ): natLt(2)
        in
            selftest_card_pages(rest, min(9, held + one))
        end

fun selftest_cards_held(a: !App): Nat =
    case+ a of
    | @APP(s) => let
            val held = selftest_card_pages(s.card_pages, 0)
            prval () = fold@(a)
        in
            held
        end

(* A long name takes its card whole and no more, a short one a line; the notes are read under short names while the cards
   are open. *)
fun selftest_narrow_cards(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    var name: Buf = buf_make(256)
    var seg: Buf = buf_make(64)
    val () = font_set_px(f, 18)
    val lh = font_line_h(f)
    val () = buffer_append_string(name, "kisa")
    var held_name: CardName = CardNameNone()
    val short = draw_card_head(f, r, name, held_name, 20, 60, 130, seg)
    val again = draw_card_head(f, r, name, held_name, 20, 60, 130, seg)
    val () =
        buffer_append_string(name, " ama sonra cok uzayan bir not adi ki kartin butun satirlarini ")
    val () = buffer_append_string(
        name,
        "doldurur ve yine de bitmez cunku daha da uzun yazilmis bir addir"
    )
    val long = draw_card_head(f, r, name, held_name, 20, 60, 130, seg)
    val () = card_name_free(held_name)
    val () = buf_free(seg)
    val () = buf_free(name)
    val () = selftest_narrow_tool(pf | a, f, r, 4)
    val () = selftest_narrow_frame(pf | a, f, r, NARROW_TEST_W, NARROW_TEST_H)
    val held = selftest_cards_held(a)
    val () = selftest_narrow_press(pf | a, f, r, 20, 20)
    val () = selftest_narrow_frame(pf | a, f, r, NARROW_TEST_W, NARROW_TEST_H)
    val left = selftest_cards_held(a)
    val () = println!(
        "event=note_cards short=",
        short,
        " long=",
        long,
        " lh=",
        lh,
        " held=",
        held,
        " left=",
        left
    )
in
    selftest_narrow_told(
        "cards",
        short = lh
            andalso again = short
            andalso long <= CARD_H - 2 * CARD_PAD
            andalso long + lh > CARD_H - 2 * CARD_PAD
            andalso held > 0
            andalso left = 0
    )
end

(* The note's menu closes on a press above it, and its last row closes the note's tab; the program's opens the settings. *)
fun selftest_narrow_menus(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val () = selftest_narrow_press(pf | a, f, r, NARROW_TEST_W - 20, 20)
    val note = selftest_narrow_seen(a)
    val () = selftest_narrow_press(pf | a, f, r, 100, 200)
    val shut = selftest_narrow_seen(a)
    val () = selftest_narrow_tool(pf | a, f, r, 5)
    val program = selftest_narrow_seen(a)
    val () = selftest_narrow_press(pf | a, f, r, 100, NARROW_TEST_H - 8 - 20)
    val settings = selftest_narrow_seen(a)
    val () = selftest_narrow_press(pf | a, f, r, 20, 20)
    val closed = selftest_narrow_seen(a)
in
    selftest_narrow_told(
        "menus",
        note.menu
            andalso not(shut.menu)
            andalso program.menu
            andalso settings.settings
            andalso not(settings.menu)
            andalso not(closed.settings)
    )
end

fun selftest_narrow_reads(a: !App): bool =
    case+ a of
    | @APP(s) => let
            val reads = is_view_read(s.viewmode)
            prval () = fold@(a)
        in
            reads
        end

(* The button beside the note's menu goes to the other view and back, and opens no menu. *)
fun selftest_narrow_view(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val before = selftest_narrow_reads(a)
    val x = NARROW_TEST_W - UI_TOUCH_SIZE - 24
    val () = selftest_narrow_press(pf | a, f, r, x, 24)
    val other = selftest_narrow_reads(a)
    val seen = selftest_narrow_seen(a)
    val () = selftest_narrow_press(pf | a, f, r, x, 24)
    val again = selftest_narrow_reads(a)
in
    selftest_narrow_told("view", before andalso not(other) andalso again andalso not(seen.menu))
end

(* The left edge and the width of a page as wide as the narrow window. *)
fun selftest_narrow_column(f: !Font, r: !Rend, view: ViewMode): @(ColumnX, PxPos) = let
    val () = font_set_px(f, 16)
    val look: PageLook = @{view = view, columns = TEXT_COLUMNS_DEFAULT}
in
    @(editor_colx(f, r, 0, NARROW_TEST_W, look), editor_colw(f, r, 0, NARROW_TEST_W, look))
end

(* A text that is read starts at the edge, with room for the fold arrow, and is as far from the other one. The one that is
   written keeps the room of its line numbers, and in a wide window a page as narrow has it in both views. *)
fun selftest_narrow_edge(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val () = selftest_narrow_frame(pf | a, f, r, 1000, NARROW_TEST_H)
    val @(wide, _) = selftest_narrow_column(f, r, ViewRead())
    val () = selftest_narrow_frame(pf | a, f, r, NARROW_TEST_W, NARROW_TEST_H)
    val @(written, _) = selftest_narrow_column(f, r, ViewEdit())
    val @(x, w) = selftest_narrow_column(f, r, ViewRead())
    val arrow = arrow_pos_x(f, r, x)
in
    selftest_narrow_told(
        "edge",
        x <= 20
            andalso arrow >= 0
            andalso x + w = NARROW_TEST_W - 16
            andalso written >= 60
            andalso wide = written
    )
end

fun selftest_narrow_text(a: !App, path: !Buf, want: string): bool =
    case+ a of
    | @APP(s) => let
            var text: Buf = buf_make(64)
            val held = tabs_copy_doc_text(s.tabs, path, text)
            val () = buf_terminate(text)
            val same = held = 1 andalso cstr_same(buf_cstr(text), want)
            val () = buf_free(text)
            prval () = fold@(a)
        in
            same
        end

fun selftest_narrow_writes(a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = s.active := 0
            val () = s.viewmode := ViewEdit()
            val () = s.editor_focused := On
            val () = s.list_open := Off
            prval () = fold@(a)
        in
        end

(* The first format makes the line a heading, the last one takes that back; without the keyboard there are no formats. *)
fun selftest_narrow_formats(pf: !Ingress | a: !App, f: !Font, r: !Rend, path: !Buf): bool = let
    val () = selftest_narrow_writes(a)
    val low = NARROW_TEST_KEYS_H
    val () = selftest_narrow_frame(pf | a, f, r, NARROW_TEST_W, low)
    val () = selftest_narrow_press_in(pf | a, f, r, 20, low - 20, low)
    val heading = selftest_narrow_text(a, path, "## bir\n")
    val () = selftest_narrow_press_in(pf | a, f, r, NARROW_TEST_W - 20, low - 20, low)
    val back = selftest_narrow_text(a, path, "bir\n")
    val () = selftest_narrow_tool(pf | a, f, r, 4)
    val cards = selftest_narrow_seen(a)
    val () = selftest_narrow_press(pf | a, f, r, 20, 20)
in
    selftest_narrow_told("formats", heading andalso back andalso cards.list)
end

(* The settings cover the window: the longest title and a stepper fit its width, a press on the fourth category of the list
   shows it, and the first button goes back to the list and then out. *)
fun selftest_narrow_settings(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool =
    case+ a of
    | @APP(s) => let
            val () = settings_open_window(s)
            val () = font_set_px(f, settings_font_px(s, NARROW_TEST_W, NARROW_TEST_H))
            val g = settings_geo(f, r, NARROW_TEST_W, NARROW_TEST_H)
            val fits =
                fit_text(f, r, "Kaydetme öncesi bekleme") <= g.cw
                    andalso step_minus_dx(g) >= 0
                    andalso g.btn_h >= UI_TOUCH_SIZE
                    andalso SETTINGS_TABS * SETTINGS_LIST_ROW <= g.ch
            val y = selftest_px(arith_add(g.nav_y, 3 * SETTINGS_LIST_ROW + 10), 0)
            val () = settings_press(pf | s, f, r, 100, y, NARROW_TEST_W, NARROW_TEST_H)
            val chosen = settings_tab_code(s.settings_tab) = 3 andalso is_on(s.settings_page)
            val () = settings_press(pf | s, f, r, 20, 20, NARROW_TEST_W, NARROW_TEST_H)
            val listed = is_off(s.settings_page) andalso is_on(s.settings_open)
            val () = settings_press(pf | s, f, r, 20, 20, NARROW_TEST_W, NARROW_TEST_H)
            val shut = is_off(s.settings_open)
            val () = s.settings_tab := SetGeneral
            val () = font_set_px(f, s.fontpx)
            prval () = fold@(a)
        in
            selftest_narrow_told("settings", fits andalso chosen andalso listed andalso shut)
        end

(* The merge window's two columns, headings and buttons fit the window. *)
fun selftest_narrow_merge(a: !App, f: !Font, r: !Rend): bool =
    case+ a of
    | @APP(s) => let
            val size = s.doc_fontpx
            val scale = opt_get(s.run, OptMergeScale)
            val fits = fit_merge(f, r, s, NARROW_TEST_W, NARROW_TEST_H, 18, 150)
            val () = s.doc_fontpx := size
            val () = s.run := opt_set(s.run, OptMergeScale, scale)
            val () = font_set_px(f, s.fontpx)
            prval () = fold@(a)
        in
            selftest_narrow_told("merge", fits)
        end

fun back_code(step: BackStep): Nat =
    case+ step of
    | BackMenu() => 0
    | BackEscape() => 1
    | BackList() => 2
    | BackDrawer() => 3
    | BackNote() => 4
    | BackLeave() => 5
    | BackName() => 6

(* Menu, cards, sidebar, note, and then nothing is left. *)
fun selftest_narrow_back(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val () = selftest_narrow_tool(pf | a, f, r, 5)
    val menu = back_code(app_back(pf | a)) = back_code(BackMenu())
    val () = selftest_narrow_tool(pf | a, f, r, 4)
    val list = back_code(app_back(pf | a)) = back_code(BackList())
    val () = selftest_narrow_press(pf | a, f, r, 24, 24)
    val drawer = back_code(app_back(pf | a)) = back_code(BackDrawer())
    val note = back_code(app_back(pf | a)) = back_code(BackNote())
    val seen = selftest_narrow_seen(a)
    val leaves = back_code(app_back(pf | a)) = back_code(BackLeave())
in
    selftest_narrow_told(
        "back",
        menu
            andalso list
            andalso drawer
            andalso note
            andalso seen.notes = 1
            andalso not(seen.list)
            andalso not(seen.drawer)
            andalso leaves
    )
end

(* The sidebar is there again; two pages need two notes, and one is left. *)
fun selftest_narrow_ends(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val () = selftest_narrow_frame(pf | a, f, r, 1000, NARROW_TEST_H)
    val seen = selftest_narrow_seen(a)
in
    selftest_narrow_told("ends", not(seen.narrow) andalso seen.drawer)
end

(* ---- Names too long for a line ---- *)

fun selftest_name_opened(a: !App): bool =
    case+ a of
    | @APP(s) => let
            val opened = is_on(s.name_open)
            prval () = fold@(a)
        in
            opened
        end

fun selftest_names_show(a: !App, i: TabIx): void =
    case+ a of
    | @APP(s) => let
            val () = s.active := i
            prval () = fold@(a)
        in
        end

(* A press on a cut name opens it, the next press or the way back closes it; a name the bar shows whole does not open. *)
fun selftest_names_bar(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val () = selftest_names_show(a, 0)
    val () = selftest_narrow_press(pf | a, f, r, 170, 24)
    val opened = selftest_name_opened(a)
    val () = selftest_narrow_press(pf | a, f, r, 170, 300)
    val shut = not(selftest_name_opened(a))
    val () = selftest_narrow_press(pf | a, f, r, 170, 24)
    val back = back_code(app_back(pf | a)) = back_code(BackName())
    val gone = not(selftest_name_opened(a))
    val () = selftest_names_show(a, 1)
    val () = selftest_narrow_press(pf | a, f, r, 170, 24)
    val short = not(selftest_name_opened(a))
in
    selftest_narrow_told("whole_name", opened andalso shut andalso back andalso gone andalso short)
end

(* Under a finger the tree goes by pixels: within the first row, back no further than its top, on no further than the end of
   the last row at the end of the page. *)
fun selftest_tree_pulled(s: &App_record >> _, f: !Font, tall: TreeTall, h: PxSumPos): bool = let
    val top = tree_top_y_of(s)
    val () = tree_pulled(s, f, 10, h)
    val within = s.treescroll = 0 andalso tree_past_px(s) = 10
    val same = tree_source_at_y(s, arith_add(top, arith_sub(tall, 11)))
    val next = tree_source_at_y(s, arith_add(top, arith_sub(tall, 10)))
    val () = tree_pulled(s, f, ~300, h)
    val back = s.treescroll = 0 andalso tree_past_px(s) = 0
    val () = tree_pulled(s, f, 3000, h)
    val room = tree_room(s, h)
    val last = tree_place_above(s, 2, room)
    val px = tree_past_px(s)
    val ends = s.treescroll = last.view andalso px = last.px
    val () = println!("event=tree_pulled view=", last.view, " px=", px)
    val () = tree_pulled(s, f, ~3000, h)
in
    within andalso same = 0 andalso next = 1 andalso back andalso ends andalso px > 0
end

(* The first row takes the lines of its name, and a press anywhere on it is one on it; the last row can be scrolled to
   the top of a page too short for both. *)
fun selftest_names_rows(pf: !Ingress | a: !App, f: !Font, r: !Rend): bool = let
    val () = selftest_narrow_press(pf | a, f, r, 24, 24)
    val ok =
        case+ a of
        | @APP(s) => let
                val top = tree_top_y_of(s)
                val tall = tree_row_tall(s, 0)
                val lines = tree_row_lines(s, 0)
                val one = tree_row_lines(s, 1)
                val last = tree_source_at_y(s, arith_add(top, arith_sub(tall, 1)))
                val next = tree_source_at_y(s, arith_add(top, tall))
                val fits = not(tree_overflows(s, NARROW_TEST_H))
                val short = arith_add(arith_add(top, tall), UI_TOUCH_SIZE + 10)
                val pulled = selftest_tree_pulled(s, f, tall, short)
                val () = tree_scroll_to(s, 9, short)
                val scrolled = s.treescroll
                val () = tree_scroll_to_show(s, 0, short)
                val () = tree_show_wanted(s, f, short)
                val shown = s.treescroll
                val () = println!(
                    "event=long_names lines=",
                    lines,
                    " tall=",
                    tall,
                    " scrolled=",
                    scrolled
                )
                prval () = fold@(a)
            in
                lines > 1
                    andalso one = 1
                    andalso tall > UI_TOUCH_SIZE
                    andalso last = 0
                    andalso next = 1
                    andalso fits
                    andalso pulled
                    andalso scrolled = 1
                    andalso shown = 0
            end
in
    selftest_narrow_told("long_rows", ok)
end

fun selftest_long_names(pf: !Ingress | f: !Font, r: !Rend, root: string): bool = let
    val () = selftest_scroll_dir(pf | root, "names-vault")
    val () = selftest_scroll_note(pf | root, NAMES_TEST_LONG)
    val () = selftest_scroll_note(pf | root, "names-vault/kisa.md")
    val tabs = app_tabs_open(pf | TNil(), need_path_in(root, NAMES_TEST_LONG))
    val tabs = app_tabs_open(pf | tabs, need_path_in(root, "names-vault/kisa.md"))
    var app = APP(selftest_app_make(pf | need_path_in(root, "names-vault"), tabs, ViewRead()))
    val () = selftest_narrow_frame(pf | app, f, r, NARROW_TEST_W, NARROW_TEST_H)
    val bar = selftest_names_bar(pf | app, f, r)
    val rows = selftest_names_rows(pf | app, f, r)
    val+ ~APP(s) = app
    val () = selftest_search_release(s)
in
    bar andalso rows
end

fun selftest_narrow(pf: !Ingress | r: !Rend, root: string): natLte(1) = let
    val () = selftest_scroll_dir(pf | root, "narrow-vault")
    val () = selftest_peek_text(pf | root, "narrow-vault/bir.md", "bir\n")
    val () = selftest_peek_text(pf | root, "narrow-vault/iki.md", "iki\n")
    val tabs = app_tabs_open(pf | TNil(), need_path_in(root, "narrow-vault/bir.md"))
    val tabs = app_tabs_open(pf | tabs, need_path_in(root, "narrow-vault/iki.md"))
    var state: App_record =
        selftest_app_make(pf | need_path_in(root, "narrow-vault"), tabs, ViewRead())
    val () = state.split := On
    val () = state.righti := 1
    val () = buffer_clear(state.tab_pane)
    val () = buf_push(state.tab_pane, 0)
    val () = buf_push(state.tab_pane, 1)
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
    var app = APP(state)
    val path = need_path_in(root, "narrow-vault/bir.md")
    val begins = selftest_narrow_begins(pf | app, f, r)
    val drawer = selftest_narrow_drawer(pf | app, f, r)
    val list = selftest_narrow_list(pf | app, f, r)
    val cards = selftest_narrow_cards(pf | app, f, r)
    val menus = selftest_narrow_menus(pf | app, f, r)
    val view = selftest_narrow_view(pf | app, f, r)
    val edge = selftest_narrow_edge(pf | app, f, r)
    val formats = selftest_narrow_formats(pf | app, f, r, path)
    val settings = selftest_narrow_settings(pf | app, f, r)
    val merge = selftest_narrow_merge(app, f, r)
    val back = selftest_narrow_back(pf | app, f, r)
    val ends = selftest_narrow_ends(pf | app, f, r)
    val () = buf_free(path)
    val names = selftest_long_names(pf | f, r, root)
    val () = font_close(f, r)
    val+ ~APP(s) = app
    val () = selftest_search_release(s)
in
    if native
        andalso begins
        andalso drawer
        andalso list
        andalso cards
        andalso menus
        andalso view
        andalso edge
        andalso formats
        andalso settings
        andalso merge
        andalso back
        andalso ends
        andalso names
    then
        1
    else
        0
end
