(* The menu of a text as a sheet (sheet.hats) in the window of selftest_session_place.hats: a selection it would hide stands
   above it, in the middle of the note and at its very end, and the note is back where it was once the sheet is gone. *)

(* The bytes of a line of that note. *)
macdef SHEET_TEST_LINE = 83

typedef SheetSeen = @{
    first = Px,
    last = Px,
    top = Px,
    bottom = Px,
    scroll = DocY
}

fun selftest_sheet_seen(s: &App_record >> _, f: !Font, r: !Rend): SheetSeen = let
    val at = focused_page(s, f, r, PLACE_TEST_W)
    val ends = page_selection_ends(s, f, r, at)
    val () = font_set_px(f, s.fontpx)
    val g = sheet_geo(s, PLACE_TEST_H)
in
    @{
        first = px_near(ends.first.y),
        last = px_near(arith_add(px_near(ends.last.y), min(ends.last.row, 4096))),
        top = px_near(at.oy),
        bottom = g.top,
        scroll = tabs_get_scroll(s.tabs, 0)
    }
end

(* The note scrolled so that the selection ends just above the bar at the bottom. The rows that come into sight then are laid
   out for the first time and may move it, so this is done twice. *)
fun selftest_sheet_low{n:nat | n <= 2} .<n>. (
    pf: !Ingress | left: int(n),
    s0: App_record,
    f: !Font,
    r: !Rend
): App_record = let
    val drawn = selftest_place_drawn(pf | s0, f, r)
in
    if left = 0 then
        drawn
    else let
        var s: App_record = drawn
        val seen = selftest_sheet_seen(s, f, r)
        val scroll = seen.scroll
        val down = llint_of_int(arith_sub(seen.last, PLACE_TEST_H - UI_TOUCH_SIZE - 4))
        val to = (
            if scroll > SHEET_NOTE_MAX then
                0LL
            else
                scroll + down
        ): DocYD
        val ts = s.tabs
        val () = s.tabs := tabs_set_scroll(ts, 0, to)
    in
        selftest_sheet_low(pf | left - 1, s, f, r)
    end
end

(* A word of the line is selected and lies low; then the menu comes and goes. *)
fun selftest_sheet_at(
    pf: !Ingress | s0: App_record,
    f: !Font,
    r: !Rend,
    line: natLt(300),
    ok: &bool? >> bool
): App_record = let
    var s: App_record = s0
    val at = line * SHEET_TEST_LINE
    val ts = s.tabs
    val () = s.tabs := tabs_select_span(ts, 0, at + 4, at + 9)
    var s2: App_record = selftest_sheet_low(pf | 2, s, f, r)
    val low = selftest_sheet_seen(s2, f, r)
    val () = sheet_begin(s2, MenuVarEditText)
    var s3: App_record = selftest_place_drawn(pf | s2, f, r)
    val up = selftest_sheet_seen(s3, f, r)
    val () = s3.menu := MenuNone
    var s4: App_record = selftest_place_drawn(pf | s3, f, r)
    val back = selftest_sheet_seen(s4, f, r)
    val () = println!(
        "event=sheet_note line=",
        line,
        " low=",
        low.last,
        " up=",
        up.first,
        "..",
        up.last,
        " page=",
        up.top,
        "..",
        up.bottom,
        " scroll=",
        low.scroll,
        " back=",
        back.scroll,
        " again=",
        back.last
    )
    val () =
        ok :=
            low.last > up.bottom
                andalso up.first >= up.top
                andalso up.last <= up.bottom
                andalso px_apart(arith_sub(up.first, up.top), arith_sub(up.bottom, up.last)) <= 4
                andalso back.last = low.last
in
    s4
end

fun selftest_sheet(pf: !Ingress | r: !Rend, root: string): natLte(1) = let
    val () = selftest_scroll_dir(pf | root, "sheet-vault")
    val path = need_path_in(root, "sheet-vault/uzun.md")
    var text = buf_make(1024)
    val () = selftest_place_text(300, text)
    val wrote = app_write_text(pf | path, text)
    val () = buf_free(text)
    val vault = need_path_in(root, "sheet-vault")
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
    val tabs = app_tabs_open(pf | TNil(), path)
    var s0: App_record = selftest_app_make(pf | vault, tabs, ViewEdit())
    val () = s0.side := SideNone
    val s1 = selftest_place_settled(pf | 1000, s0, f, r)
    var middle: bool
    val s2 = selftest_sheet_at(pf | s1, f, r, 150, middle)
    var last: bool
    val s3 = selftest_sheet_at(pf | s2, f, r, 299, last)
    val s4 = selftest_place_settled(pf | 1000, s3, f, r)
    val () = font_close(f, r)
    val () = selftest_search_release(s4)
in
    if native andalso wrote = 1 andalso middle andalso last then
        1
    else
        0
end
