(* ---- The merge window -----------------------------------------------------------

   Opened over the application (blurred behind it) for a tab whose note another program
   changed while it had unwritten edits. Three columns: ours (the editor's text), the
   result (starting as the base, the note as it was when the edits began) and theirs (the
   note on disk now). Each change has a ">" or "<" that takes it into the result and an "X"
   that rejects it; "Onayla" writes the result once every change is decided, "Sonra" puts
   the merge off (Ctrl+S asks it again). Unchanged runs are folded to a few lines.

   A narrow window (narrow.hats) is covered whole and shows two columns, ours and theirs, with the choices over their
   texts: what is taken and what is not is seen on the buttons. *)
macdef MERGE_MARGIN = 28
macdef MERGE_PAD = 24
(* A choice button is a square of the line height, at least this; the gutter holds two. *)
macdef MERGE_BUTTON_MIN = 42
macdef MERGE_BUTTON_GAP = 9
macdef MERGE_LINE_PAD = 9
macdef MERGE_BLOCK_PAD = 6
macdef MERGE_SCROLL_STEP = 90
macdef MERGE_HEADER_Y = 12
macdef MERGE_BAR_W = 21
macdef MERGE_WRAP_FUEL = 4096
macdef MERGE_NARROW_PAD = 8
macdef MERGE_NARROW_COLS = 27

(* Screen coordinates from the window size (PxPos), the line height (PxNat) and the label widths
   (PxNat): a size is at most a few of them (PxNat, PxSumNat), a place a sum of them that a
   difference can take below 0 (PxSum). *)
typedef MergeGeo = @{
    mx = PxNat,
    my = PxNat,
    dw = PxPos,
    dh = PxPos,
    lh = PxPos,
    col_w = PxPos,
    x_ours = PxNat,
    x_mid = PxSum,
    x_theirs = PxSum,
    head_y = PxSum,
    body_y = PxSum,
    body_h = PxSum,
    foot_y = PxSum,
    apply_x = PxSum,
    apply_w = PxNat,
    later_x = PxSum,
    later_w = PxSumNat,
    ok_x = PxSum,
    ok_w = PxSumNat,
    btn_h = PxSumNat,
    choice = PxPos,
    gutter = PxSumNat,
    (* the room of the choices over a change; 0 when they stand in the gutters, beside the result *)
    over = PxNat,
    context = OptValue (* unchanged lines kept on each side of a change *)
}

(* The window's text: the document's size scaled as the settings choose, and no larger than
   the three columns of a w wide application window can hold. *)
macdef MERGE_FIT_COLS = 40

fun merge_font_px(s: &App_record, w: PxPos): PxNat = let
    val narrow = w < UI_NARROW_BELOW
    val (pf | scaled) = arith_mul_bounded{FONT_MAX,OPT_VALUE_MAX}(s.doc_fontpx, s.run.merge_scale)
    prval () = mul_nat_nat_nat(pf)
    val chosen = quotient(scaled, 100)
    val fits = (
        if narrow then
            arith_div(w, MERGE_NARROW_COLS)
        else
            arith_div(arith_sub(w, arith_mul(MERGE_MARGIN, 2)), MERGE_FIT_COLS)
    ): Int
in
    min(chosen, max(UI_FONT_PX_MIN, fits))
end

(* A third of the room left beside the gutters, at least 60: below 180 the third is below 60. *)
fun merge_col_w{n:int | n <= PX_MAX}(room: int(n)): PxPos =
    if room < 180 then 60 else arith_ndiv(room, 3)

fun merge_geo_wide(f: !Font, r: !Rend, w: PxPos, h: PxPos, context: OptValue): MergeGeo = let
    val lh = max(18, font_line_h(f))
    val mx = MERGE_MARGIN
    val my = MERGE_MARGIN
    val dw = max(320, arith_sub(w, arith_mul(MERGE_MARGIN, 2)))
    val dh = max(240, arith_sub(h, arith_mul(MERGE_MARGIN, 2)))
    val choice = max(MERGE_BUTTON_MIN, lh)
    val gutter = arith_add(arith_mul(choice, 2), arith_mul(MERGE_BUTTON_GAP, 2))
    val col_w = merge_col_w(arith_sub(arith_sub(dw, arith_mul(MERGE_PAD, 2)), arith_mul(gutter, 2)))
    val x_ours = arith_add(mx, MERGE_PAD)
    val x_mid = arith_add(arith_add(x_ours, col_w), gutter)
    val btn_h = arith_add(lh, 18)
    val head_y = arith_add(my, arith_add(btn_h, arith_mul(MERGE_PAD, 1)))
    val body_y = arith_add(head_y, arith_add(lh, 15))
    val foot_y = arith_sub(arith_add(my, dh), arith_add(btn_h, MERGE_PAD))
    val right = arith_sub(arith_add(mx, dw), MERGE_PAD)
    val label = "Çakışmayanları uygula"
    val apply_w = min(arith_add(label_px(f, r, label), 48), quotient(dw, 2))
    (* the footer's buttons take their labels' widths *)
    val later = "Sonra"
    val accept = "Onayla"
    val later_w = arith_add(label_px(f, r, later), 48)
    val ok_w = arith_add(label_px(f, r, accept), 48)
    val ok_x = arith_sub(right, ok_w)
in
    @{
        mx = mx,
        my = my,
        dw = dw,
        dh = dh,
        lh = lh,
        col_w = col_w,
        x_ours = x_ours,
        x_mid = x_mid,
        x_theirs = arith_add(arith_add(x_mid, col_w), gutter),
        head_y = head_y,
        body_y = body_y,
        body_h = max(lh, arith_sub(arith_sub(foot_y, 12), body_y)),
        foot_y = foot_y,
        apply_x = arith_sub(right, apply_w),
        apply_w = apply_w,
        later_x = arith_sub(ok_x, arith_add(later_w, 15)),
        later_w = later_w,
        ok_x = ok_x,
        ok_w = ok_w,
        btn_h = btn_h,
        choice = choice,
        gutter = gutter,
        over = 0,
        context = context
    }
end

fun merge_geo_narrow(f: !Font, r: !Rend, w: PxPos, h: PxPos, context: OptValue): MergeGeo = let
    val lh = max(18, font_line_h(f))
    val pad = MERGE_NARROW_PAD
    val col_w = max(60, arith_ndiv(max(0, arith_sub(w, arith_mul(pad, 3))), 2))
    val x_theirs = arith_add(arith_mul(pad, 2), col_w)
    val choice = max(UI_TOUCH_SIZE, lh)
    val btn_h = max(UI_TOUCH_SIZE, arith_add(lh, 18))
    val head_y = arith_add(btn_h, MERGE_PAD)
    val body_y = arith_add(head_y, arith_add(lh, 15))
    val foot_y = arith_sub(h, arith_add(btn_h, pad))
    val right = arith_sub(w, pad)
    val apply_w = min(arith_add(label_px(f, r, "Çakışmayanları uygula"), 20), quotient(w, 2))
    val later_w = arith_add(label_px(f, r, "Sonra"), 40)
    val ok_w = arith_add(label_px(f, r, "Onayla"), 40)
    val ok_x = arith_sub(right, ok_w)
in
    @{
        mx = 0,
        my = 0,
        dw = w,
        dh = h,
        lh = lh,
        col_w = col_w,
        x_ours = pad,
        x_mid = pad,
        x_theirs = x_theirs,
        head_y = head_y,
        body_y = body_y,
        body_h = max(lh, arith_sub(arith_sub(foot_y, 12), body_y)),
        foot_y = foot_y,
        apply_x = arith_sub(right, apply_w),
        apply_w = apply_w,
        later_x = arith_sub(ok_x, arith_add(later_w, 10)),
        later_w = later_w,
        ok_x = ok_x,
        ok_w = ok_w,
        btn_h = btn_h,
        choice = choice,
        gutter = 0,
        over = min(PX_MAX_VALUE, arith_add(choice, MERGE_BLOCK_PAD)),
        context = context
    }
end

fun merge_geo(f: !Font, r: !Rend, w: PxPos, h: PxPos, context: OptValue): MergeGeo =
    if w < UI_NARROW_BELOW then
        merge_geo_narrow(f, r, w, h, context)
    else
        merge_geo_wide(f, r, w, h, context)

(* ---- A column's lines: up to two runs of a text ---------------------------------- *)

(* A line of a column: a chunk's edge, or one the context moves off an edge. *)
typedef MergeLine = [v:int | ~1 <= v; v <= MERGE_LINES + OPT_VALUE_MAX] int(v)

(* The lines [lo, hi) of a side; none when hi is not above lo. *)
typedef MergeSpan = @{
    side = MergeSide,
    lo = MergeLine,
    hi = MergeLine
}

(* The unchanged lines a column leaves out; 0 when it shows them all. *)
typedef MergeFolded = natLte(MERGE_LINES + 1)

typedef MergeColumn = @{
    first = MergeSpan,
    second = MergeSpan,
    folded = MergeFolded
}

fun merge_span(side: MergeSide, lo: MergeLine, hi: MergeLine): MergeSpan =
    @{side = side, lo = lo, hi = hi}

fun merge_column(first: MergeSpan, second: MergeSpan, folded: MergeFolded): MergeColumn =
    @{first = first, second = second, folded = folded}

fun merge_is_taken(m: !Merge >> _, c: Nat, side: MergeSide): bool =
    case+ merge_choice(m, c, side) of
      ChoiceTaken() => true
    | ChoicePending() => false
    | ChoiceDeclined() => false

fun merge_is_rejected(m: !Merge >> _, c: Nat, side: MergeSide): bool =
    case+ merge_choice(m, c, side) of
      ChoiceDeclined() => true
    | ChoicePending() => false
    | ChoiceTaken() => false

(* An unchanged run: whole when short, else its first and last ctx lines. *)
fun merge_same_column(k: MergeChunk, ctx: OptValue): MergeColumn = let
    val lo = k.blo
    val hi = k.bhi
    val n = arith_sub(hi, lo)
    val kept = arith_mul(ctx, 2)
in
    if n <= arith_add(kept, 1) then
        merge_column(merge_span(MergeBase, lo, hi), merge_span(MergeBase, 0, 0), 0)
    else
        merge_column(
            merge_span(MergeBase, lo, arith_add(lo, ctx)),
            merge_span(MergeBase, arith_sub(hi, ctx), hi),
            arith_sub(n, kept)
        )
end

(* The result column of a change: what the choices so far give. *)
fun merge_result_column(m: !Merge >> _, c: Nat, k: MergeChunk, ctx: OptValue): MergeColumn = let
    val ours = merge_is_taken(m, c, MergeOurs)
    val theirs = merge_is_taken(m, c, MergeTheirs)
    val none = merge_span(MergeBase, 0, 0)
    val base = merge_span(MergeBase, k.blo, k.bhi)
    val o = merge_span(MergeOurs, k.olo, k.ohi)
    val t = merge_span(MergeTheirs, k.tlo, k.thi)
in
    case+ k.kind of
    | ChunkSame() => merge_same_column(k, ctx)
    | ChunkOurs() => merge_column(if ours then o else base, none, 0)
    | ChunkAgreed() => merge_column(if ours then o else base, none, 0)
    | ChunkTheirs() => merge_column(if theirs then t else base, none, 0)
    | ChunkConflict() =>
        if ours andalso theirs then
            merge_column(o, t, 0)
        else
            merge_column(if ours then o else if theirs then t else base, none, 0)
end

(* The three columns of the window. *)
datatype MergePlace =
    | PlaceOurs
    | PlaceResult
    | PlaceTheirs

(* What chunk c shows in one of them. *)
fun merge_side_column(
    m: !Merge >> _,
    c: Nat,
    k: MergeChunk,
    place: MergePlace,
    ctx: OptValue
): MergeColumn =
    case+ k.kind of
    | ChunkSame() => merge_same_column(k, ctx)
    | ChunkOurs() => merge_change_column(m, c, k, place, ctx)
    | ChunkTheirs() => merge_change_column(m, c, k, place, ctx)
    | ChunkAgreed() => merge_change_column(m, c, k, place, ctx)
    | ChunkConflict() => merge_change_column(m, c, k, place, ctx)
and merge_change_column(
    m: !Merge >> _,
    c: Nat,
    k: MergeChunk,
    place: MergePlace,
    ctx: OptValue
): MergeColumn =
    case+ place of
    | PlaceOurs() =>
        merge_column(merge_span(MergeOurs, k.olo, k.ohi), merge_span(MergeBase, 0, 0), 0)
    | PlaceResult() => merge_result_column(m, c, k, ctx)
    | PlaceTheirs() =>
        merge_column(merge_span(MergeTheirs, k.tlo, k.thi), merge_span(MergeBase, 0, 0), 0)

(* ---- Wrapped lines ---------------------------------------------------------------- *)

fun merge_line_rows(
    f: !Font,
    r: !Rend,
    m: !Merge >> _,
    side: MergeSide,
    line: MergeLine,
    w: PxPos
): [r:int | 1 <= r; r <= 4096] int(r) = let
    var text: Buf = buf_make(128)
    var seg: Buf = buf_make(128)
    val () = merge_line(m, side, line, text)
    val @(rows, _) = name_tip_measure(MERGE_WRAP_FUEL, f, r, text, 0, w, seg, 0, 0)
    val () = buf_free(text)
    val () = buf_free(seg)
in
    max(1, rows)
end

(* A count of wrapped rows with more on top, cut at WINDOW_Y_MAX: so many rows are already higher
   than the layout may be (merge_place_after). *)
fun merge_rows_add(rows: WindowH, more: natLte(4096)): WindowH =
    docpx_height(llint_of_int(rows) + llint_of_int(more))

(* Where the chunk after one at y, h high, starts; also the height of all up to there. Exact within
   WINDOW_Y_MAX, else cut there: the chunks past it lie below the last scroll. *)
fun merge_place_after(y: WindowH, h: WindowH): WindowH =
    docpx_height(llint_of_int(y) + llint_of_int(h))

(* The wrapped rows of the lines [line, hi), on top of rows. *)
fun merge_span_rows{i,h:int | ~1 <= i; h <= MERGE_LINES + OPT_VALUE_MAX} .<max(h-i,0)>. (
    f: !Font,
    r: !Rend,
    m: !Merge >> _,
    side: MergeSide,
    line: int(i),
    hi: int(h),
    w: PxPos,
    rows: WindowH
): WindowH =
    if line >= hi then
        rows
    else let
        val more = merge_line_rows(f, r, m, side, line, w)
    in
        merge_span_rows(f, r, m, side, arith_add(line, 1), hi, w, merge_rows_add(rows, more))
    end

fun merge_column_rows(f: !Font, r: !Rend, m: !Merge >> _, col: MergeColumn, w: PxPos): WindowH = let
    val first = col.first
    val second = col.second
    val marker = (if col.folded > 0 then 1 else 0): natLte(1)
    val above = merge_span_rows(f, r, m, first.side, first.lo, first.hi, w, marker)
in
    merge_span_rows(f, r, m, second.side, second.lo, second.hi, w, above)
end

fun merge_text_w(g: MergeGeo): PxPos = max(20, arith_sub(g.col_w, arith_mul(MERGE_LINE_PAD, 2)))

fun merge_chunk_height(f: !Font, r: !Rend, g: MergeGeo, m: !Merge >> _, c: Nat): WindowH = let
    val k = merge_chunk(m, c)
    val w = merge_text_w(g)
    val ours = merge_column_rows(f, r, m, merge_side_column(m, c, k, PlaceOurs, g.context), w)
    val mid = merge_column_rows(f, r, m, merge_side_column(m, c, k, PlaceResult, g.context), w)
    val theirs = merge_column_rows(f, r, m, merge_side_column(m, c, k, PlaceTheirs, g.context), w)
    val result = (if g.over > 0 then 0 else mid): WindowH
    val rows = max(1, max(ours, max(result, theirs)))
    val text_h = docpx_height(docpx_rows(rows, g.lh))
    val change = (
        case+ k.kind of
        | ChunkSame() => false
        | ChunkOurs() => true
        | ChunkTheirs() => true
        | ChunkAgreed() => true
        | ChunkConflict() => true
    ): bool
in
    merge_place_after(
        (
            if not(change) then
                text_h
            else if g.over > 0 then
                merge_place_after(text_h, g.over)
            else
                max(text_h, g.choice)
        ): WindowH,
        arith_mul(MERGE_BLOCK_PAD, 2)
    )
end

(* The y (from the top of the body) and height of every chunk, then the total. *)
fun merge_layout_from{k,c,n:nat | k + c <= n; n <= MERGE_CHUNKS}{l:addr} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    g: MergeGeo,
    m: !Merge >> _,
    rows: !arrayptr(ChunkPlace, l, n),
    c: int(c),
    y: WindowH
): WindowH =
    if left = 0 then
        y
    else let
        val h = merge_chunk_height(f, r, g, m, c)
        val () = arrayptr_set_at_gint<ChunkPlace>(rows, c, @{top = y, height = h})
    in
        merge_layout_from(left - 1, f, r, g, m, rows, arith_add(c, 1), merge_place_after(y, h))
    end

(* ---- The window's state ------------------------------------------------------------ *)

fun merge_close(s: &App_record >> _): void = let
    val old = s.merge
    val () = s.merge := MergeClosed()
in
    merge_slot_free(old)
end

fun merge_open_window(
    s: &App_record >> _,
    path: !Buf,
    base: Buf,
    ours: Buf,
    theirs: Buf
): void = let
    val () = merge_close(s)
    val m = merge_open(base, ours, theirs)
    val places = merge_places_make(merge_chunks(m))
    val old = s.merge
    val () = s.merge := MergeShown(buffer_clone(path), m, 0, places, ~1, 0)
in
    merge_slot_free(old)
end

(* The layout is made again when the width changed or a choice did (width ~1). *)
fun merge_relayout(f: !Font, r: !Rend, g: MergeGeo, s: &App_record >> _): void =
    case+ s.merge of
    | MergeClosed() => ()
    | @MergeShown(_, m, scroll, rows, width, total) => let
            val laid = (
                if width <> g.col_w then let
                    val+ MergePlaces(places, n) = rows
                in
                    merge_layout_from(n, f, r, g, m, places, 0, 0)
                end else
                    total
            ): WindowH
            val () = total := laid
            val () = width := g.col_w
            (* clamp: a merge that fits the window has no scroll range *)
            val limit = max(0, arith_sub(total, g.body_h))
            (* clamp: a scroll past the last line (a shorter layout) stops there *)
            val () = scroll := min(limit, scroll)
            prval () = fold@(s.merge)
        in
        end

(* ---- Drawing ----------------------------------------------------------------------- *)

fun merge_paint_wrapped{k:nat}{s:nat} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    text: &Buf >> _,
    st: int(s),
    w: UiLen,
    seg: &Buf >> _,
    x: DrawPlace,
    y: WindowY,
    lh: PxNat,
    col: uint
): void = let
    val n = buf_len(text)
in
    if left = 0 then
        ()
    else if st >= n then
        ()
    else let
        val en = name_tip_line_end(f, r, text, st, n, w, seg)
        val () = draw_buf_range(f, r, text, st, en, x, y, col, seg)
    in
        merge_paint_wrapped(
            left - 1,
            f,
            r,
            text,
            en,
            w,
            seg,
            x,
            docpx_window(y, llint_of_int(lh), 0LL),
            lh,
            col
        )
    end
end

fun merge_draw_text_line(
    f: !Font,
    r: !Rend,
    text: &Buf >> _,
    x: DrawPlace,
    y: WindowY,
    w: PxPos,
    lh: PxNat,
    col: uint,
    seg: &Buf >> _
): [n:int | 1 <= n; n <= 4096] int(n) = let
    val @(rows, _) = name_tip_measure(MERGE_WRAP_FUEL, f, r, text, 0, w, seg, 0, 0)
    val () = merge_paint_wrapped(MERGE_WRAP_FUEL, f, r, text, 0, w, seg, x, y, lh, col)
in
    max(1, rows)
end

(* The lines [line, hi) from y; lines outside the body are measured, not painted. *)
fun merge_draw_span{i,h:int | ~1 <= i; h <= MERGE_LINES + OPT_VALUE_MAX} .<max(h-i,0)>. (
    f: !Font,
    r: !Rend,
    g: MergeGeo,
    m: !Merge >> _,
    side: MergeSide,
    line: int(i),
    hi: int(h),
    x: DrawPlace,
    y: WindowY,
    col: uint
): WindowY =
    if line >= hi then
        y
    else if y >= arith_add(g.body_y, g.body_h) then
        y
    else let
        var text: Buf = buf_make(128)
        var seg: Buf = buf_make(128)
        val () = merge_line(m, side, line, text)
        val w = merge_text_w(g)
        val rows = merge_draw_text_line(f, r, text, x, y, w, g.lh, col, seg)
        val () = buf_free(text)
        val () = buf_free(seg)
    in
        merge_draw_span(
            f,
            r,
            g,
            m,
            side,
            arith_add(line, 1),
            hi,
            x,
            docpx_window(y, docpx_rows(rows, g.lh), 0LL),
            col
        )
    end

fun merge_draw_marker(
    f: !Font,
    r: !Rend,
    g: MergeGeo,
    x: DrawPlace,
    y: WindowY,
    folded: MergeFolded
): WindowY = let
    var b: Buf = buf_make(32)
    val () = buffer_append_string(b, "⋯ ")
    val () = buffer_append_integer(b, folded)
    val () = buffer_append_string(b, " satır aynı")
    val n = buf_len(b)
    (* why: the drawn width is not needed after painting *)
    val () = seen_int(font_draw_buf(f, r, x, y, b, n, col_muted()))
    val () = buf_free(b)
in
    docpx_window(y, llint_of_int(g.lh), 0LL)
end

fun merge_draw_column(
    f: !Font,
    r: !Rend,
    g: MergeGeo,
    m: !Merge >> _,
    col: MergeColumn,
    x: PxSum,
    y: WindowY,
    color: uint
): void = let
    val tx = arith_add(x, MERGE_LINE_PAD)
    val first = col.first
    val second = col.second
    val y1 = merge_draw_span(f, r, g, m, first.side, first.lo, first.hi, tx, y, color)
    val y2 = (
        if col.folded > 0 then
            merge_draw_marker(f, r, g, tx, y1, col.folded)
        else
            y1
    ): WindowY
in
    (* why: the second span ends the column; its lower edge is not needed *)
    seen_int(merge_draw_span(f, r, g, m, second.side, second.lo, second.hi, tx, y2, color))
end

fun merge_draw_button(
    f: !Font,
    r: !Rend,
    label: string,
    x: UiX,
    y: UiY,
    w: UiLen,
    h: UiLen,
    active: Toggle,
    hover: Toggle
): void = ui_button(f, r, x, y, w, h, label, hover, active)

(* A choice button: its one character keeps almost no padding, so it fits the square. *)
fun merge_draw_choice_button(
    f: !Font,
    r: !Rend,
    label: string,
    x: UiX,
    y: UiY,
    size: UiLen,
    active: Toggle,
    hover: Toggle
): void = let
    val look = widget_look(active, hover)
    val bg = look_color(look, col_accent(), col_surface_hi(), col_surface())
    val edge = look_color(look, col_accent_hi(), col_accent_hi(), col_line())
    val () = rend_rrect_ex(r, x, y, size, size, 9, 9, 9, 9, bg, bg, 1, edge, 1)
in
    ui_draw_fitted_text(
        f,
        r,
        x,
        y,
        size,
        size,
        2,
        2,
        On,
        label,
        if is_on(active) then
            col_white()
        else
            col_heading()
    )
end

(* A button's left edge: a column's, its width and a button on. *)
typedef MergeX = [v:int | ~PX_SUM_MAX <= v; v <= PX_SUM_MAX + 2 * PX_MAX] int(v)

(* The buttons of one side in its gutter: take (">" ours, "<" theirs) and reject "X". *)
fun merge_side_buttons_x(g: MergeGeo, side: MergeSide): MergeX =
    case+ side of
    | MergeOurs() =>
        if g.over > 0 then
            arith_add(g.x_ours, 3)
        else
            arith_add(arith_add(g.x_ours, g.col_w), 3)
    | MergeTheirs() =>
        if g.over > 0 then
            arith_add(g.x_theirs, 3)
        else
            arith_add(arith_add(g.x_mid, g.col_w), 3)
    | MergeBase() => 0

(* Ours: ">" nearest the result is on the left, "X" after it; theirs mirrored. *)
fun merge_take_x(g: MergeGeo, side: MergeSide): UiLen =
    case+ side of
    | MergeOurs() => merge_side_buttons_x(g, side)
    | MergeTheirs() =>
        arith_add(merge_side_buttons_x(g, side), arith_add(g.choice, MERGE_BUTTON_GAP))
    | MergeBase() => 0

fun merge_reject_x(g: MergeGeo, side: MergeSide): UiLen =
    case+ side of
    | MergeOurs() => arith_add(merge_side_buttons_x(g, side), arith_add(g.choice, MERGE_BUTTON_GAP))
    | MergeTheirs() => merge_side_buttons_x(g, side)
    | MergeBase() => 0

fun merge_has_side(kind: ChunkKind, side: MergeSide): bool =
    case+ kind of
    | ChunkSame() => false
    | ChunkOurs() => (
            case+ side of
              MergeOurs() => true
            | MergeTheirs() => false
            | MergeBase() => false
        )
    | ChunkTheirs() => (
            case+ side of
              MergeTheirs() => true
            | MergeOurs() => false
            | MergeBase() => false
        )
    | ChunkAgreed() => (
            case+ side of
              MergeBase() => false
            | MergeOurs() => true
            | MergeTheirs() => true
        )
    | ChunkConflict() =>
        case+ side of
          MergeBase() => false
        | MergeOurs() => true
        | MergeTheirs() => true

fun merge_draw_choice(
    f: !Font,
    r: !Rend,
    g: MergeGeo,
    m: !Merge >> _,
    c: Nat,
    kind: ChunkKind,
    side: MergeSide,
    y: WindowY,
    hx: Px,
    hy: PxSum
): void =
    if not(merge_has_side(kind, side)) then
        ()
    else let
        val stacked = g.over > 0
        val take = (
            case+ side of
              MergeOurs() => if stacked then "✓" else ">"
            | MergeTheirs() => if stacked then "✓" else "<"
            | MergeBase() => ""
        ): string
        val tx = merge_take_x(g, side)
        val rx = merge_reject_x(g, side)
        val () = merge_draw_choice_button(
            f,
            r,
            take,
            tx,
            y,
            g.choice,
            toggle_of(merge_is_taken(m, c, side)),
            toggle_of(in_rect(hx, hy, tx, y, g.choice, g.choice))
        )
    in
        merge_draw_choice_button(
            f,
            r,
            "X",
            rx,
            y,
            g.choice,
            toggle_of(merge_is_rejected(m, c, side)),
            toggle_of(in_rect(hx, hy, rx, y, g.choice, g.choice))
        )
    end

fun merge_tint(m: !Merge >> _, c: Nat, kind: ChunkKind, side: MergeSide): uint = let
    val decided = merge_is_taken(m, c, side) orelse merge_is_rejected(m, c, side)
in
    if decided then
        col_surface()
    else
        case+ kind of
        | ChunkConflict() => col_danger_soft()
        | ChunkOurs() => col_accent_soft()
        | ChunkTheirs() => col_accent_soft()
        | ChunkAgreed() => col_accent_soft()
        | ChunkSame() => col_surface()
end

fun merge_draw_tints(
    r: !Rend,
    g: MergeGeo,
    m: !Merge >> _,
    c: Nat,
    kind: ChunkKind,
    y: WindowY,
    h: WindowY
): void = let
    val () =
        if merge_has_side(kind, MergeOurs) then
            rend_rect(r, g.x_ours, y, g.col_w, h, merge_tint(m, c, kind, MergeOurs))
        else
            ()
    val () =
        if merge_has_side(kind, MergeTheirs) then
            rend_rect(r, g.x_theirs, y, g.col_w, h, merge_tint(m, c, kind, MergeTheirs))
        else
            ()
in
    if g.over > 0 then
        ()
    else
        case+ kind of
        | ChunkSame() => ()
        | ChunkOurs() => rend_rect(r, g.x_mid, y, g.col_w, h, col_surface())
        | ChunkTheirs() => rend_rect(r, g.x_mid, y, g.col_w, h, col_surface())
        | ChunkAgreed() => rend_rect(r, g.x_mid, y, g.col_w, h, col_surface())
        | ChunkConflict() => rend_rect(r, g.x_mid, y, g.col_w, h, col_surface())
end

fun merge_draw_chunk(
    f: !Font,
    r: !Rend,
    g: MergeGeo,
    m: !Merge >> _,
    c: Nat,
    y: WindowY,
    h: WindowH,
    hx: Px,
    hy: PxSum
): void = let
    val k = merge_chunk(m, c)
    val ty = docpx_window(y, llint_of_int(MERGE_BLOCK_PAD), 0LL)
    val () = merge_draw_tints(r, g, m, c, k.kind, y, docpx_offset(llint_of_int(h), 2LL))
    val color = (
        case+ k.kind of
        | ChunkSame() => col_muted()
        | ChunkOurs() => col_text()
        | ChunkTheirs() => col_text()
        | ChunkAgreed() => col_text()
        | ChunkConflict() => col_text()
    ): uint
    val over = (
        case+ k.kind of
        | ChunkSame() => 0
        | ChunkOurs() => g.over
        | ChunkTheirs() => g.over
        | ChunkAgreed() => g.over
        | ChunkConflict() => g.over
    ): PxNat
    val text_y = docpx_window(ty, llint_of_int(over), 0LL)
    val () = merge_draw_column(
        f,
        r,
        g,
        m,
        merge_side_column(m, c, k, PlaceOurs, g.context),
        g.x_ours,
        text_y,
        color
    )
    val () =
        if g.over > 0 then
            ()
        else
            merge_draw_column(
                f,
                r,
                g,
                m,
                merge_side_column(m, c, k, PlaceResult, g.context),
                g.x_mid,
                ty,
                color
            )
    val () = merge_draw_column(
        f,
        r,
        g,
        m,
        merge_side_column(m, c, k, PlaceTheirs, g.context),
        g.x_theirs,
        text_y,
        color
    )
    val () = merge_draw_choice(f, r, g, m, c, k.kind, MergeOurs, ty, hx, hy)
in
    merge_draw_choice(f, r, g, m, c, k.kind, MergeTheirs, ty, hx, hy)
end

(* The top of a chunk in the window: its place in the body, scrolled up. *)
fun merge_chunk_y(g: MergeGeo, place: ChunkPlace, scroll: WindowH): WindowY =
    docpx_window(g.body_y, llint_of_int(place.top), llint_of_int(scroll))

fun merge_draw_chunks{k,c,n:nat | k + c <= n; n <= MERGE_CHUNKS}{l:addr} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    g: MergeGeo,
    m: !Merge >> _,
    rows: !arrayptr(ChunkPlace, l, n),
    c: int(c),
    scroll: WindowH,
    hx: Px,
    hy: PxSum
): void =
    if left = 0 then
        ()
    else let
        val place = arrayptr_get_at_gint<ChunkPlace>(rows, c)
        val y = merge_chunk_y(g, place, scroll)
        val h = place.height
        val () =
            if llint_of_int(y) + llint_of_int(h) > llint_of_int(g.body_y)
                andalso y < arith_add(g.body_y, g.body_h)
            then
                merge_draw_chunk(f, r, g, m, c, y, h, hx, hy)
            else
                ()
    in
        merge_draw_chunks(left - 1, f, r, g, m, rows, arith_add(c, 1), scroll, hx, hy)
    end

(* A column's heading, its short form where the column is too narrow for the whole. *)
fun merge_draw_header(
    f: !Font,
    r: !Rend,
    g: MergeGeo,
    x: PxSum,
    full: string,
    brief: string,
    col: uint
): void = let
    val needed = arith_add(label_px(f, r, full), arith_mul(MERGE_LINE_PAD, 2))
    val label = (if needed <= g.col_w then full else brief): string
in
    ui_draw_fitted_text(f, r, x, g.head_y, g.col_w, g.lh, MERGE_LINE_PAD, 0, Off, label, col)
end

fun merge_draw_titles(f: !Font, r: !Rend, g: MergeGeo, path: !Buf): void = let
    var title: Buf = buf_make(256)
    var name: Buf = buf_make(128)
    val () = base_name(path, name)
    val () = buffer_append_string(title, "Dışarıda değişti: ")
    val () = buffer_append_all(title, name)
    val () = ui_draw_fitted_buf(
        f,
        r,
        arith_add(g.mx, MERGE_PAD),
        arith_add(g.my, MERGE_HEADER_Y),
        arith_sub(g.apply_x, arith_add(g.mx, arith_mul(MERGE_PAD, 2))),
        g.btn_h,
        0,
        0,
        Off,
        title,
        col_heading()
    )
    val () = buf_free(title)
    val () = buf_free(name)
    val () = merge_draw_header(f, r, g, g.x_ours, "Bizim (kaydedilmemiş)", "Bizim", col_accent_hi())
    val () =
        if g.over > 0 then
            ()
        else
            merge_draw_header(f, r, g, g.x_mid, "Sonuç (eski hâlden)", "Sonuç", col_heading())
in
    ui_draw_fitted_text(
        f,
        r,
        g.x_theirs,
        g.head_y,
        g.col_w,
        g.lh,
        MERGE_LINE_PAD,
        0,
        Off,
        "Dışarıdaki",
        col_accent_hi()
    )
end

fun merge_draw_footer(f: !Font, r: !Rend, g: MergeGeo, pending: Nat, hx: Px, hy: PxSum): void = let
    var status: Buf = buf_make(64)
    val () =
        if pending > 0 then let
            val () = buffer_append_integer(status, pending)
        in
            buffer_append_string(status, " karar bekliyor")
        end else
            buffer_append_string(status, "Bütün değişiklikler karara bağlandı")
    val () = ui_draw_fitted_buf(
        f,
        r,
        arith_add(g.mx, MERGE_PAD),
        g.foot_y,
        arith_sub(g.later_x, arith_add(g.mx, arith_mul(MERGE_PAD, 2))),
        g.btn_h,
        0,
        0,
        Off,
        status,
        col_muted()
    )
    val () = buf_free(status)
    val () = merge_draw_button(
        f,
        r,
        "Sonra",
        g.later_x,
        g.foot_y,
        g.later_w,
        g.btn_h,
        Off,
        toggle_of(in_rect(hx, hy, g.later_x, g.foot_y, g.later_w, g.btn_h))
    )
    val ready = pending <= 0
in
    if ready then
        merge_draw_button(
            f,
            r,
            "Onayla",
            g.ok_x,
            g.foot_y,
            g.ok_w,
            g.btn_h,
            On,
            toggle_of(in_rect(hx, hy, g.ok_x, g.foot_y, g.ok_w, g.btn_h))
        )
    else let
        val () = rend_rrect_ex(
            r,
            g.ok_x,
            g.foot_y,
            g.ok_w,
            g.btn_h,
            9,
            9,
            9,
            9,
            col_side(),
            col_side(),
            1,
            col_line(),
            1
        )
    in
        ui_draw_fitted_text(
            f,
            r,
            g.ok_x,
            g.foot_y,
            g.ok_w,
            g.btn_h,
            8,
            8,
            On,
            "Onayla",
            col_muted()
        )
    end
end

fun merge_draw_window(f: !Font, r: !Rend, g: MergeGeo, s: &App_record >> _): void = let
    val hx = s.hoverx
    val hy = s.hovery
in
    case+ s.merge of
    | MergeClosed() => ()
    | @MergeShown(path, m, scroll, rows, _, total) => let
            val () = ui_pane_begin(r, g.mx, g.my, g.dw, g.dh, col_side())
            val () = merge_draw_titles(f, r, g, path)
            val () = merge_draw_button(
                f,
                r,
                "Çakışmayanları uygula",
                g.apply_x,
                arith_add(g.my, MERGE_HEADER_Y),
                g.apply_w,
                g.btn_h,
                Off,
                toggle_of(in_rect(
                    hx,
                    hy,
                    g.apply_x,
                    arith_add(g.my, MERGE_HEADER_Y),
                    g.apply_w,
                    g.btn_h
                ))
            )
            val () = ui_divider(r, g.mx, arith_sub(g.body_y, 6), g.dw, Horizontal)
            val (pf_clip | outer) = rend_clip_push(r, g.mx, g.body_y, g.dw, g.body_h)
            val () = let
                val+ MergePlaces(places, n) = rows
            in
                merge_draw_chunks(n, f, r, g, m, places, 0, scroll, hx, hy)
            end
            val () = rend_clip_pop(pf_clip | r, outer)
            val () =
                if total > g.body_h then
                    ui_scroll_bar(
                        r,
                        arith_sub(arith_add(g.mx, g.dw), 15),
                        g.body_y,
                        12,
                        g.body_h,
                        Vertical,
                        llint_of_int(total),
                        g.body_h,
                        llint_of_int(scroll),
                        Off,
                        Off
                    )
                else
                    ()
            val () = ui_divider(r, g.mx, arith_sub(g.foot_y, 12), g.dw, Horizontal)
            val () = merge_draw_footer(f, r, g, merge_pending(m), hx, hy)
            prval () = fold@(s.merge)
        in
        end
end

fun draw_merge_window(f: !Font, r: !Rend, a: !App, w: PxPos, h: PxPos): void =
    case+ a of
    | @APP(s) => let
            val () =
                if merge_is_open(s) then let
                    val () = font_set_px(f, merge_font_px(s, w))
                    val g = merge_geo(f, r, w, h, s.run.merge_context)
                    val () = merge_relayout(f, r, g, s)
                in
                    merge_draw_window(f, r, g, s)
                end else
                    ()
            val () = font_set_px(f, s.fontpx)
        in
            fold@(a)
        end
