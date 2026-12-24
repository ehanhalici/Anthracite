staload "core_runtime/work_publish.sats"
(* Usage: caret_follow_contracts DIR WRAP_LINE HEADING_LINE IMAGE_LINE FOLD_LINE
   (caret_follow_driver.py writes DIR/small.md, short.md, large.md, embeds.md, hedef.md and resim.png.)
   Keyboard caret motions and text edits, run the way a key runs them (tabs_source_edit,
   tabs_visual_vertical, then tabs_page / tabs_cmd / tabs_ins) and drawn the way a frame of the
   program draws the pane (draw_focus, the shell answering what it asked), must leave the
   caret's visual row fully inside the pane, scrolled the least: unchanged when the row was
   already inside the view before the key, else with the row on the nearer edge.
   - every motion (left/right across line ends, up/down, line start/end, word, page, document
     start/end and their select variants) from a caret at the top, middle and bottom of the
     view and above and below it, at the start and the end of its line;
   - every edit kind (insert, backspace, delete, newline, undo, redo, the context menu's cut)
     from the same places;
   - the same motions with a heading section folded, and in a narrow pane;
   - a wrapped paragraph: down from its first row onto its second row scrolls one row (a follow
     of the logical line would not move);
   - the heading with a top pad and the tall image line above the caret;
   - a wheel scroll away from the caret is kept (also with a key in the same batch); a click
     on a partly shown row does not scroll;
   - a note shorter than the pane never scrolls;
   - a large note whose far rows are placeholders: Ctrl+End, page down x5, 40 x down and typing
     at a caret scrolled away show the caret, and it stays spot it was shown while the
     background frames shape the rest (no second jump);
   - a note whose lines hold embeds, images and display math: down from the first line reaches the
     last one a row at a time, up comes back, and both do so selecting; the caret's line is as
     high as its source, not as what it showed, and shows it again when the caret leaves; a press
     below that line finds the line drawn there; a selection dragged over an embed goes on;
   - a key whose caret stays inside the view costs the frame nothing more: equal layout, wrap
     and shaping counters with and without the follow.
   The caret row comes from visual_caret_row and is checked against the caret painting's own
   point (visual_caret_point). Exit 77 without an X display. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "airlock.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "os/cstr.sats"
staload "os/fs.sats"
staload "flag.sats"
staload "core_runtime/performance.sats"
staload "core_runtime/text_engine_startup.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "data_ast/document/doc.sats"
#include "support/test_doc_load.hats"
staload "data_ast/document/doc_layout_cache.sats"
#include "support/test_layout_px.hats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/render/ui_render.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "ui_workspace/visual/visual_query.sats"
staload "ui_workspace/visual/source_navigation.sats"
staload "ui_workspace/visual/visual_navigation.sats"
staload "support/test_os_airlock.sats"
#include "support/test_clock.hats"
#include "support/test_frame.hats"
#include "support/test_font_start.hats"
#include "support/test_nat.hats"

macdef FRAME_WIDTH = 1000
macdef FRAME_HEIGHT = 800
macdef PANE_X = 0
macdef PANE_Y = 40
macdef PANE_HEIGHT = 300
macdef PANE_WIDE = 640
macdef PANE_NARROW = 300
macdef FONT_PIXELS = 18
(* The page step of the default settings (options.hats page_lines). *)
macdef PAGE_LINES = 15
macdef WHEEL_PIXELS = 240
macdef DRAIN_FRAMES = 4000
macdef LARGE_DOWN_KEYS = 40
macdef LARGE_PAGE_KEYS = 5
macdef LINE_SEARCH_LIMIT = 100000
macdef WHEEL_SCROLL_LIMIT = 100000LL
(* Where the caret starts, relative to the view (the PLACE_ names) and in its line (COLUMN_ names). *)
macdef PLACE_TOP = 0
macdef PLACE_MIDDLE = 1
macdef PLACE_BOTTOM = 2
macdef PLACE_ABOVE = 3
macdef PLACE_BELOW = 4
macdef PLACES = 5
macdef COLUMN_START = 0
macdef COLUMN_END = 1
(* Edit kinds. *)
macdef EDIT_INSERT = 0
macdef EDIT_BACKSPACE = 1
macdef EDIT_DELETE = 2
macdef EDIT_NEWLINE = 3
macdef EDIT_UNDO = 4
macdef EDIT_REDO = 5
macdef EDIT_CUT = 6
macdef EDITS = 7

(* Cases of the matrices: MOTIONS x PLACES x 2 columns, EDITS x PLACES. *)
#define MOTION_CASES 240
#define EDIT_CASES 35

vtypedef Env = @{
    vault = Buf,
    cache = Cache,
    scratch = Buf,
    width = PxNat,
    lh = PxNat
}

(* What a frame left: the tab's scroll, the caret row (document y and height), the caret
   painting's y, the document height and the lines still holding a placeholder row. *)
typedef Probe = @{
    found = bool,
    scroll = int,
    line = int,
    y = int,
    height = int,
    paint = int,
    documentHeight = int,
    pending = int
}

fun probe_doc{nD1,tD1:nat}(f: !Font, d: !DocOf(nD1, tD1), sc: DocY, e: &Env): Probe = let
    val row = visual_caret_row(d)
    val point = visual_caret_point(f, d, 0, 0, 0LL, e.scratch)
in
    @{
        found = row.found,
        scroll = docpx_offset(sc, 0LL),
        line = row.line,
        y = docpx_offset(row.y, 0LL),
        height = row.height,
        paint = point.y,
        documentHeight = test_layout_height(d),
        pending = visual_layout_pending(d)
    }
end

fun probe{n:nat}(f: !Font, ts: !TabList(n), e: &Env): Probe =
    case+ ts of
    | TNil() => @{
            found = false,
            scroll = 0,
            line = 0,
            y = 0,
            height = 0,
            paint = 0,
            documentHeight = 0,
            pending = 0
        }
    | TCons(d, _, _, sc, _) => probe_doc(f, d, sc, e)

fun frame(f: !Font, r: !Rend, ts: Tabs, e: &Env): Tabs = let
    val () = cache_work_begin(e.cache, test_now(), cache_work_quota_default())
    val () = rend_begin(r, FRAME_WIDTH, FRAME_HEIGHT)
    val drawn = test_draw_focus(
        f,
        r,
        ts,
        0,
        PANE_X,
        PANE_Y,
        e.width,
        PANE_HEIGHT,
        e.lh,
        e.vault,
        e.cache,
        e.scratch,
        ViewEdit
    )
    val () = rend_flush(r)
in
    drawn
end

fun is_page(cmd: Cmd): bool =
    is_cmd(cmd, CMD_PAGE_UP)
        orelse is_cmd(cmd, CMD_PAGE_DOWN)
        orelse is_cmd(cmd, CMD_SELECT_PAGE_UP)
        orelse is_cmd(cmd, CMD_SELECT_PAGE_DOWN)

(* A key as the program runs it (tab_cycle_next.hats key_tabs_step, wiki_open_file.hats apply_key). *)
fun key(f: !Font, r: !Rend, ts: Tabs, cmd: Cmd, e: &Env): Tabs = let
    val (t1, c1) = tabs_source_edit(f, ts, 0, cmd, e.scratch)
    val (t2, c2) = tabs_visual_vertical(f, r, t1, 0, c1, e.scratch)
in
    if is_page(c2) then
        tabs_page(t2, 0, c2, PAGE_LINES)
    else
        tabs_cmd(t2, 0, c2)
end

fun type_text(ts: Tabs, s: string): Tabs =
    case+ strlen_of(s) of
    | ~StrlenFits(n) => tabs_ins(ts, 0, c_str_ptr(s), n)
    | ~StrlenTooLong() => ts

(* ---- The oracle ---- *)
(* A named check: printed when it fails. *)
fun expect(name: string, ok: bool): Nat = let
    val () =
        if ok then
            ()
        else
            println!("event=caret_follow_failure case=", name)
in
    test_miss(ok)
end

fun document_line_height(f: !Font, e: &Env): int = font_document_line_px(f, e.lh)

(* The least scroll from `top` that shows [p.y, p.y + p.height) in the pane, clamped to the
   document's scroll range (draw_document_scrolled_ex). Written from the contract, not from
   the implementation's helpers. *)
fun expected_scroll(top: int, p: Probe, line_height: int): int = let
    val bottom = (p.y) + (p.height)
    val wanted =
        if ilt(p.y, top) then
            p.y
        else if igt(bottom, top + PANE_HEIGHT) then
            min(p.y, bottom - PANE_HEIGHT)
        else
            top
    val most = (p.documentHeight) - line_height
in
    if igt(wanted, most) then
        (if igt(most, 0) then most else 0)
    else
        (if ilt(wanted, 0) then 0 else wanted)
end

fun row_inside(p: Probe): bool =
    if igt(p.height, PANE_HEIGHT) then
        ieq(p.y, p.scroll)
    else
        ige(p.y, p.scroll) andalso ile((p.y) + (p.height), (p.scroll) + PANE_HEIGHT)

fun report(name: string, k: int, before: Probe, after: Probe, expect: int): void = let
    val () = print!("event=caret_follow_failure case=", name, " k=", k)
    val () =
        print!(" before_scroll=", before.scroll, " before_y=", before.y, " scroll=", after.scroll)
    val () =
        print!(" expected=", expect, " y=", after.y, " h=", after.height, " paint=", after.paint)
in
    println!(" line=", after.line, " doc_h=", after.documentHeight, " found=", after.found)
end

fun verdict(name: string, k: int, before: Probe, after: Probe, expect: int): Nat = let
    val ok =
        after.found
            andalso row_inside(after)
            andalso ieq(after.scroll, expect)
            andalso ieq(after.paint, after.y)
    val () =
        if ok then
            ()
        else
            report(name, k, before, after, expect)
in
    test_miss(ok)
end

(* The caret row inside, scrolled the least from the scroll before the key. *)
fun least(f: !Font, ts: !Tabs, e: &Env, name: string, k: int, before: Probe): Nat = let
    val after = probe(f, ts, e)
in
    verdict(
        name,
        k,
        before,
        after,
        expected_scroll(before.scroll, after, document_line_height(f, e))
    )
end

(* The view did not move. *)
fun kept(f: !Font, ts: !Tabs, e: &Env, name: string, k: int, before: Probe, scroll: int): Nat = let
    val after = probe(f, ts, e)
    val ok = ieq(after.scroll, scroll)
    val () =
        if ok then
            ()
        else
            report(name, k, before, after, scroll)
in
    test_miss(ok)
end

(* ---- Placing the caret and the view ---- *)
fun line_y_of{n:nat}(ts: !TabList(n), line: int): int =
    case+ ts of
    | TNil() => 0
    | TCons(d, _, _, _, _) => test_line_y(d, line)

fun line_step_of{n:nat}(ts: !TabList(n), line: int): int =
    case+ ts of
    | TNil() => 0
    | TCons(d, _, _, _, _) => test_line_step(d, line)

fun shown_line{nD1,tD1:nat}{k:nat} .<k>. (
    d: !DocOf(nD1, tD1),
    y: int,
    line: int,
    left: int(k)
): int =
    if left = 0 then
        line
    else if ige(line + 1, doc_nlines(d)) then
        line
    else if ige(test_line_y(d, line), y) andalso igt(test_line_step(d, line), 0) then
        line
    else
        shown_line(d, y, line + 1, left - 1)

(* The first shown line starting at or below document y. *)
fun line_at{n:nat}(ts: !TabList(n), y: int): int =
    case+ ts of
    | TNil() => 0
    | TCons(d, _, _, _, _) => shown_line(d, y, 0, LINE_SEARCH_LIMIT)

fun line_offset{n:nat}(ts: !TabList(n), line: int, column: int): int =
    case+ ts of
    | TNil() => 0
    | TCons(d, _, _, _, _) =>
        if ieq(column, COLUMN_START) orelse ige(line + 1, doc_nlines(d)) then (
            if ieq(column, COLUMN_START) then
                doc_line_start(d, doc_line_ix(d, line))
            else
                doc_text_len(d)
        ) else
            (doc_line_start(d, doc_line_ix(d, line + 1)) - 1)

fun document_height{n:nat}(ts: !TabList(n)): int =
    case+ ts of
    | TNil() => 0
    | TCons(d, _, _, _, _) => test_layout_height(d)

(* The view of a placement: a third into the document, its top line cut in half. *)
fun base_scroll{n:nat}(ts: !TabList(n), e: &Env): int = let
    val line = line_at(ts, document_height(ts) / 3)
in
    (line_y_of(ts, line) + ((e.lh) / 2))
end

fun place_y(top: int, place: int): int =
    if ieq(place, PLACE_TOP) then
        top
    else if ieq(place, PLACE_MIDDLE) then
        (top + (PANE_HEIGHT / 2))
    else if ieq(place, PLACE_ABOVE) then
        (top - (PANE_HEIGHT * 2))
    else if ieq(place, PLACE_BELOW) then
        (top + (PANE_HEIGHT * 3))
    else
        ((top + PANE_HEIGHT) - 1)

(* The caret line of a bottom placement: the last line whose caret row fits (looked at after a
   frame, a step up at a time). *)
fun bottom_fit{k:nat} .<k>. (
    f: !Font,
    r: !Rend,
    ts: Tabs,
    e: &Env,
    line: int,
    column: int,
    left: int(k)
): Tabs = let
    val offset = line_offset(ts, line, column)
    val drawn = frame(f, r, tabs_set_caret(ts, 0, test_nat(offset)), e)
    val p = probe(f, drawn, e)
in
    if left = 0 then
        drawn
    else if ile((p.y) + (p.height), (p.scroll) + PANE_HEIGHT) then
        drawn
    else
        bottom_fit(f, r, drawn, e, line - 1, column, left - 1)
end

fun place(f: !Font, r: !Rend, ts: Tabs, e: &Env, place: int, column: int): Tabs = let
    val top = base_scroll(ts, e)
    val ts1 = tabs_set_scroll(ts, 0, llint_of_any_int(top))
    val y = place_y(top, place)
    val line = line_at(ts1, if ilt(y, 0) then 0 else y)
in
    if ieq(place, PLACE_BOTTOM) then
        bottom_fit(f, r, ts1, e, line - 1, column, 8)
    else let
        val offset = line_offset(ts1, line, column)
    in
        frame(f, r, tabs_set_caret(ts1, 0, test_nat(offset)), e)
    end
end

(* ---- Motions ---- *)
(* The motion commands under test: the caret ones (0 to 11) and their select variants. *)
fun select_motion(k: int): Cmd =
    if ieq(k, 0) then
        CMD_SELECT_LEFT
    else if ieq(k, 1) then
        CMD_SELECT_RIGHT
    else if ieq(k, 2) then
        CMD_SELECT_UP
    else if ieq(k, 3) then
        CMD_SELECT_DOWN
    else if ieq(k, 4) then
        CMD_SELECT_LINE_START
    else if ieq(k, 5) then
        CMD_SELECT_LINE_END
    else if ieq(k, 6) then
        CMD_SELECT_WORD_LEFT
    else if ieq(k, 7) then
        CMD_SELECT_WORD_RIGHT
    else if ieq(k, 8) then
        CMD_SELECT_DOC_START
    else if ieq(k, 9) then
        CMD_SELECT_DOC_END
    else if ieq(k, 10) then
        CMD_SELECT_PAGE_UP
    else
        CMD_SELECT_PAGE_DOWN

fun motion(k: int): Cmd =
    if ieq(k, 0) then
        CMD_CARET_LEFT
    else if ieq(k, 1) then
        CMD_CARET_RIGHT
    else if ieq(k, 2) then
        CMD_CARET_UP
    else if ieq(k, 3) then
        CMD_CARET_DOWN
    else if ieq(k, 4) then
        CMD_CARET_LINE_START
    else if ieq(k, 5) then
        CMD_CARET_LINE_END
    else if ieq(k, 6) then
        CMD_WORD_LEFT
    else if ieq(k, 7) then
        CMD_WORD_RIGHT
    else if ieq(k, 8) then
        CMD_DOC_START
    else if ieq(k, 9) then
        CMD_DOC_END
    else if ieq(k, 10) then
        CMD_PAGE_UP
    else if ieq(k, 11) then
        CMD_PAGE_DOWN
    else
        select_motion(k - 12)

macdef MOTIONS = 24

fun motion_case(
    f: !Font,
    r: !Rend,
    ts: &Tabs >> _,
    e: &Env,
    name: string,
    k: int,
    spot: int,
    column: int
): Nat = let
    val placed = place(f, r, ts, e, spot, column)
    val () = ts := tabs_cmd(placed, 0, CMD_COLLAPSE_SELECTION)
    val before = probe(f, ts, e)
    val () = ts := frame(f, r, key(f, r, ts, motion(k), e), e)
in
    least(f, ts, e, name, (((k * PLACES) + spot) * 2) + column, before)
end

fun motions{n:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: &Tabs >> _,
    e: &Env,
    name: string,
    left: int(n),
    errors: Nat
): Nat =
    if left = 0 then
        errors
    else let
        val i = MOTION_CASES - left
        val k = i / (PLACES * 2)
        val spot = (i / 2) % PLACES
        val column = i % 2
        val miss = motion_case(f, r, ts, e, name, k, spot, column)
    in
        motions(f, r, ts, e, name, left - 1, errors + miss)
    end

fun motion_matrix(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env, name: string): Nat =
    motions(f, r, ts, e, name, MOTION_CASES, 0)

(* ---- Edits ---- *)
fun edit_apply(f: !Font, r: !Rend, ts: Tabs, e: &Env, kind: int): Tabs =
    if ieq(kind, EDIT_INSERT) then
        type_text(ts, "x")
    else if ieq(kind, EDIT_BACKSPACE) then
        key(f, r, ts, CMD_BACKSPACE, e)
    else if ieq(kind, EDIT_DELETE) then
        key(f, r, ts, CMD_DELETE, e)
    else if ieq(kind, EDIT_NEWLINE) then
        type_text(ts, "\n")
    else if ieq(kind, EDIT_UNDO) then
        key(f, r, ts, CMD_UNDO, e)
    else if ieq(kind, EDIT_CUT) then
        tabs_cmd(ts, 0, CMD_CUT) (* as the context menu runs it (exec_cut) *)
    else
        key(f, r, ts, CMD_REDO, e)

(* Undo needs an edit to undo, redo an undone one, cut a selection; each is made at the caret
   first, then the view is put back spot the placement had it (the caret off it for above and
   below). *)
fun edit_prime(f: !Font, r: !Rend, ts: Tabs, e: &Env, kind: int): Tabs =
    if ieq(kind, EDIT_UNDO) then let
        val top = (probe(f, ts, e)).scroll
        val typed = frame(f, r, type_text(ts, "yz"), e)
    in
        frame(f, r, tabs_set_scroll(typed, 0, llint_of_any_int(top)), e)
    end else if ieq(kind, EDIT_REDO) then let
        val top = (probe(f, ts, e)).scroll
        val typed = frame(f, r, type_text(ts, "yz"), e)
        val undone = frame(f, r, key(f, r, typed, CMD_UNDO, e), e)
    in
        frame(f, r, tabs_set_scroll(undone, 0, llint_of_any_int(top)), e)
    end else if ieq(kind, EDIT_CUT) then let
        val top = (probe(f, ts, e)).scroll
        val selected = frame(f, r, key(f, r, ts, CMD_SELECT_LEFT, e), e)
    in
        frame(f, r, tabs_set_scroll(selected, 0, llint_of_any_int(top)), e)
    end else
        ts

fun edit_case(
    f: !Font,
    r: !Rend,
    ts: &Tabs >> _,
    e: &Env,
    name: string,
    kind: int,
    spot: int
): Nat = let
    val placed = place(f, r, ts, e, spot, COLUMN_END)
    val () = ts := edit_prime(f, r, placed, e, kind)
    val before = probe(f, ts, e)
    val () = ts := frame(f, r, edit_apply(f, r, ts, e, kind), e)
in
    least(f, ts, e, name, (kind * PLACES) + spot, before)
end

fun edits{n:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: &Tabs >> _,
    e: &Env,
    name: string,
    left: int(n),
    errors: Nat
): Nat =
    if left = 0 then
        errors
    else let
        val i = EDIT_CASES - left
        val miss = edit_case(f, r, ts, e, name, i / PLACES, i % PLACES)
    in
        edits(f, r, ts, e, name, left - 1, errors + miss)
    end

fun edit_matrix(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env): Nat =
    edits(f, r, ts, e, "edit", EDIT_CASES, 0)

(* ---- Rows: wrapped paragraph, heading pad, image ---- *)
(* The caret at `offset` and the view's top at document y `top`. *)
fun view_on_row(f: !Font, r: !Rend, ts: Tabs, e: &Env, offset: int, top: int): Tabs = let
    val placed = tabs_set_caret(ts, 0, test_nat(offset))
    val drawn = frame(f, r, tabs_set_scroll(placed, 0, llint_of_any_int(top)), e)
in
    drawn
end

(* Down from the first row of a wrapped paragraph sitting on the bottom edge lands on its second
   row, still the same logical line: the view moves by that one row. *)
fun wrapped_case(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env, line: int): Nat = let
    val start = line_offset(ts, line, COLUMN_START)
    val top = line_y_of(ts, line)
    val () = ts := view_on_row(f, r, ts, e, start, top)
    val row = probe(f, ts, e)
    val () = ts := view_on_row(f, r, ts, e, start, ((row.y) + (row.height)) - PANE_HEIGHT)
    val before = probe(f, ts, e)
    val () = ts := frame(f, r, key(f, r, ts, CMD_CARET_DOWN, e), e)
    val after = probe(f, ts, e)
    val second_row = ieq(after.line, line) andalso igt(after.y, before.y)
    val () =
        if second_row then
            ()
        else
            println!("event=caret_follow_failure case=wrap_second_row")
in
    least(f, ts, e, "wrap", 0, before)
        + test_miss(second_row)
        + expect("wrap_moved", igt(after.scroll, before.scroll))
end

(* Up onto a line from the one below it, the target line just above the view. `taller` is the
   least height the target line has before the key: a heading out of the caret line is shown
   scaled with its top pad, and becomes a plain raw row when the caret lands on it, so the row
   the view must show is only known after the move. *)
fun up_onto_case(
    f: !Font,
    r: !Rend,
    ts: &Tabs >> _,
    e: &Env,
    name: string,
    line: int,
    taller: int
): Nat = let
    val next = line + 1
    val offset = line_offset(ts, next, COLUMN_START)
    val top = line_y_of(ts, next)
    val () = ts := view_on_row(f, r, ts, e, offset, top)
    val before = probe(f, ts, e)
    val step = line_step_of(ts, line)
    val () = ts := frame(f, r, key(f, r, ts, CMD_CARET_UP, e), e)
    val after = probe(f, ts, e)
    val onto = ieq(after.line, line) andalso igt(step, taller)
    val () =
        if onto then
            ()
        else
            println!(
                "event=caret_follow_failure case=",
                name,
                "_onto line=",
                after.line,
                " step=",
                step
            )
in
    least(f, ts, e, name, 0, before) + test_miss(onto)
end

(* ---- Folding ---- *)
fun node_at{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    i: int(i),
    n: int(n),
    start: int
): int =
    if i >= n then
        ~1
    else if ieq(doc_node_start_at(d, i), start) then
        i
    else
        node_at(d, i + 1, n, start)

fun fold_node{n:nat}(ts: !TabList(n), line: int): int =
    case+ ts of
    | TNil() => ~1
    | TCons(d, _, _, _, _) =>
        node_at(d, 0, doc_node_count(d), doc_line_start(d, doc_line_ix(d, line)))

fun folded{n:nat}(ts: !TabList(n), line: int): bool =
    case+ ts of
    | TNil() => false
    | TCons(d, _, _, _, _) => ieq(test_line_step(d, line + 2), 0)

(* ---- Wheel and click ---- *)
fun wheel_case(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env): Nat = let
    val placed = place(f, r, ts, e, PLACE_MIDDLE, COLUMN_START)
    val before = probe(f, placed, e)
    val wanted = (before.scroll) + WHEEL_PIXELS
    val () = ts := frame(f, r, tabs_scroll(placed, 0, WHEEL_PIXELS, WHEEL_SCROLL_LIMIT), e)
    val wheeled = kept(f, ts, e, "wheel", 0, before, wanted)
    (* a key and a wheel notch in the same batch of events: the wheel wins *)
    val moved = key(f, r, ts, CMD_CARET_DOWN, e)
    val () = ts := frame(f, r, tabs_scroll(moved, 0, WHEEL_PIXELS, WHEEL_SCROLL_LIMIT), e)
    (* the caret line's raw rows can change heights above the view (anchored on its top line),
       so the pixel scroll is only bounded: it went on down and the caret stayed out of view *)
    val batch = probe(f, ts, e)
    val went_on = ige(batch.scroll, wanted + WHEEL_PIXELS) andalso not(row_inside(batch))
    val () =
        if went_on then
            ()
        else
            report("wheel_batch", 0, before, batch, wanted + WHEEL_PIXELS)
    val batched = test_miss(went_on)
    (* the next key brings the caret back *)
    val away = probe(f, ts, e)
    val () = ts := frame(f, r, key(f, r, ts, CMD_CARET_DOWN, e), e)
in
    wheeled
        + batched
        + least(f, ts, e, "wheel_back", 0, away)
        + expect("wheel_away", not(row_inside(away)))
end

(* A click on a row the bottom edge cuts puts the caret there and keeps the view. *)
fun click_case(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env): Nat = let
    val placed = place(f, r, ts, e, PLACE_MIDDLE, COLUMN_START)
    val p = probe(f, placed, e)
    val cut = ((p.y) + ((p.height) / 2)) - PANE_HEIGHT
    val () = ts := frame(f, r, tabs_set_scroll(placed, 0, llint_of_any_int(cut)), e)
    val before = probe(f, ts, e)
    var hiti: int = ~1
    val y = (PANE_Y + PANE_HEIGHT) - 2
    val clicked =
        tabs_click_oy(f, r, ts, 0, 120, y, PANE_X, PANE_Y, e.width, e.lh, e.scratch, On, hiti)
    val () = ts := frame(f, r, clicked, e)
    val after = probe(f, ts, e)
    val cut_row = igt((after.y) + (after.height), (after.scroll) + PANE_HEIGHT)
    val () =
        if cut_row then
            ()
        else
            println!("event=caret_follow_failure case=click_row y=", after.y)
in
    kept(f, ts, e, "click", 0, before, before.scroll) + test_miss(cut_row)
end

(* ---- A note shorter than the pane ---- *)
fun short_keys{n:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: &Tabs >> _,
    e: &Env,
    left: int(n),
    errors: Nat
): Nat =
    if left = 0 then
        errors
    else let
        val before = probe(f, ts, e)
        val () = ts := frame(f, r, key(f, r, ts, motion(MOTIONS - left), e), e)
        val miss = kept(f, ts, e, "short", MOTIONS - left, before, 0)
    in
        short_keys(f, r, ts, e, left - 1, errors + miss)
    end

(* ---- A note whose far rows are placeholders ---- *)
fun drain{k:nat} .<k>. (f: !Font, r: !Rend, ts: Tabs, e: &Env, left: int(k)): Tabs = let
    val drawn = frame(f, r, ts, e)
    val p = probe(f, drawn, e)
in
    if left = 0 then
        drawn
    else if ieq(p.pending, 0) andalso not(cache_work_pending(e.cache)) then
        drawn
    else
        drain(f, r, drawn, e, left - 1)
end

fun on_bottom_edge(p: Probe): bool = ieq((p.y) + (p.height), (p.scroll) + PANE_HEIGHT)

fun on_top_edge(p: Probe): bool = ieq(p.y, p.scroll)

fun check_shown(name: string, k: int, before: Probe, after: Probe, edge: bool): Nat = let
    val ok = after.found andalso row_inside(after) andalso edge andalso ieq(after.paint, after.y)
    val () =
        if ok then
            ()
        else
            report(name, k, before, after, after.scroll)
in
    test_miss(ok)
end

(* After the background frames shaped every row, the caret is spot the follow showed it. *)
fun settled_same(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env, name: string, shown: Probe): Nat = let
    val () = ts := drain(f, r, ts, e, DRAIN_FRAMES)
    val after = probe(f, ts, e)
    val same = ieq((after.y) - (after.scroll), (shown.y) - (shown.scroll))
    val ok = same andalso row_inside(after) andalso ieq(after.pending, 0)
    val () =
        if ok then
            ()
        else
            report(name, 1, shown, after, (after.y) - ((shown.y) - (shown.scroll)))
in
    test_miss(ok)
end

fun large_end(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env): Nat = let
    val before = probe(f, ts, e)
    val () = ts := frame(f, r, key(f, r, ts, CMD_DOC_END, e), e)
    val shown = probe(f, ts, e)
    (* the band the follow shaped is new: rows above it were still placeholders *)
    val deferred = igt(shown.pending, 0)
    val () =
        if deferred then
            ()
        else
            println!("event=caret_follow_failure case=large_end_not_deferred")
    val first = check_shown("large_end", 0, before, shown, on_bottom_edge(shown))
in
    first + test_miss(deferred) + settled_same(f, r, ts, e, "large_end_settled", shown)
end

fun large_home(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env): Nat = let
    val before = probe(f, ts, e)
    val () = ts := frame(f, r, key(f, r, ts, CMD_DOC_START, e), e)
    val after = probe(f, ts, e)
in
    check_shown("large_home", 0, before, after, ieq(after.scroll, 0))
end

fun large_keys{n:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: &Tabs >> _,
    e: &Env,
    name: string,
    cmd: Cmd,
    bottom: bool,
    left: int(n),
    errors: Nat
): Nat =
    if left = 0 then
        errors
    else let
        val before = probe(f, ts, e)
        val () = ts := frame(f, r, key(f, r, ts, cmd, e), e)
        val after = probe(f, ts, e)
        val edge = not(bottom) orelse on_bottom_edge(after)
        val miss = check_shown(name, left, before, after, edge)
    in
        large_keys(f, r, ts, e, name, cmd, bottom, left - 1, errors + miss)
    end

fun large_type(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env): Nat = let
    val () = ts := frame(f, r, tabs_scroll(ts, 0, PANE_HEIGHT * 10, WHEEL_SCROLL_LIMIT), e)
    val before = probe(f, ts, e)
    val away = not(row_inside(before))
    val () = ts := frame(f, r, type_text(ts, "x"), e)
    val shown = probe(f, ts, e)
    val first = check_shown("large_type", 0, before, shown, on_top_edge(shown))
in
    first + test_miss(away) + settled_same(f, r, ts, e, "large_type_settled", shown)
end

(* ---- Cost: a follow that does not move the view adds no layout, wrap or shaping ---- *)
typedef Work = @{
    layouts = ullint,
    updates = ullint,
    wraps = ullint,
    lines = ullint,
    shapes = ullint
}

fun work_now(): Work =
    @{
        layouts = performance_value(PERF_LAYOUT_BUILDS),
        updates = performance_value(PERF_LAYOUT_UPDATES),
        wraps = performance_value(PERF_WRAP_BUILDS),
        lines = performance_value(PERF_WRAP_LINES),
        shapes = performance_value(PERF_SHAPE_CALLS)
    }

fun work_frame(f: !Font, r: !Rend, ts: Tabs, e: &Env, w: &Work? >> Work): Tabs = let
    val () = font_work_publish(f)
    val () = performance_reset()
    val drawn = frame(f, r, ts, e)
    val () = font_work_publish(f)
    val () = w := work_now()
in
    drawn
end

fun same_work(name: string, a: Work, b: Work): Nat = let
    val ok =
        a.layouts = b.layouts
            andalso a.updates = b.updates
            andalso a.wraps = b.wraps
            andalso a.lines = b.lines
            andalso a.shapes = b.shapes
    val () = print!("event=caret_follow_cost case=", name, " layouts=", b.layouts, "/", a.layouts)
    val () = print!(" updates=", b.updates, "/", a.updates, " wraps=", b.wraps, "/", a.wraps)
    val () =
        println!(" lines=", b.lines, "/", a.lines, " shapes=", b.shapes, "/", a.shapes, " ok=", ok)
in
    test_miss(ok)
end

(* The caret back on the start of the line it was on, the view where it was. A middle placement taken
   again may choose another line: the note's height depends on which line shows its source. The first
   frame gives the lines the heights they had, the second one the scroll. *)
fun back_to(f: !Font, r: !Rend, ts: Tabs, e: &Env, start: Probe): Tabs = let
    val offset = line_offset(ts, start.line, COLUMN_START)
    val settled = view_on_row(f, r, ts, e, offset, start.scroll)
in
    drain(f, r, view_on_row(f, r, settled, e, offset, start.scroll), e, DRAIN_FRAMES)
end

fun same_start(name: string, a: Probe, b: Probe): Nat =
    expect(name, ieq(a.line, b.line) andalso ieq(a.y, b.y) andalso ieq(a.scroll, b.scroll))

(* The same key twice from the same place: once with the follow dropped, once followed. *)
fun cost_case(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env, name: string, cmd: Cmd): Nat = let
    var plain: Work
    var followed: Work
    val () = ts := drain(f, r, place(f, r, ts, e, PLACE_MIDDLE, COLUMN_START), e, DRAIN_FRAMES)
    val start = probe(f, ts, e)
    val top = start.scroll
    val () =
        ts := work_frame(
            f,
            r,
            tabs_set_scroll(key(f, r, ts, cmd, e), 0, llint_of_any_int(top)),
            e,
            plain
        )
    val () = ts := back_to(f, r, ts, e, start)
    val again = probe(f, ts, e)
    val () = ts := work_frame(f, r, key(f, r, ts, cmd, e), e, followed)
in
    same_start("cost_start", start, again) + same_work(name, plain, followed)
end

(* The caret row of a middle placement on the pane's bottom edge, drained. *)
fun on_bottom_row(f: !Font, r: !Rend, ts: Tabs, e: &Env): Tabs = let
    val placed = place(f, r, ts, e, PLACE_MIDDLE, COLUMN_START)
    val p = probe(f, placed, e)
    val moved = tabs_set_scroll(placed, 0, llint_of_any_int(((p.y) + (p.height)) - PANE_HEIGHT))
in
    drain(f, r, moved, e, DRAIN_FRAMES)
end

fun sum_work(a: Work, b: Work): Work =
    @{
        layouts = a.layouts + b.layouts,
        updates = a.updates + b.updates,
        wraps = a.wraps + b.wraps,
        lines = a.lines + b.lines,
        shapes = a.shapes + b.shapes
    }

fun within_work(name: string, bound: Work, b: Work): Nat = let
    val ok =
        b.layouts <= bound.layouts
            andalso b.updates <= bound.updates
            andalso b.wraps <= bound.wraps
            andalso b.lines <= bound.lines
            andalso b.shapes <= bound.shapes
    val () =
        print!("event=caret_follow_cost case=", name, " layouts=", b.layouts, "<=", bound.layouts)
    val () =
        print!(" updates=", b.updates, "<=", bound.updates, " wraps=", b.wraps, "<=", bound.wraps)
    val () = println!(
        " lines=",
        b.lines,
        "<=",
        bound.lines,
        " shapes=",
        b.shapes,
        "<=",
        bound.shapes,
        " ok=",
        ok
    )
in
    test_miss(ok)
end

(* A key at the bottom edge scrolls one row: no more layout, wrap and shaping work than the key
   whose view stays plus a scroll to the same place (the newly shown row is painted either way). *)
fun cost_scroll(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env): Nat = let
    var plain: Work
    var scrolled: Work
    var followed: Work
    val () = ts := on_bottom_row(f, r, ts, e)
    val start = probe(f, ts, e)
    val top = start.scroll
    val () =
        ts := work_frame(
            f,
            r,
            tabs_set_scroll(key(f, r, ts, CMD_CARET_DOWN, e), 0, llint_of_any_int(top)),
            e,
            plain
        )
    val p = probe(f, ts, e)
    val () =
        ts := work_frame(
            f,
            r,
            tabs_set_scroll(ts, 0, llint_of_any_int(((p.y) + (p.height)) - PANE_HEIGHT)),
            e,
            scrolled
        )
    val () = ts := back_to(f, r, ts, e, start)
    val before = probe(f, ts, e)
    val () = ts := work_frame(f, r, key(f, r, ts, CMD_CARET_DOWN, e), e, followed)
    val moved = least(f, ts, e, "cost_bottom_down", 0, before)
    val went = expect("cost_bottom_down_scrolled", igt((probe(f, ts, e)).scroll, before.scroll))
in
    same_start("cost_bottom_start", start, before)
        + within_work("bottom_down", sum_work(plain, scrolled), followed)
        + moved
        + went
end

fun large_cases(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env): Nat = let
    val () = ts := frame(f, r, ts, e)
    val ending = large_end(f, r, ts, e)
    val home = large_home(f, r, ts, e)
    val pages = large_keys(f, r, ts, e, "large_page", CMD_PAGE_DOWN, true, LARGE_PAGE_KEYS, 0)
    val paged = probe(f, ts, e)
    val page_settled = settled_same(f, r, ts, e, "large_page_settled", paged)
    val home2 = large_home(f, r, ts, e)
    val downs = large_keys(f, r, ts, e, "large_down", CMD_CARET_DOWN, false, LARGE_DOWN_KEYS, 0)
    val scrolled = expect("large_down_scrolled", igt((probe(f, ts, e)).scroll, 0))
    val typed = large_type(f, r, ts, e)
    (* the cost on a note whose rows were shaped visible-first *)
    val cost =
        cost_case(f, r, ts, e, "large_right", CMD_CARET_RIGHT)
            + cost_case(f, r, ts, e, "large_down", CMD_CARET_DOWN)
    val scroll_cost = cost_scroll(f, r, ts, e)
in
    ending + home + pages + page_settled + home2 + downs + scrolled + typed + cost + scroll_cost
end

(* ---- Lines taller than their row: embeds, images, display math ---- *)
macdef EMBED_WALK_KEYS = 64
macdef EMBED_LINE = 2 (* a list item that is an embed, one below and one above it *)

fun last_line{n:nat}(ts: !TabList(n)): int =
    case+ ts of
    | TNil() => 0
    | TCons(d, _, _, _, _) => (doc_nlines(d) - 1)

fun anchor_line{n:nat}(ts: !TabList(n)): int =
    case+ ts of
    | TNil() => ~1
    | TCons(d, _, _, _, _) => doc_line_of(d, doc_anchor(d))

(* One key at a time until the caret is on line goal; every key moves its row on (down: below, up:
   above the row it was on; the heights above it may be measured only now). *)
fun walked{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    ts: &Tabs >> _,
    e: &Env,
    name: string,
    cmd: Cmd,
    down: bool,
    goal: int
): Nat = let
    val before = probe(f, ts, e)
in
    if ieq(before.line, goal) then
        0
    else if left = 0 then
        expect(name, false)
    else let
        val () = ts := frame(f, r, key(f, r, ts, cmd, e), e)
        val after = probe(f, ts, e)
        val onward =
            if ieq(after.line, before.line) then (
                if down then
                    igt(after.y, before.y)
                else
                    ilt(after.y, before.y)
            ) else if down then
                igt(after.line, before.line)
            else
                ilt(after.line, before.line)
    in
        if onward then
            walked(left - 1, f, r, ts, e, name, cmd, down, goal)
        else let
            val () = println!(
                "event=caret_follow_failure case=",
                name,
                " stuck_line=",
                before.line,
                " line=",
                after.line
            )
        in
            1
        end
    end
end

(* Down to the last line and back up, with the caret alone or selecting: a selection keeps its
   anchor on the line it began. *)
fun walk_case(
    f: !Font,
    r: !Rend,
    ts: &Tabs >> _,
    e: &Env,
    name: string,
    down: Cmd,
    up: Cmd,
    selects: bool
): Nat = let
    val last = last_line(ts)
    val () = ts := frame(f, r, tabs_set_caret(ts, 0, 0), e)
    val below = walked(EMBED_WALK_KEYS, f, r, ts, e, name, down, true, last)
    val kept_start = not(selects) orelse ieq(anchor_line(ts), 0)
    val end_offset = line_offset(ts, last, COLUMN_START)
    val () = ts := frame(f, r, tabs_set_caret(ts, 0, test_nat(end_offset)), e)
    val above = walked(EMBED_WALK_KEYS, f, r, ts, e, name, up, false, 0)
    val kept_end = not(selects) orelse ieq(anchor_line(ts), last)
in
    below + above + expect("embed_anchor", kept_start andalso kept_end)
end

fun caret_on(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env, line: int): Probe = let
    val offset = line_offset(ts, line, COLUMN_START)
    val () = ts := frame(f, r, tabs_set_caret(ts, 0, test_nat(offset)), e)
in
    probe(f, ts, e)
end

(* The line of the caret is its source rows high; without the caret it is as high as before. *)
fun source_height{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    ts: &Tabs >> _,
    e: &Env,
    line: int,
    errors: Nat
): Nat =
    if left = 0 then
        errors
    else let
        val _ = caret_on(f, r, ts, e, 0)
        val shown = line_step_of(ts, line)
        val p = caret_on(f, r, ts, e, line)
        val source = line_step_of(ts, line)
        val _ = caret_on(f, r, ts, e, 0)
        val again = line_step_of(ts, line)
        val ok = igt(shown, p.height) andalso ieq(source, p.height) andalso ieq(again, shown)
        val () =
            if ok then
                ()
            else
                println!(
                    "event=caret_follow_failure case=embed_source_height line=",
                    line,
                    " shown=",
                    shown,
                    " source=",
                    source,
                    " row=",
                    p.height,
                    " again=",
                    again
                )
    in
        source_height(left - 1, f, r, ts, e, line + 1, errors + test_miss(ok))
    end

(* A press (or a drag, keep) at document y. *)
fun press_at(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env, y: int, keep: Toggle): Probe = let
    val before = probe(f, ts, e)
    var hiti: int = ~1
    val at = test_below(PANE_Y + (y - before.scroll), FRAME_HEIGHT)
    val () =
        ts := tabs_click_oy(
            f,
            r,
            ts,
            0,
            120,
            at,
            PANE_X,
            PANE_Y,
            e.width,
            e.lh,
            e.scratch,
            keep,
            hiti
        )
    val () = ts := frame(f, r, ts, e)
in
    probe(f, ts, e)
end

(* What is pressed is what is drawn: just below the caret's line is the next one, not the embed the
   caret's line held. *)
fun press_below(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env): Nat = let
    val p = caret_on(f, r, ts, e, EMBED_LINE)
    val after = press_at(f, r, ts, e, (p.y + p.height) + 8, Off)
in
    expect("embed_press_below", ieq(after.line, EMBED_LINE + 1))
end

(* A selection dragged from the first line onto an embed and past it keeps its anchor, and the lines
   it goes over keep their heights: the same point stays on the same line. *)
fun drag_over(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env): Nat = let
    val _ = caret_on(f, r, ts, e, 0)
    val inside = line_y_of(ts, EMBED_LINE) + (line_step_of(ts, EMBED_LINE) / 2)
    val first = press_at(f, r, ts, e, inside, On)
    val again = press_at(f, r, ts, e, inside, On)
in
    expect("embed_drag_anchor", ieq(anchor_line(ts), 0))
        + expect("embed_drag_line", ieq(first.line, EMBED_LINE) andalso ieq(again.line, EMBED_LINE))
end

fun embed_cases(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env): Nat = let
    val () = ts := drain(f, r, frame(f, r, ts, e), e, DRAIN_FRAMES)
    val moves = walk_case(f, r, ts, e, "embed_walk", CMD_CARET_DOWN, CMD_CARET_UP, false)
    val selects = walk_case(f, r, ts, e, "embed_select", CMD_SELECT_DOWN, CMD_SELECT_UP, true)
    val heights = source_height(7, f, r, ts, e, 1, 0)
    val pressed = press_below(f, r, ts, e)
    val dragged = drag_over(f, r, ts, e)
in
    moves + selects + heights + pressed + dragged
end

(* ---- Runs ---- *)
fun tab_of(dir: string, name: string): Tabs = let
    var path = buf_make(256)
    val () = buffer_append_string(path, dir)
    val () = buffer_append_string(path, "/")
    val () = buffer_append_string(path, name)
    var d: Doc = doc_open()
    val loaded = doc_load(d, buffer_c_string(path))
    val () =
        if loaded then
            ()
        else
            println!("event=caret_follow_failure case=load name=", name)
    val () = doc_set_cursor_active(d, On)
    var title = buf_make(8)
    val () = buffer_append_string(title, name)
in
    TCons(d, path, title, 0LL, TNil())
end

fun small_runs(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env, lines: @(int, int, int, int)): Nat = let
    val () = ts := frame(f, r, ts, e)
    val moves = motion_matrix(f, r, ts, e, "motion")
    val changes = edit_matrix(f, r, ts, e)
    val wrapped = wrapped_case(f, r, ts, e, lines.0)
    val plain_row = document_line_height(f, e)
    val heading = up_onto_case(f, r, ts, e, "heading", lines.1, plain_row)
    val image = up_onto_case(f, r, ts, e, "image", lines.2, plain_row * 2)
    val wheel = wheel_case(f, r, ts, e)
    val click = click_case(f, r, ts, e)
    val cost =
        cost_case(f, r, ts, e, "right", CMD_CARET_RIGHT)
            + cost_case(f, r, ts, e, "down", CMD_CARET_DOWN)
    val scroll_cost = cost_scroll(f, r, ts, e)
in
    moves + changes + wrapped + heading + image + wheel + click + cost + scroll_cost
end

fun folded_runs(f: !Font, r: !Rend, ts: &Tabs >> _, e: &Env, fold_line: int): Nat = let
    val node = fold_node(ts, fold_line)
    val () = ts := frame(f, r, tabs_toggle(ts, 0, test_nat(node)), e)
    val hidden = folded(ts, fold_line)
    val () =
        if hidden then
            ()
        else
            println!("event=caret_follow_failure case=fold_not_applied node=", node)
    val moves = motion_matrix(f, r, ts, e, "folded")
    (* Up from the line after the folded section lands on its heading *)
    val onto = up_onto_case(f, r, ts, e, "folded_heading", fold_line, 0)
in
    test_miss(hidden) + moves + onto
end

fun small_and_folded(
    f: !Font,
    r: !Rend,
    ts: &Tabs >> _,
    e: &Env,
    lines: @(int, int, int, int)
): Nat = let
    val plain = small_runs(f, r, ts, e, lines)
    val fold = folded_runs(f, r, ts, e, lines.3)
in
    plain + fold
end

fun with_tab(
    f: !Font,
    r: !Rend,
    e: &Env,
    dir: string,
    name: string,
    width: PxNat,
    lines: @(int, int, int, int)
): Nat = let
    var ts: Tabs = tab_of(dir, name)
    val () = e.width := width
    val errors: Nat =
        if ieq(c_strcmp(name, "small.md"), 0) then
            small_and_folded(f, r, ts, e, lines)
        else if ieq(c_strcmp(name, "short.md"), 0) then
            short_keys(f, r, ts, e, MOTIONS, 0)
        else if ieq(c_strcmp(name, "embeds.md"), 0) then
            embed_cases(f, r, ts, e)
        else
            large_cases(f, r, ts, e)
    val () =
        println!("event=caret_follow_run name=", name, " width=", width, " errors=", (errors: int))
    val () = pending_work_publish(tabs_free(ts))
in
    errors
end

fun checked(f: !Font, r: !Rend): Nat = let
    val dir = c_argv(1)
    val lines = @(c_atoi(c_argv(2)), c_atoi(c_argv(3)), c_atoi(c_argv(4)), c_atoi(c_argv(5)))
    var e: Env = @{
        vault = buf_make(256),
        cache = cache_empty(),
        scratch = buf_make(4096),
        width = PANE_WIDE,
        lh = font_line_h(f)
    }
    val () = buffer_append_string(e.vault, dir)
    val () = font_work_publish(f)
    val () = performance_enable(1)
    val wide = with_tab(f, r, e, dir, "small.md", PANE_WIDE, lines)
    val narrow = with_tab(f, r, e, dir, "small.md", PANE_NARROW, lines)
    val short = with_tab(f, r, e, dir, "short.md", PANE_WIDE, lines)
    val large = with_tab(f, r, e, dir, "large.md", PANE_WIDE, lines)
    val embeds = with_tab(f, r, e, dir, "embeds.md", PANE_WIDE, lines)
    val errors = wide + narrow + short + large + embeds
    val () = println!("event=caret_follow_contracts errors=", (errors: int))
    val () = pending_work_publish(cache_free(e.cache))
    val () = buf_free(e.scratch)
    val () = buf_free(e.vault)
in
    errors
end

implement main0() =
    if ine(c_argc(), 6) then
        exit(2)
    else let
        val p = plat_open()
    in
        if not(plat_ok(p)) then let
            val () = plat_close(p)
        in
            exit(77)
        end else let
            val r = rend_open()
            val f = font_open()
            val () = font_set_px(f, FONT_PIXELS)
            val native = test_font_start(f)
            val errors = (if native then checked(f, r) else 1): Nat
            val () = font_free(f)
            val () = rend_close(r)
            val () = plat_close(p)
        in
            if igt(errors, 0) then exit(1) else ()
        end
    end
