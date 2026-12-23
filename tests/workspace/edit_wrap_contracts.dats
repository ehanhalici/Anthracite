(* Usage: edit_wrap_contracts FILE SEED STEPS
   Edits interleaved with partial drains must keep the visual rows equal to a fresh full wrap.
   FILE is opened in edit view with the caret active; each step applies one seeded random edit
   (character insert/delete, line split/join, table cell, ordered-list item, heading toggle,
   code fence, fold/unfold, caret move, width change, view switch, a table cell that widens
   its column, emphasis or a link spanning neighbouring lines, an ordered list growing past
   nine items, typing on the first or the last line, typing inside a folded region, a heading
   folded by an earlier step changing level: the node and line counts stay, the folded lines
   change; on, just above and just below an image, embed or math line; a plain line turned into
   an embed, an image or block math and such a line turned back; the target name of an embed
   edited; inline math "$y$" turned into block math "$$y$$" and back, which keeps the node count
   and the node indices while a node changes kind; long text typed into a line, then a character
   half the document away), optionally
   queries the
   rows between the edit and the frame (visual_layout_refresh), runs one frame (background,
   then the viewport band) and 0..3 background steps. After every step each settled line
   must hold exactly the rows of a fresh full wrap of the same document, and every stored
   plan of those rows must paint the same pixels as the reference row (on even steps every
   settled row is painted, which also stores plans for the next steps to move). Every
   CHECKPOINT_STEPS steps (and at the end) the document is drained: then every row must equal
   the reference, every row must paint the same pixels (stored plan or paragraph analysis),
   and line y/step and node y/height must equal a full layout over the same rows. After every
   step (not only at checkpoints) the layout as the frames left it (incremental after text edits,
   layout_edited / doc_layout_update) must equal a fresh foldability and full layout over the same
   rows: line y/step, node y/height, node flags/collapsed/hidden, the visual index bottoms, the
   line count and the document height; the summary counts the steps whose frames laid out the
   edit incrementally (edited_layouts, which must be > 0), and the forward line cursor of the node
   sweeps (doc_line_from) must give doc_line_of for every node start and last byte. The worker mode
   comes from ANTHRACITE_PARALLEL_WRAP / ANTHRACITE_WORKERS (edit_wrap_driver.py runs both).
   Exit 77 without an X display; on failure the seed, step and operation are printed, and a
   layout mismatch names each differing part (line or node geometry, line count and height, node
   flags, visual index bottoms) with its first differing line or node. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "foundation/pixel.sats"
staload "airlock.sats"
staload "mem.sats"
staload "flag.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "core_runtime/performance.sats"
staload "core_runtime/text_engine_startup.sats"
staload "core_runtime/workers.sats"
staload "core_runtime/worker_config.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_paint.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "data_text/caret/caret_step.sats"
staload "data_ast/document/doc.sats"
#include "support/test_doc_load.hats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/document/doc_layout_cache.sats"
#include "support/test_layout_px.hats"
staload "data_ast/layout/layout_engine.sats"
staload "data_ast/layout/visual_rows.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "foundation/work_tally.sats"
staload "core_runtime/work_publish.sats"
staload "ui_workspace/visual/visual_plan.sats"
staload "ui_workspace/visual/visual_wrap_parallel.sats"
staload "font/resources/font_gl_airlock.sats"
staload "support/test_os_airlock.sats"
#include "support/test_clock.hats"
#include "support/test_font_start.hats"
#include "support/test_nat.hats"
#include "support/test_fill.hats"

macdef WIDTH_WIDE = 560
macdef WIDTH_NARROW = 500
macdef VIEW_PIXELS = 420
macdef OPERATIONS = 25
(* Lines inserted before an ordered-list item: its numbers grow past one digit. *)
macdef LIST_ITEMS = 10
macdef PARTIAL_STEPS = 4
macdef QUERY_ODDS = 4
macdef CHECKPOINT_STEPS = 10
macdef DRAIN_STEPS = 50000
macdef DRAIN_PAUSE_MICROSECONDS = 200
macdef BACKGROUND_QUOTA = 8
macdef CARET_MOVES = 12
(* Pixel comparison of one row: painted at (20, 20) into a 640 x 480 frame, read back as
   IMAGE_WIDTH x IMAGE_HEIGHT RGBA from the same corner. *)
macdef IMAGE_WIDTH = 600
macdef IMAGE_HEIGHT = 120
macdef IMAGE_BYTES = 288000
macdef PAINT_COLOR = 0xFFFFFFFFu
macdef BYTE_COMMA = 44
macdef BYTE_BAR = 124
macdef BYTE_HASH = 35
macdef BYTE_ONE = 49
macdef BYTE_BANG = 33
macdef BYTE_DOLLAR = 36
macdef BYTE_Y = 121
macdef BYTE_Z = 90
(* Offset inside the target of a "![[name]]" line. *)
macdef EMBED_TARGET_OFFSET = 4

(* ---- seeded generator (31-bit LCG) ---- *)
fun rand_next(seed: &int >> _, bound: int): int = let
    val s = g0int2int_int_lint(seed)
    val n = (s * 1103515245L + 12345L) mod 2147483648L
    val v = g0int2int_lint_int(n)
    val () = seed := v
in
    if igt(bound, 0) then ((v / 16) % bound) else 0
end

(* ---- document operations ---- *)
fun mode_of(read: bool): ViewMode = if read then ViewRead else ViewEdit

fun read_flag(read: bool): Toggle = if read then On else Off

fun byte_at{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int): int =
    case+ text_ix(doc_text_len(d), airlock_int(p)) of
    | @{found = true, at = q} => doc_byte_at(d, q)
    | @{found = false, at = _} => ~1

fun rights{nD1,tD1:nat}{k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1)): void =
    if left = 0 then
        ()
    else let
        val () = doc_caret_step(d, move_by(StepRight))
    in
        rights(left - 1, d)
    end

(* The start of line `line`, 0 for one outside the table. *)
fun line_start{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int): Nat =
    doc_line_start(d, doc_line_ix(d, line))

fun line_hidden{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int): bool =
    ieq(doc_is_line_hidden(d, doc_line_ix(d, line)), 1)

fun caret_at{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int, moves: int): void = let
    val () = doc_set_caret_move(d, line_start(d, line))
    val k = airlock_int(moves)
in
    if k >= 0 then rights(k, d) else ()
end

fun random_line{nD1,tD1:nat}(d: !DocOf(nD1, tD1), seed: &int >> _): int =
    rand_next(seed, max(1, doc_nlines(d)))

(* The first line from `line` on (wrapping) that starts with byte c, or ~1. *)
fun line_starting{nD1,tD1:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(nD1, tD1),
    line: int,
    c: int
): int =
    if left = 0 then
        ~1
    else if ieq(byte_at(d, line_start(d, line)), c) then
        line
    else
        line_starting(left - 1, d, (line + 1) % max(1, doc_nlines(d)), c)

fun put_text(d: &Doc >> Doc, s: string): void =
    case+ strlen_of(s) of
    | ~StrlenFits(n) => doc_insert(d, c_str_ptr(s), n)
    | ~StrlenTooLong() => ()

fun find_line{nD1,tD1:nat}(d: !DocOf(nD1, tD1), start: int, c: int): int =
    line_starting(doc_nlines(d), d, start, c)

fun edit_in_line(d: &Doc >> Doc, seed: &int >> _, c: int, s: string): void = let
    val start = random_line(d, seed)
    val line = find_line(d, start, c)
in
    if ilt(line, 0) then
        ()
    else let
        val () = caret_at(d, line, rand_next(seed, CARET_MOVES))
    in
        put_text(d, s)
    end
end

fun starts_with{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int, c: int): bool =
    ieq(byte_at(d, line_start(d, line)), c)

fun heading_toggle(d: &Doc >> Doc, seed: &int >> _): void = let
    val line = random_line(d, seed)
    val () = caret_at(d, line, 0)
    val heading = starts_with(d, line, BYTE_HASH)
in
    if heading then
        doc_delete(d)
    else
        put_text(d, "# ")
end

fun fold_toggle{nD1,tD1:nat}(d: !DocOf(nD1, tD1), seed: &int >> _): void = let
    val node = doc_line_node_foldable(d, test_nat(random_line(d, seed)))
in
    if ige(node, 0) then doc_toggle(d, node) else ()
end

fun caret_random{nD1,tD1:nat}(d: !DocOf(nD1, tD1), seed: &int >> _, moves: int): void = let
    val line = random_line(d, seed)
in
    caret_at(d, line, rand_next(seed, moves))
end

fun caret_move{nD1,tD1:nat}(d: !DocOf(nD1, tD1), seed: &int >> _): void =
    if ieq(rand_next(seed, 2), 0) then
        doc_down_move(d)
    else
        caret_random(d, seed, CARET_MOVES)

fun text_edit(d: &Doc >> Doc, seed: &int >> _, kind: int): void = let
    val () = caret_random(d, seed, CARET_MOVES)
in
    if ieq(kind, 0) then
        put_text(d, "q")
    else if ieq(kind, 1) then
        doc_backspace(d)
    else
        put_text(d, "\n")
end

fun caret_line_start{nD1,tD1:nat}(d: !DocOf(nD1, tD1), seed: &int >> _, lowest: int): void = let
    val line = max(lowest, random_line(d, seed))
in
    caret_at(d, line, 0)
end

fun line_join(d: &Doc >> Doc, seed: &int >> _): void = let
    val () = caret_line_start(d, seed, 1)
in
    doc_backspace(d)
end

fun block_edit(d: &Doc >> Doc, seed: &int >> _, kind: int): void =
    if ieq(kind, 4) then
        edit_in_line(d, seed, BYTE_BAR, "x")
    else if ieq(kind, 5) then
        edit_in_line(d, seed, BYTE_ONE, "7")
    else if ieq(kind, 6) then
        heading_toggle(d, seed)
    else let
        val () = caret_line_start(d, seed, 0)
    in
        put_text(d, "```\n")
    end

(* Markup that changes how a neighbouring line projects or is styled while its own text stays:
   emphasis or a link opened on one line and closed two lines on. *)
fun caret_line{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int = doc_line_of(d, doc_caret(d))

fun caret_lines_on{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int, count: int): void =
    caret_at(d, min(line + count, doc_nlines(d) - 1), 0)

fun span_pair(d: &Doc >> Doc, seed: &int >> _, opening: string, closing: string): void = let
    val () = caret_line_start(d, seed, 0)
    val line = caret_line(d)
    val () = put_text(d, opening)
    val () = caret_lines_on(d, line, 2)
in
    put_text(d, closing)
end

fun list_items{k:nat} .<k>. (left: int(k), d: &Doc >> Doc): void =
    if left = 0 then
        ()
    else let
        val () = put_text(d, "1. eklenen madde\n")
    in
        list_items(left - 1, d)
    end

fun list_grow(d: &Doc >> Doc, seed: &int >> _): void = let
    val start = random_line(d, seed)
    val line = find_line(d, start, BYTE_ONE)
in
    if ilt(line, 0) then
        ()
    else let
        val () = caret_at(d, line, 0)
    in
        list_items(LIST_ITEMS, d)
    end
end

(* Table column width (every row's pads), spans around neighbouring lines, list number width. *)
fun neighbour_edit(d: &Doc >> Doc, seed: &int >> _, kind: int): void =
    if ieq(kind, 12) then
        edit_in_line(d, seed, BYTE_BAR, "genişleyen hücre metni ")
    else if ieq(kind, 13) then
        span_pair(d, seed, "**", "**")
    else if ieq(kind, 14) then
        span_pair(d, seed, "[[", "]]")
    else
        list_grow(d, seed)

(* A line of a folded region: its owner is folded first (when it is not), then the line after
   the owner is edited. *)
fun folded_edit(d: &Doc >> Doc, seed: &int >> _): void = let
    val line = random_line(d, seed)
    val node = doc_line_node_foldable(d, test_nat(line))
    val body = min(line + 1, doc_nlines(d) - 1)
in
    if ilt(node, 0) then
        ()
    else let
        val () =
            if line_hidden(d, body) then
                ()
            else
                doc_toggle(d, node)
        val () = caret_at(d, body, 0)
    in
        put_text(d, "q")
    end
end

fun line_edit_text(d: &Doc >> Doc, line: int, moves: int, text: string): void = let
    val () = caret_at(d, line, moves)
in
    put_text(d, text)
end

fun line_edit(d: &Doc >> Doc, line: int, moves: int): void = let
    val () = caret_at(d, line, moves)
in
    put_text(d, "q")
end

fun last_line_edit(d: &Doc >> Doc): void = let
    val last = doc_nlines(d) - 1
in
    line_edit(d, last, 0)
end

(* A heading that a previous step folded changes level ("##" loses a hash, "#" gains one): the
   line and node counts stay while its fold region, so the folded lines, change. A heading that is
   not folded is folded instead, for a later step. *)
fun level_change(d: &Doc >> Doc, line: int): void = let
    val () = caret_at(d, line, 0)
    val second = line_start(d, line) + 1
    val deeper = ieq(byte_at(d, second), BYTE_HASH)
in
    if deeper then doc_delete(d) else put_text(d, "#")
end

fun heading_level(d: &Doc >> Doc, seed: &int >> _): void = let
    val start = random_line(d, seed)
    val line = find_line(d, start, BYTE_HASH)
    val node = (
        if ilt(line, 0) then
            ~1
        else
            doc_line_node_foldable(d, test_nat(line))
    ): NodeRef
    val body = min(line + 1, doc_nlines(d) - 1)
in
    if ilt(node, 0) then
        ()
    else if line_hidden(d, body) then
        level_change(d, line)
    else
        doc_toggle(d, node)
end

fun edge_edit(d: &Doc >> Doc, seed: &int >> _, kind: int): void =
    if ieq(kind, 16) then
        line_edit(d, 0, rand_next(seed, CARET_MOVES))
    else if ieq(kind, 17) then
        last_line_edit(d)
    else if ieq(kind, 18) then
        folded_edit(d, seed)
    else
        heading_level(d, seed)

(* A line starting with "!" (image, embed) or "$" (math), from a random line on, or ~1. *)
fun widget_line(d: &Doc >> Doc, seed: &int >> _): int = let
    val start = random_line(d, seed)
    val mark = (
        if ieq(rand_next(seed, 2), 0) then
            BYTE_BANG
        else
            BYTE_DOLLAR
    ): int
in
    find_line(d, start, mark)
end

(* Typing on a widget line, the line above it or the line below it. *)
fun widget_near_edit(d: &Doc >> Doc, seed: &int >> _): void = let
    val line = widget_line(d, seed)
    val shift = rand_next(seed, 3) - 1
    val last = doc_nlines(d) - 1
    (* clamp: the line above the first line or below the last one is the line itself *)
    val target = max(0, min(line + shift, last))
in
    if ilt(line, 0) then
        ()
    else
        line_edit(d, target, rand_next(seed, CARET_MOVES))
end

fun widget_insert(d: &Doc >> Doc, seed: &int >> _): void = let
    val which = rand_next(seed, 3)
in
    if ieq(which, 0) then
        put_text(d, "![[hedef]] ")
    else if ieq(which, 1) then
        put_text(d, "$$x$$ ")
    else
        put_text(d, "![](resim.png) ")
end

(* A plain line becomes an embed, block math or an image; a line that starts as one loses its
   first byte (and with it the widget). *)
fun widget_toggle(d: &Doc >> Doc, seed: &int >> _): void = let
    val line = random_line(d, seed)
    val () = caret_at(d, line, 0)
    val start = line_start(d, line)
    val first = byte_at(d, start)
in
    if ieq(first, BYTE_BANG) orelse ieq(first, BYTE_DOLLAR) then
        doc_delete(d)
    else
        widget_insert(d, seed)
end

(* The target name of an embed: a byte typed into it or taken out of it. *)
fun embed_target_edit(d: &Doc >> Doc, seed: &int >> _): void = let
    val start = random_line(d, seed)
    val line = find_line(d, start, BYTE_BANG)
in
    if ilt(line, 0) then
        ()
    else let
        val () = caret_at(d, line, EMBED_TARGET_OFFSET)
    in
        if ieq(rand_next(seed, 2), 0) then
            put_text(d, "x")
        else
            doc_backspace(d)
    end
end

(* On the line "Z $y$ ...": "$y$" gets a "$" before it and after it; "$$y$$" loses them. *)
fun math_wrap(d: &Doc >> Doc, line: int): void = let
    val () = line_edit_text(d, line, 2, "$")
in
    line_edit_text(d, line, 6, "$")
end

fun math_unwrap(d: &Doc >> Doc, line: int): void = let
    val () = caret_at(d, line, 2)
    val () = doc_delete(d)
    val () = caret_at(d, line, 5)
in
    doc_delete(d)
end

fun math_level(d: &Doc >> Doc, seed: &int >> _): void = let
    val start = random_line(d, seed)
    val line = find_line(d, start, BYTE_Z)
    val at = (if ilt(line, 0) then 0 else line_start(d, line)): int
    val single = byte_at(d, at + 3)
    val double = byte_at(d, at + 4)
in
    if ilt(line, 0) then
        ()
    else if ieq(single, BYTE_Y) then
        math_wrap(d, line)
    else if ieq(double, BYTE_Y) then
        math_unwrap(d, line)
    else
        ()
end

(* Long text typed into one line, then a character half the document away: the first line is left
   outside the viewport band (still a placeholder when it was one), with another estimated step. *)
fun far_edit(d: &Doc >> Doc, seed: &int >> _): void = let
    val line = random_line(d, seed)
    val () =
        line_edit_text(d, line, 0, "uzak satıra yazılan uzun metin, bir sarma genişliğini aşar; ")
    val count = max(1, doc_nlines(d))
    val other = (line + (count / 2)) % count
in
    line_edit(d, other, 0)
end

fun widget_edit(d: &Doc >> Doc, seed: &int >> _, kind: int): void =
    if ieq(kind, 20) then
        widget_near_edit(d, seed)
    else if ieq(kind, 21) then
        widget_toggle(d, seed)
    else if ieq(kind, 22) then
        embed_target_edit(d, seed)
    else if ieq(kind, 23) then
        math_level(d, seed)
    else
        far_edit(d, seed)

fun apply_op(
    d: &Doc >> Doc,
    seed: &int >> _,
    width: &PxNat >> _,
    read: &bool >> _,
    kind: int
): void =
    if ige(kind, 20) then
        widget_edit(d, seed, kind)
    else if ige(kind, 16) then
        edge_edit(d, seed, kind)
    else if ige(kind, 12) then
        neighbour_edit(d, seed, kind)
    else if ilt(kind, 3) then
        text_edit(d, seed, kind)
    else if ieq(kind, 3) then
        line_join(d, seed)
    else if ilt(kind, 8) then
        block_edit(d, seed, kind)
    else if ieq(kind, 8) then
        fold_toggle(d, seed)
    else if ieq(kind, 9) then
        caret_move(d, seed)
    else if ieq(kind, 10) then
        width := (
            if ieq(width, WIDTH_WIDE) then
                WIDTH_NARROW
            else
                WIDTH_WIDE
        )
    else
        read := not(read)

(* ---- frames ---- *)
fun view_of{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): VisualViewport = let
    val y = test_line_y(d, doc_line_of(d, doc_caret(d)))
    (* clamp: a caret line within half a view of the top shows the view from the top *)
    val offset = llint_of_any_int(max(0, y - (VIEW_PIXELS / 2)))
in
    @{anchorLine = ~1, offset = offset, height = VIEW_PIXELS}
end

fun background{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    read: bool
): void = let
    val view = view_of(d)
    (* the lines shaped: the frames below ask the pending count *)
    val _ = visual_layout_background(f, r, d, width, mode_of(read), view, BACKGROUND_QUOTA)
in
    ()
end

fun frame{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    read: bool,
    lh: PxSumNat
): void = let
    val () = background(f, r, d, width, read)
    val view = view_of(d)
    val _ = visual_layout_prepare_band(f, r, d, width, mode_of(read), lh, view)
in
    ()
end

fun background_step{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    read: bool,
    lh: PxSumNat
): void = let
    val () = frame(f, r, d, width, read, lh)
    val _ = doc_layout_mode(f, d, lh, read_flag(read), width)
    val _ = pause_microseconds(DRAIN_PAUSE_MICROSECONDS)
in
    ()
end

fun partial{nD1,tD1:nat}{k:nat} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    read: bool,
    lh: PxSumNat
): void =
    if left = 0 then
        ()
    else let
        val () = background_step(f, r, d, width, read, lh)
    in
        partial(left - 1, f, r, d, width, read, lh)
    end

fun drain{nD1,tD1:nat}{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    read: bool,
    lh: PxSumNat
): Nat =
    if ile(visual_layout_pending(d), 0) then
        0
    else if left = 0 then
        1
    else let
        val () = background_step(f, r, d, width, read, lh)
    in
        drain(left - 1, f, r, d, width, read, lh)
    end

(* ---- comparison ---- *)
fun same_row(a: VisualRow, b: VisualRow): bool =
    ieq(a.start, b.start)
        andalso ieq(a.finish, b.finish)
        andalso ieq(a.width, b.width)
        andalso ieq(a.line, b.line)
        andalso ieq(a.ordinal, b.ordinal)
        andalso ieq(a.px, b.px)
        andalso ieq(a.height, b.height)
        andalso ieq(a.ascent, b.ascent)
        andalso ieq(a.top, b.top)
        andalso ieq(a.indent, b.indent)

fun has_plan(rows: !VisualRows, i: RowIndex): bool = let
    val+ VisualRows(t, m, l, data, n, k, plans) = rows
    val slot = visual_plans_lend(plans, i)
    val owned = (
        case+ slot of
        | VisualPlanEmpty() => false
        | @VisualPlanOwned(saved, layout, charge) => let
                prval () = fold@(slot)
            in
                true
            end
    ): bool
    val () = visual_plans_return(plans, slot)
in
    owned
end

fun row_pixels(
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    i: RowIndex,
    image: !Buf,
    scratch: &Buf >> Buf
): void = let
    val @(ok, row) = visual_rows_at(rows, i)
    val glyphs: TextRange = @{start = 0, finish = max(0, row.finish - row.start)}
    val () = rend_begin(r, 640, 480)
    val _ = visual_plan_paint(f, r, rows, i, PaintGlyphs(glyphs), 20, 20, PAINT_COLOR, scratch)
    val () = rend_flush(r)
in
    font_gl_read_pixels(image, IMAGE_WIDTH, IMAGE_HEIGHT)
end

(* The pixel oracle must see ink: a painted row of text differs from an empty frame. *)
fun blank_pixels(r: !Rend, image: !Buf): void = let
    val () = rend_begin(r, 640, 480)
    val () = rend_flush(r)
in
    font_gl_read_pixels(image, IMAGE_WIDTH, IMAGE_HEIGHT)
end

fun inked_row(
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    i: RowIndex,
    scratch: &Buf >> Buf,
    a: !Buf,
    b: !Buf
): Nat = let
    val () = blank_pixels(r, a)
    val () = row_pixels(f, r, rows, i, b, scratch)
in
    test_miss(not(buf_range_eq(a, 0, b, 0, buf_len(a))))
end

fun inked{b:bool}(
    f: !Font,
    r: !Rend,
    state: !option_vt(VisualRows, b),
    scratch: &Buf >> Buf,
    a: !Buf,
    bb: !Buf
): Nat =
    case+ state of
    | None_vt() => 1
    | Some_vt(rows) => inked_row(f, r, rows, 0, scratch, a, bb)

(* A stored plan must paint what the reference row paints; with `all`, every row (a row without
   a plan is shaped from its line's stored paragraph analysis, and the plan is then kept). *)
fun plan_check(
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    ref: !VisualRows,
    i: RowIndex,
    j: RowIndex,
    all: bool,
    scratch: &Buf >> Buf,
    a: !Buf,
    b: !Buf
): Nat =
    if not(all) andalso not(has_plan(rows, i)) then
        0
    else let
        val () = row_pixels(f, r, rows, i, a, scratch)
        val () = row_pixels(f, r, ref, j, b, scratch)
    in
        test_miss(buf_range_eq(a, 0, b, 0, buf_len(a)))
    end

fun rows_equal{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    ref: !VisualRows,
    i: Nat,
    j: Nat,
    all: bool,
    scratch: &Buf >> Buf,
    a: !Buf,
    b: !Buf,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else let
        val @(ok_a, ra) = visual_rows_at(rows, i)
        val @(ok_b, rb) = visual_rows_at(ref, j)
        val same = test_miss(ok_a andalso ok_b andalso same_row(ra, rb))
        val plan = (
            if ok_a then
                if ok_b then
                    plan_check(f, r, rows, ref, i, j, all, scratch, a, b)
                else
                    1
            else
                1
        ): Nat
    in
        rows_equal(left - 1, f, r, rows, ref, i + 1, j + 1, all, scratch, a, b, acc + same + plan)
    end

fun line_rows_check(
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    ref: !VisualRows,
    line: DocLine,
    all: bool,
    scratch: &Buf >> Buf,
    a: !Buf,
    b: !Buf
): Nat = let
    val @{found = ok0, at = first} = visual_rows_first(rows, line)
    val @{found = ok1, at = next} = visual_rows_first(rows, line + 1)
    val @{found = ok2, at = rfirst} = visual_rows_first(ref, line)
    val @{found = ok3, at = rnext} = visual_rows_first(ref, line + 1)
    val count = airlock_int(next - first)
in
    if not(ok0 andalso ok1 andalso ok2 andalso ok3) orelse ine(count, rnext - rfirst) then
        1
    else if count >= 0 then
        rows_equal(count, f, r, rows, ref, first, rfirst, all, scratch, a, b, 0)
    else
        1
end

fun line_check(
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    ref: !VisualRows,
    line: DocLine,
    all: bool,
    scratch: &Buf >> Buf,
    a: !Buf,
    b: !Buf
): Nat =
    case+ visual_rows_line_pending(rows, line) of
    | LinePending() => 0
    | LineOutsideTable() => 1
    | LineSettled() => line_rows_check(f, r, rows, ref, line, all, scratch, a, b)

fun lines_check{n,l:nat | l + n <= DOC_LINE_MAX} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    ref: !VisualRows,
    line: int(l),
    all: bool,
    scratch: &Buf >> Buf,
    a: !Buf,
    b: !Buf,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else let
        val e = line_check(f, r, rows, ref, line, all, scratch, a, b)
    in
        lines_check(left - 1, f, r, rows, ref, line + 1, all, scratch, a, b, acc + e)
    end

fun stored_check{b:bool}{n:nat | n <= DOC_LINE_MAX}(
    f: !Font,
    r: !Rend,
    state: !option_vt(VisualRows, b),
    ref: !VisualRows,
    lines: int(n),
    all: bool,
    scratch: &Buf >> Buf,
    a: !Buf,
    bb: !Buf
): Nat =
    case+ state of
    | None_vt() => 1
    | Some_vt(rows) => lines_check(lines, f, r, rows, ref, 0, all, scratch, a, bb, 0)

(* Every settled line of the stored rows against a fresh full wrap of the same document. *)
fun settled_errors{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    read: bool,
    all: bool,
    scratch: &Buf >> Buf,
    a: !Buf,
    b: !Buf
): Nat = let
    val current = test_miss(doc_visual_active(d))
    val key = visual_layout_key(f, d, width, mode_of(read))
    var notes1: WorkReports
    var ref = visual_projection_make(d, key, notes1)
    val () = work_reports_print(notes1)
    val () = visual_wrap_fill(f, r, d, ref)
    val state = doc_visual_take(d)
    val errors = stored_check(f, r, state, ref, doc_nlines(d), all, scratch, a, b)
    val () = doc_visual_put(d, state)
    val () = visual_rows_dispose(ref)
in
    current + errors
end

fun word(g: &Buf >> Buf, v: int): void = let
    val () = buffer_append_integer(g, airlock_int(v))
in
    buf_push(g, BYTE_COMMA)
end

fun line_words{nD1,tD1:nat}{n:nat} .<n>. (
    left: int(n),
    d: !DocOf(nD1, tD1),
    i: int,
    g: &Buf >> Buf
): void =
    if left = 0 then
        ()
    else let
        val () = word(g, test_line_y(d, i))
        val () = word(g, test_line_step(d, i))
    in
        line_words(left - 1, d, i + 1, g)
    end

fun node_words{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    g: &Buf >> Buf
): void =
    if i >= n then
        ()
    else let
        val () = word(g, test_node_y(d, i))
        val () = word(g, test_node_height(d, i))
    in
        node_words(d, n, i + 1, g)
    end

fun geometry{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): Buf = let
    var g = buf_make(4096)
    val lines = doc_nlines(d)
    val nodes = doc_node_count(d)
    val () = line_words(lines, d, 0, g)
    val () = node_words(d, nodes, 0, g)
in
    g
end

(* Drained: all rows settled and equal to the reference, and the incremental geometry equal
   to a full layout over the same rows. *)
fun checkpoint{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    read: bool,
    lh: PxSumNat,
    scratch: &Buf >> Buf,
    a: !Buf,
    b: !Buf
): Nat = let
    val leftover = drain(DRAIN_STEPS, f, r, d, width, read, lh)
    val _ = doc_layout_mode(f, d, lh, read_flag(read), width)
    val rows = settled_errors(f, r, d, width, read, true, scratch, a, b)
    val before = geometry(d)
    val () = doc_layout_cache_drop(d)
    val _ = doc_layout_mode(f, d, lh, read_flag(read), width)
    val after = geometry(d)
    val same =
        buf_range_eq(before, 0, after, 0, buf_len(before))
            andalso ieq(buf_len(before), buf_len(after))
    val () = buf_free(before)
    val () = buf_free(after)
    val errors = leftover + rows + test_miss(same) + test_miss(ieq(visual_layout_pending(d), 0))
    val () =
        if igt(errors, 0) then
            println!(
                "event=edit_wrap_checkpoint leftover=",
                leftover,
                " rows=",
                rows,
                " geometry_same=",
                same
            )
        else
            ()
in
    errors
end

(* ---- layout against a fresh full layout ---- *)
fun node_state_words{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    g: &Buf >> Buf
): void =
    if i >= n then
        ()
    else let
        val bottom = doc_visual_node_bottom(d, i)
        val () = word(g, doc_node_flags_at(d, i))
        val () = word(
            g,
            if is_on(doc_node_collapsed_at(d, i)) then
                1
            else
                0
        )
        val () = word(g, if is_on(doc_node_hidden_at(d, i)) then 1 else 0)
        val () = word(g, if bottom.found then bottom.value else ~1)
    in
        node_state_words(d, n, i + 1, g)
    end

(* Everything a layout leaves: geometry, foldability, visual index, line count, height. *)
fun layout_state{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): Buf = let
    var g = geometry(d)
    val () = word(g, doc_nlines(d))
    val () = word(g, test_layout_height(d))
    val () = node_state_words(d, doc_node_count(d), 0, g)
in
    g
end

(* ---- the parts of a layout, for the mismatch report ---- *)
(* Node flags, collapsed and hidden: three entries per node. *)
fun node_flag_words{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    g: &Buf >> Buf
): void =
    if i >= n then
        ()
    else let
        val () = word(g, doc_node_flags_at(d, i))
        val () = word(
            g,
            if is_on(doc_node_collapsed_at(d, i)) then
                1
            else
                0
        )
        val () = word(g, if is_on(doc_node_hidden_at(d, i)) then 1 else 0)
    in
        node_flag_words(d, n, i + 1, g)
    end

(* The visual index bottom of each node, ~1 when not found: one entry per node. *)
fun node_bottom_words{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    g: &Buf >> Buf
): void =
    if i >= n then
        ()
    else let
        val bottom = doc_visual_node_bottom(d, i)
        val () = word(g, if bottom.found then bottom.value else ~1)
    in
        node_bottom_words(d, n, i + 1, g)
    end

(* Lines (y, step), nodes (y, height), counts (line count, height), flags, bottoms. *)
datavtype LayoutParts =
    LayoutParts of (Buf, Buf, Buf, Buf, Buf)

fun layout_parts{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): LayoutParts = let
    var lines = buf_make(4096)
    val () = line_words(doc_nlines(d), d, 0, lines)
    var nodes = buf_make(4096)
    val () = node_words(d, doc_node_count(d), 0, nodes)
    var counts = buf_make(64)
    val () = word(counts, doc_nlines(d))
    val () = word(counts, test_layout_height(d))
    var flags = buf_make(4096)
    val () = node_flag_words(d, doc_node_count(d), 0, flags)
    var bottoms = buf_make(4096)
    val () = node_bottom_words(d, doc_node_count(d), 0, bottoms)
in
    LayoutParts(lines, nodes, counts, flags, bottoms)
end

fun layout_parts_free(p: LayoutParts): void = let
    val+ ~LayoutParts(lines, nodes, counts, flags, bottoms) = p
in
    buf_free(lines);
    buf_free(nodes);
    buf_free(counts);
    buf_free(flags);
    buf_free(bottoms)
end

(* The first entry (comma-terminated) at which a and b differ, ~1 when they are equal. *)
fun entry_differs{c1,c2,m1,m2:nat | m1 <= c1; m2 <= c2}{i:nat | i <= m1} .<m1-i>. (
    a: !BufN(c1),
    la: int(m1),
    b: !BufN(c2),
    lb: int(m2),
    i: int(i),
    entry: int
): int =
    if i >= la then
        (if i >= lb then ~1 else entry)
    else if i >= lb then
        entry
    else let
        val x = bufn_get(a, i)
    in
        if x != bufn_get(b, i) then
            entry
        else
            entry_differs(a, la, b, lb, i + 1, if x = BYTE_COMMA then entry + 1 else entry)
    end

fun first_entry(a: !Buf, b: !Buf): int = let
    val () = buf_index_borrow(a)
    val () = buf_index_borrow(b)
    val r = entry_differs(a, bufn_len(a), b, bufn_len(b), 0, 0)
    val () = buf_unindex_borrow(b)
    val () = buf_unindex_borrow(a)
in
    r
end

(* One line per differing part: the part and its first differing line or node (entries per item
   divided out; counts: 0 = line count, 1 = height) and entry. *)
fun part_report(name: string, a: !Buf, b: !Buf, per: int): void = let
    val entry = first_entry(a, b)
in
    if ilt(entry, 0) then
        ()
    else let
        val () = print!("event=edit_wrap_layout_part part=")
        val () = print_string(name)
    in
        println!(" first=", entry / per, " entry=", entry)
    end
end

fun parts_report(before: !LayoutParts, after: !LayoutParts): void = let
    val+ LayoutParts(l0, n0, c0, f0, b0) = before
    val+ LayoutParts(l1, n1, c1, f1, b1) = after
in
    part_report("line_geometry", l0, l1, 2);
    part_report("node_geometry", n0, n1, 2);
    part_report("counts", c0, c1, 1);
    part_report("node_flags", f0, f1, 3);
    part_report("node_bottoms", b0, b1, 1)
end

(* The forward line cursor of the node sweeps (doc_line_from) against doc_line_of: each node start
   from the previous start's line, each node's last byte from its start's line. *)
fun cursor_misses{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    line: DocLine,
    acc: int
): int =
    if i >= n then
        acc
    else let
        val st = doc_node_start_at(d, i)
        val last = max(st, doc_node_end_at(d, i) - 1)
        val here = doc_line_from(d, line, st)
        val start_miss = test_miss(ieq(here, doc_line_of(d, st)))
        val last_miss = test_miss(ieq(doc_line_from(d, here, last), doc_line_of(d, last)))
    in
        cursor_misses(d, n, i + 1, here, acc + (start_miss + last_miss))
    end

fun layout_fresh_errors{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    read: bool,
    lh: PxSumNat
): Nat = let
    val misses = cursor_misses(d, doc_node_count(d), 0, 0, 0)
    val () =
        if igt(misses, 0) then
            println!("event=edit_wrap_line_cursor misses=", misses)
        else
            ()
    val _ = doc_layout_mode(f, d, lh, read_flag(read), width)
    val before = layout_state(d)
    val parts_before = layout_parts(d)
    val () = doc_compute_foldability(d)
    val () = doc_layout_cache_drop(d)
    val _ = doc_layout_mode(f, d, lh, read_flag(read), width)
    val after = layout_state(d)
    val parts_after = layout_parts(d)
    val same =
        ieq(buf_len(before), buf_len(after))
            andalso buf_range_eq(before, 0, after, 0, buf_len(before))
    val () = buf_free(before)
    val () = buf_free(after)
    val () =
        if same then
            ()
        else let
            val () = println!("event=edit_wrap_layout_mismatch lines=", doc_nlines(d))
        in
            parts_report(parts_before, parts_after)
        end
    val () = layout_parts_free(parts_before)
    val () = layout_parts_free(parts_after)
in
    test_miss(same) + test_miss(ieq(misses, 0))
end

(* ---- steps ---- *)
(* A query between the edit and the frame rebuilds the rows around the caret first. *)
fun query{nD1,tD1:nat}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1), seed: &int >> _): void =
    if ieq(rand_next(seed, QUERY_ODDS), 0) then let
        val _ = visual_layout_refresh(f, r, d)
    in
        ()
    end else
        ()

(* A step edited the text and its frames laid it out without a full layout. *)
fun laid_out_edit(version: int, now: int, builds: int, updates: int): bool =
    ine(version, now)
        andalso ieq(builds, performance_here(PERF_LAYOUT_BUILDS))
        andalso ilt(updates, performance_here(PERF_LAYOUT_UPDATES))

fun step(
    f: !Font,
    r: !Rend,
    d: &Doc >> Doc,
    seed: &int >> _,
    width: &PxNat >> _,
    read: &bool >> _,
    lh: PxSumNat,
    index: int,
    scratch: &Buf >> Buf,
    a: !Buf,
    b: !Buf,
    edited: &int >> _
): Nat = let
    val kind = rand_next(seed, OPERATIONS)
    val version = doc_ver(d)
    (* the layout work counted on f, in the counters before they are read (only the counts: the
       reports stay on f as before) *)
    val () = work_publish(font_tally_take(f))
    val builds = performance_here(PERF_LAYOUT_BUILDS)
    val updates = performance_here(PERF_LAYOUT_UPDATES)
    val () = apply_op(d, seed, width, read, kind)
    val () = query(f, r, d, seed)
    val () = frame(f, r, d, width, read, lh)
    val k = airlock_int(rand_next(seed, PARTIAL_STEPS))
    val () =
        if k >= 0 then
            partial(k, f, r, d, width, read, lh)
        else
            ()
    (* Every row is painted on even steps: the plans that creates are moved by the next edits
       and checked again by the stored-plan check of the next steps. *)
    val all = ieq(index % 2, 0)
    val () = work_publish(font_tally_take(f))
    val () =
        if laid_out_edit(version, doc_ver(d), builds, updates) then
            edited := (edited + 1)
        else
            ()
    val settled = settled_errors(f, r, d, width, read, all, scratch, a, b)
    val layout = layout_fresh_errors(f, d, width, read, lh)
    val drained = (
        if ieq((index + 1) % CHECKPOINT_STEPS, 0) then
            checkpoint(f, r, d, width, read, lh, scratch, a, b)
        else
            0
    ): Nat
    val errors = settled + layout + drained
    val () =
        if igt(errors, 0) then
            println!(
                "event=edit_wrap_failure step=",
                index,
                " op=",
                kind,
                " errors=",
                errors,
                " lines=",
                doc_nlines(d)
            )
        else
            ()
in
    errors
end

fun steps{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    d: &Doc >> Doc,
    seed: &int >> _,
    width: &PxNat >> _,
    read: &bool >> _,
    lh: PxSumNat,
    index: int,
    scratch: &Buf >> Buf,
    a: !Buf,
    b: !Buf,
    edited: &int >> _,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else let
        val e = step(f, r, d, seed, width, read, lh, index, scratch, a, b, edited)
    in
        steps(left - 1, f, r, d, seed, width, read, lh, index + 1, scratch, a, b, edited, acc + e)
    end

fun steps_checked(
    count: int,
    f: !Font,
    r: !Rend,
    d: &Doc >> Doc,
    seed: &int >> _,
    width: &PxNat >> _,
    read: &bool >> _,
    lh: PxSumNat,
    scratch: &Buf >> Buf,
    a: !Buf,
    b: !Buf,
    edited: &int >> _
): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then
        steps(n, f, r, d, seed, width, read, lh, 0, scratch, a, b, edited, 0)
    else
        1
end

fun image(): Buf = let
    val b = buf_make(IMAGE_BYTES)
    val () = test_fill(b)
in
    b
end

fun run(f: !Font, r: !Rend, path: string, start: int, count: int, edited: &int >> _): Nat = let
    val lh = font_document_line_px(f, font_line_h(f))
    var d: Doc = doc_open()
    val loaded = doc_load(d, path)
    val () = doc_set_cursor_active(d, On)
    val () = doc_set_caret_move(d, 0)
    var seed: int = start
    var width: PxNat = WIDTH_WIDE
    var read: bool = false
    var scratch = buf_make(256)
    val a = image()
    val b = image()
    val () = frame(f, r, d, width, read, lh)
    val first = checkpoint(f, r, d, width, read, lh, scratch, a, b)
    val state = doc_visual_take(d)
    val ink = inked(f, r, state, scratch, a, b)
    val () = doc_visual_put(d, state)
    val errors = steps_checked(count, f, r, d, seed, width, read, lh, scratch, a, b, edited)
    val last = checkpoint(f, r, d, width, read, lh, scratch, a, b)
    val () = buf_free(a)
    val () = buf_free(b)
    val () = buf_free(scratch)
    val () = pending_work_publish(doc_free(d))
in
    test_miss(loaded) + first + ink + errors + last
end

fun configured_workers(): void = let
    val (pf | ()) = ingress_open()
    val () = workers_configure(worker_config_read(pf | ))
    prval () = ingress_close(pf)
in
    ()
end

fun checked(f: !Font, r: !Rend): Nat = let
    val seed = c_atoi(c_argv(2))
    val count = c_atoi(c_argv(3))
    val () = performance_enable(1)
    var edited: int = 0
    val before = mem_live()
    val run_errors = run(f, r, c_argv(1), seed, count, edited)
    val leaked = mem_live() - before
    (* The incremental layout of edits must have been exercised, or the comparison proves nothing. *)
    val errors = run_errors + test_miss(igt(edited, 0) orelse ieq(count, 0))
    val () = println!(
        "event=edit_wrap_contracts seed=",
        seed,
        " steps=",
        count,
        " workers=",
        workers_count(),
        " parallel=",
        visual_wrap_parallel_available(),
        " errors=",
        errors,
        " edited_layouts=",
        edited,
        " live_delta=",
        leaked
    )
in
    errors
end

implement main0() =
    if ine(c_argc(), 4) then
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
            val () = font_set_px(f, 18)
            val () = configured_workers()
            val native = test_font_start(f)
            val errors = (if native then checked(f, r) else 1): Nat
            val () = font_free(f)
            val () = rend_close(r)
            val () = plat_close(p)
        in
            if igt(errors, 0) then exit(1) else ()
        end
    end
