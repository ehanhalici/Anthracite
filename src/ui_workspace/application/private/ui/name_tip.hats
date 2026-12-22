(* ---- The full name of a cut row -----------------------------------------------------

   When the pointer rests on a row of the sidebar whose name does not fit (a file or folder
   of the tree, a file header of the search results), a blue box with the whole name appears
   after NAME_TIP_DELAY_NS, broken into lines when it is too long for one. tip_key names the
   row under the pointer (~1 none); tip_deadline_ns is when its box appears: positive while
   waiting, 0 once shown, negative after a press dismissed it. *)
macdef NAME_TIP_DELAY_NS = 500000000LL
macdef NAME_TIP_MAX_W = 520
macdef NAME_TIP_PAD_X = 10
macdef NAME_TIP_PAD_Y = 6
macdef NAME_TIP_MARGIN = 8

(* A row's edge: a row starts at or above the pointer, or at the top of its list, and is at most
   SEARCH_PX_MAX tall. *)
typedef TipY = [v:nat | v <= 2 * SEARCH_PX_MAX] int(v)

(* The cut row under the pointer: its key and its box on screen (left of the name, top and
   bottom of the row); key ~1 when there is none. *)
typedef TipKey = [k:int | ~1 <= k] int(k)

typedef NameTip = @{
    key = TipKey,
    x = PxSumNat,
    top = TipY,
    bottom = TipY
}

fun name_tip_none(): NameTip = @{key = ~1, x = 0, top = 0, bottom = 0}

(* The pointer is on the sidebar's list, off its scroll bar, with nothing else going on. *)
fun name_tip_over_list(s: &App_record): bool =
    is_menu_none(s.menu)
        andalso is_prompt_none(s.prompt)
        andalso is_drag_none(s.drag)
        andalso no_modal_open(s)
        andalso not(is_side_none(s.side))
        andalso ige(s.hoverx, 0)
        andalso ilt(s.hoverx, s.sidew)
        andalso ige(s.hovery, 0)
        andalso ilt(s.hovery, s.last_h)
        andalso not(sidebar_bar_at(s, s.hovery)
            andalso ige(s.hoverx, arith_sub(s.sidew, UI_SCROLLBAR_HIT_WIDTH)))

fun tree_name_tip_row(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    source: [r:nat | r < TREE_ROWS_MAX] int(r),
    top: [t:nat | t <= SEARCH_PX_MAX] int(t),
    row: TreeRow,
    text: &Buf >> _
): NameTip = let
    val () = tree_row_label(s.tree, row.text_off, row.text_len, row.dir, text)
    val room = ui_cell_label_room(arith_sub(s.sidew, 12), row.depth, 0)
    val n = buf_len(text)
in
    if ile(font_width_buf(f, r, text, n), room) then
        name_tip_none()
    else
        @{
            key = arith_mul(source, 2),
            x = arith_add(30, tree_indent_w(row.depth, s.run.tree_indent)),
            top = top,
            bottom = arith_add(top, tree_row_h(s))
        }
end

fun tree_name_tip(f: !Font, r: !Rend, s: &App_record >> _, text: &Buf >> _): NameTip = let
    val hit = tree_hit_at_y(s, s.hovery)
    val source = hit.source
in
    if source < 0 then
        name_tip_none()
    else if source >= s.tn then
        name_tip_none()
    else
        case+ tree_meta_row(s.tmeta, source) of
        | ~Some_vt(row) => tree_name_tip_row(f, r, s, source, hit.top, row, text)
        | ~None_vt() => name_tip_none()
end

(* The header cell of search row source, whose row starts at row_y. *)
fun search_name_tip_row(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    source: [r:nat | r <= SZ_MAX] int(r),
    row_y: SearchPx,
    hit: SearchRow,
    text: &Buf >> _
): NameTip = let
    val g = s.search_layout
    val row_h = g.rowHeight
    val hdr_h = min(row_h, arith_add(font_line_h(f), 10))
    val top = arith_add(row_y, arith_ndiv(arith_sub(row_h, hdr_h), 2))
    val () = search_header_label(s, hit.text_off, hit.length, text)
    var count: Buf = buf_make(16)
    val () = buffer_append_integer(count, hit.match_length)
    val digits = buf_len(count)
    val room = ui_cell_label_room(
        arith_sub(s.sidew, arith_mul(2, SEARCH_LEFT_PIXELS)),
        0,
        font_width_buf(f, r, count, digits)
    )
    val () = buf_free(count)
    val n = buf_len(text)
in
    if ilt(s.hovery, top) orelse ige(s.hovery, arith_add(top, hdr_h)) then
        name_tip_none()
    else if ile(font_width_buf(f, r, text, n), room) then
        name_tip_none()
    else
        @{
            key = arith_add(arith_mul(source, 2), 1),
            x = arith_add(SEARCH_LEFT_PIXELS, 24),
            top = top,
            bottom = arith_add(top, hdr_h)
        }
end

fun search_name_tip(f: !Font, r: !Rend, s: &App_record >> _, text: &Buf >> _): NameTip = let
    val g = s.search_layout
    val visible = search_visible_hit(g, s.hovery, s.hscroll)
    val source = (
        if visible >= 0 then
            search_source_row(s.hmeta, s.ixq, visible)
        else
            ~1
    ): [r:int | ~1 <= r; r <= SZ_MAX] int(r)
in
    if source < 0 then
        name_tip_none()
    else if not(search_row_is_header(s.hmeta, source)) then
        name_tip_none()
    else
        case+ search_result_row(s.hmeta, source) of
        | ~Some_vt(hit) =>
            search_name_tip_row(f, r, s, source, search_row_top(g, s.hovery), hit, text)
        | ~None_vt() => name_tip_none()
end

fun name_tip_find(f: !Font, r: !Rend, s: &App_record >> _, text: &Buf >> _): NameTip =
    if is_side_files(s.side) then
        tree_name_tip(f, r, s, text)
    else if is_side_search(s.side) then
        search_name_tip(f, r, s, text)
    else
        name_tip_none()

(* When a wait of ms milliseconds that begins now ends. *)
fun due_after(s: &App_record, ms: OptValue): Deadline = s.now + ms_ns(ms)

(* A second press is a double click within window ms of the first (prev_ns > 0: one is tracked) and
   within tol pixels of it on each axis; a surface that tracks the place its own way uses
   click_in_time alone. *)
val CLICK_TOL_PX = 8

fun click_in_time(prev_ns: Instant, now: Instant, window: OptValue): bool =
    prev_ns > 0LL andalso now - prev_ns <= ms_ns(window)

fun click_is_double(
    prev_ns: Instant,
    now: Instant,
    prev_x: DragPos,
    prev_y: DragPos,
    x: DragPos,
    y: DragPos,
    window: OptValue,
    tol: PxNat
): bool =
    click_in_time(prev_ns, now, window)
        andalso ile(px_apart(x, prev_x), tol)
        andalso ile(px_apart(y, prev_y), tol)

(* When a wait for a tip that begins now ends: the tip delay (OptTipMs) after now. *)
fun tip_due_at(s: &App_record): Deadline = due_after(s, s.run.tip_ms)

(* Another row restarts the wait; the same row's wait runs out at its deadline. *)
fun name_tip_track(s: &App_record >> _, key: TipKey): void =
    if ine(key, s.tip_key) then let
        val () = s.tip_key := key
    in
        s.tip_deadline_ns := (if ige(key, 0) then tip_due_at(s) else 0LL)
    end else if s.tip_deadline_ns <= 0LL then
        ()
    else if s.now >= s.tip_deadline_ns then
        s.tip_deadline_ns := 0LL
    else
        ()

(* A press hides the box until the pointer reaches another row. *)
fun name_tip_dismiss(s: &App_record >> _): void =
    if ige(s.tip_key, 0) then
        s.tip_deadline_ns := llint_of_int(~1)
    else
        ()

(* ---- Lines --------------------------------------------------------------------- *)

(* One past the last such byte of text[lo, hi), or lo when it has none. *)
fun name_tip_after{l,h:nat | l <= h; h <= SZ_MAX}(
    text: !Buf,
    lo: int(l),
    hi: int(h),
    byte: natLt(256)
): [r:int | l <= r; r <= h] int(r) = let
    val at = buf_rfind_byte(text, lo, hi, byte)
in
    if at >= lo then arith_add(at, 1) else lo
end

(* One past the last space, '-', '_', '.' or '/' of text[lo, hi), or lo when it has none. *)
fun name_tip_break{l,h:nat | l <= h; h <= SZ_MAX}(
    text: !Buf,
    lo: int(l),
    hi: int(h)
): [r:int | l <= r; r <= h] int(r) =
    max(
        name_tip_after(text, lo, hi, 32),
        max(
            name_tip_after(text, lo, hi, 45),
            max(
                name_tip_after(text, lo, hi, 95),
                max(name_tip_after(text, lo, hi, 46), name_tip_after(text, lo, hi, 47))
            )
        )
    )

(* The end of the line starting at st: as many characters as fit max_w, cut after a
   separator in its second half when there is one; at least one character. *)
fun name_tip_line_end{s,n:nat | s < n; n <= SZ_MAX}(
    f: !Font,
    r: !Rend,
    text: &Buf >> _,
    st: int(s),
    n: int(n),
    max_w: UiLen,
    seg: &Buf >> _
): [e:int | s < e; e <= n] int(e) = let
    val () = buffer_clear(seg)
    val () = buffer_append_range_of(seg, text, st, n)
    val len = buf_len(seg)
    val fit = ui_fit_str_bytes(f, r, buf_ptr(seg), len, max_w)
in
    if fit >= arith_sub(n, st) then
        n
    else if fit <= 0 then let
        val step = utf8_advance(text, n, st)
    in
        step.next
    end else let
        val cut = arith_add(st, fit)
        val half = arith_add(st, arith_ndiv(fit, 2))
        val after = name_tip_break(text, half, cut)
    in
        if after > half then after else cut
    end
end

(* The number of lines and the widest of them; left bounds the lines (each takes a byte). *)
fun name_tip_measure{k,l:nat | k + l <= SZ_MAX}{s:nat} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    text: &Buf >> _,
    st: int(s),
    max_w: UiLen,
    seg: &Buf >> _,
    lines: int(l),
    widest: PxNat
): @([r:nat | r <= l + k] int(r), PxNat) = let
    val n = buf_len(text)
in
    if left = 0 then
        @(lines, widest)
    else if st >= n then
        @(lines, widest)
    else let
        val en = name_tip_line_end(f, r, text, st, n, max_w, seg)
        val w = slice_width(f, r, text, st, en, seg)
    in
        name_tip_measure(left - 1, f, r, text, en, max_w, seg, arith_add(lines, 1), max(widest, w))
    end
end

fun name_tip_paint{k:nat}{s:nat} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    text: &Buf >> _,
    st: int(s),
    max_w: UiLen,
    seg: &Buf >> _,
    x: DrawPlace,
    y: PenPos
): void = let
    val n = buf_len(text)
in
    if left = 0 then
        ()
    else if st >= n then
        ()
    else let
        val en = name_tip_line_end(f, r, text, st, n, max_w, seg)
        val () = draw_buf_range(f, r, text, st, en, x, y, col_white(), seg)
    in
        name_tip_paint(left - 1, f, r, text, en, max_w, seg, x, pen_of(y + font_line_h(f)))
    end
end

fun name_tip_text_room(w: PxPos): [m:int | 40 <= m; m <= PX_MAX] int(m) =
    max(
        40,
        arith_sub(
            min(NAME_TIP_MAX_W, arith_sub(w, arith_mul(NAME_TIP_MARGIN, 2))),
            arith_mul(NAME_TIP_PAD_X, 2)
        )
    )

(* The box under the row, or above it when the window ends first; kept inside the window.
   bytes is the length of text: each line takes at least one byte, so it bounds the lines. *)
fun name_tip_box{k:nat | k <= SZ_MAX}(
    f: !Font,
    r: !Rend,
    text: &Buf >> _,
    seg: &Buf >> _,
    tip: NameTip,
    bytes: int(k),
    w: PxPos,
    h: PxPos
): void = let
    val room = name_tip_text_room(w)
    val @(lines, widest) = name_tip_measure(bytes, f, r, text, 0, room, seg, 0, 0)
    val bw = arith_add(widest, arith_mul(NAME_TIP_PAD_X, 2))
    val pads = arith_mul(NAME_TIP_PAD_Y, 2)
    val bh = docpx_height(docpx_rows(lines, font_line_h(f)) + llint_of_int(pads))
    val px = max(
        NAME_TIP_MARGIN,
        min(arith_sub(tip.x, NAME_TIP_PAD_X), arith_sub(w, arith_add(bw, NAME_TIP_MARGIN)))
    )
    val below = arith_add(tip.bottom, 4)
    val py = (
        if below <= arith_sub(arith_sub(h, NAME_TIP_MARGIN), bh) then
            below
        else
            max(NAME_TIP_MARGIN, arith_sub(arith_sub(tip.top, bh), 4))
    ): [v:nat | v <= 2 * SEARCH_PX_MAX + 8] int(v)
    val () = ui_draw_shadow(r, px, py, bw, bh, 6)
    val () = rend_rrect_ex(
        r,
        px,
        py,
        bw,
        bh,
        6,
        6,
        6,
        6,
        col_accent(),
        col_accent(),
        1,
        col_accent_hi(),
        1
    )
in
    name_tip_paint(
        bytes,
        f,
        r,
        text,
        0,
        room,
        seg,
        arith_add(px, NAME_TIP_PAD_X),
        pen_of(py + NAME_TIP_PAD_Y)
    )
end

fun name_tip_show(f: !Font, r: !Rend, text: &Buf >> _, tip: NameTip, w: PxPos, h: PxPos): void = let
    val n = buf_len(text)
    var seg: Buf = buf_make(64)
    val () = name_tip_box(f, r, text, seg, tip, n, w, h)
in
    buf_free(seg)
end

(* With the pointer on the list: finds the cut row under it, keeps its wait and draws its
   box once the wait is over. *)
fun name_tip_frame(f: !Font, r: !Rend, s: &App_record >> _, w: PxPos, h: PxPos): void = let
    val () = font_set_px(f, s.fontpx)
    var text: Buf = buf_make(0)
    val tip = name_tip_find(f, r, s, text)
    val () = name_tip_track(s, tip.key)
    val () =
        if ige(tip.key, 0) andalso s.tip_deadline_ns = 0LL then
            name_tip_show(f, r, text, tip, w, h)
        else
            ()
in
    buf_free(text)
end

(* Away from the list (most frames) nothing is measured or allocated. *)
fun draw_name_tip(f: !Font, r: !Rend, s: &App_record >> _, w: PxPos, h: PxPos): void =
    if name_tip_over_list(s) then
        name_tip_frame(f, r, s, w, h)
    else
        name_tip_track(s, ~1)
