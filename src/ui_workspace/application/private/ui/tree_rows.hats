(* ---- The rows of the file tree, drawn ---- *)

(* The top of a drawn row, which is above the end of the sidebar. *)
stadef TREE_ROWS_END = PX_SUM_MAX + 2 * PX_MAX + 30 + 2 * OPT_VALUE_MAX
typedef TreeRowY = [y:int | ~TREE_TALL_MAX <= y; y <= TREE_ROWS_END] int(y)

(* left = guides still to draw (depth - d). *)
fun draw_inline_guides_m{d,n:nat | d + n <= TREE_DEPTH_MAX} .<n>. (
    left: int(n),
    r: !Rend,
    y: TreeRowY,
    h: PxNat,
    d: int(d),
    indent: OptValue
): void =
    if left = 0 then
        ()
    else let
        val gx = arith_add(18, tree_indent_w(d, indent))
        val () = rend_rect(r, gx, y, 1, h, col_tree_guide())
    in
        draw_inline_guides_m(left - 1, r, y, h, arith_add(d, 1), indent)
    end

(* The name a tree row shows: the last part of its path, a note without ".md". *)
fun tree_row_label(tree: !Buf, off: Sz, n: Sz, mark: DirMark, dst: &Buf >> _): void = let
    var base = buf_make(DRAW_TREE_ROW_BASE_INITIAL_BYTES)
    val () = append_stored(base, tree, off, n, "tree_path")
    val () = base_name(base, dst)
    val () =
        if is_dir_mark(mark, DirNo) then
            strip_md_ext(dst)
        else
            ()
in
    buf_free(base)
end

(* ---- The names of a narrow window ----

   Its sidebar shows every name whole: one too long for a line goes on below, and its row is that much taller. Lines are
   counted only for the rows near the page, each once (tree_lines): presses and the scroll need the heights without the
   renderer, and to measure every name of a large folder would hold the frame up for seconds. *)

(* Where a name begins, and the room it has: a folder tells at the right end whether it is open. *)
fun tree_name_x(
    s: &App_record,
    depth: TreeDepth
): [v:nat | v <= TREE_DEPTH_MAX * OPT_VALUE_MAX + 42] int(v) =
    arith_add(42, tree_indent_w(depth, s.run.tree_indent))

fun tree_name_room(s: &App_record, row: TreeRow): PxPos = let
    val right = (if is_dir_mark(row.dir, DirYes) then 40 else 20): PxNat
in
    max(1, arith_sub(arith_sub(s.sidew, right), tree_name_x(s, row.depth)))
end

fun tree_row_count_lines(s: &App_record >> _, f: !Font, source: TreeSource): TreeLines =
    case+ tree_meta_row(s.tmeta, source) of
    | ~None_vt() => 1
    | ~Some_vt(row) => let
            var text: Buf = buf_make(128)
            val () = tree_row_label(s.tree, row.text_off, row.text_len, row.dir, text)
            val room = tree_name_room(s, row)
            val lines = name_lines(TREE_LINES_MAX, f, text, room)
            val () = buf_free(text)
        in
            lines
        end

fun tree_line_read{c:nat}(b: !BufN(c), row: TreeSource): ByteValue =
    if row < 0 then
        1
    else if row < bufn_len(b) then
        bufn_get(b, row)
    else
        1

fun tree_line_put{c:nat}(b: !BufN(c), row: TreeSource, lines: TreeLines): void =
    if row < 0 then
        ()
    else if row < bufn_len(b) then
        bufn_set(b, row, lines)
    else
        ()

(* From here on the height of the row is known. *)
fun tree_row_measure(s: &App_record >> _, f: !Font, source: TreeSource): void = let
    val () = buf_index_var(s.tree_lines)
    val known = tree_line_read(s.tree_lines, source) > 0
    val () = buf_unindex_var(s.tree_lines)
in
    if known then
        ()
    else let
        val lines = tree_row_count_lines(s, f, source)
        val () = buf_index_var(s.tree_lines)
        val () = tree_line_put(s.tree_lines, source, lines)
    in
        buf_unindex_var(s.tree_lines)
    end
end

(* The visible rows before v, up to the one that reaches room pixels above it. *)
fun tree_measure_above{v:nat | v <= TREE_ROWS_MAX} .<v>. (
    s: &App_record >> _,
    f: !Font,
    v: int(v),
    room: PxSumNat
): void =
    if v = 0 then
        ()
    else let
        val above = arith_sub(v, 1)
        val source = tree_source_for_view(s, above)
        val () = tree_row_measure(s, f, source)
        val tall = tree_row_tall(s, source)
    in
        if tall >= room then
            ()
        else
            tree_measure_above(s, f, above, arith_sub(room, tall))
    end

(* Visible row v and the left - 1 after it, up to the one that reaches room pixels below its top. *)
fun tree_measure_below{n,v:nat | n + v <= 2 * TREE_ROWS_MAX} .<n>. (
    left: int(n),
    s: &App_record >> _,
    f: !Font,
    v: int(v),
    room: [m:int | m <= PX_SUM_MAX + TREE_TALL_MAX] int(m)
): void =
    if left = 0 then
        ()
    else if room <= 0 then
        ()
    else let
        val source = tree_source_for_view(s, v)
        val () = tree_row_measure(s, f, source)
        val rest = arith_sub(room, tree_row_tall(s, source))
    in
        tree_measure_below(left - 1, s, f, arith_add(v, 1), rest)
    end

fun tree_lines_zero{n:nat} .<n>. (b: &Buf >> _, left: int(n)): void =
    if left = 0 then
        ()
    else let
        val () = buf_push(b, 0)
    in
        tree_lines_zero(b, left - 1)
    end

(* A count belongs to the rows, the width and the indent; another size or face of the text drops it (ensure_chrome). *)
fun tree_lines_valid(s: &App_record): bool =
    buf_len(s.tree_lines) = s.tn
        andalso s.tree_fit.w = s.sidew
        andalso s.tree_fit.indent = s.run.tree_indent

fun tree_lines_renew(s: &App_record >> _, f: !Font): void =
    if tree_lines_valid(s) then
        ()
    else let
        val lh = min(TREE_LINE_MOST, font_line_h(f))
        val () = s.tree_fit := @{w = s.sidew, indent = s.run.tree_indent, line = lh}
        val () = buffer_clear(s.tree_lines)
        val rows = s.tn
    in
        tree_lines_zero(s.tree_lines, rows)
    end

fun tree_show_wanted(s: &App_record >> _, f: !Font, h: PxSumPos): void = let
    val wanted = s.tree_show
    val () = s.tree_show := ~1
in
    if wanted < 0 then
        ()
    else let
        (* with the two rows after it (tree_show_uneven) *)
        val after = min(tree_visible_count(s), min(TREE_ROWS_MOST, arith_add(wanted, 3)))
        val room = tree_room(s, h)
        val () = tree_measure_above(s, f, after, room)
    in
        tree_show_uneven(s, wanted, h)
    end
end

(* The heights of the page and of the last page, and the tree within its range. *)
fun ensure_tree_lines(f: !Font, s: &App_record >> _, h: PxSumPos): void =
    if is_off(s.narrow) then
        tree_clamp_scroll(s, h)
    else let
        val () = font_set_px(f, s.fontpx)
        val () = tree_lines_renew(s, f)
        val room = tree_room(s, h)
        val total = tree_visible_count(s)
        val () = tree_measure_above(s, f, total, room)
        val () = tree_show_wanted(s, f, h)
        val first = s.treescroll
        val source = tree_source_for_view(s, first)
        val () = tree_row_measure(s, f, source)
        val () = tree_clamp_scroll(s, h)
        val below = arith_add(room, tree_past_px(s))
        val first = s.treescroll
    in
        tree_measure_below(total, s, f, first, below)
    end

(* ---- Pulled by a finger ---- *)

(* The place down pixels below the top of visible row v, in it or in one of the left - 1 after it. *)
fun tree_place_below{n,v:nat | n + v <= 2 * TREE_ROWS_MAX; v <= TREE_ROWS_MAX} .<n>. (
    left: int(n),
    s: &App_record >> _,
    f: !Font,
    v: int(v),
    down: PxSumNat
): TreePast = let
    val source = tree_source_for_view(s, v)
    val () = tree_row_measure(s, f, source)
    val tall = tree_row_tall(s, source)
in
    if down < tall then
        @{view = v, px = down}
    else if left = 0 then
        @{view = v, px = 0}
    else if v >= TREE_ROWS_MOST then
        @{view = v, px = 0}
    else
        tree_place_below(left - 1, s, f, arith_add(v, 1), arith_sub(down, tall))
end

(* The tree goes by pixels on, below 0 back. *)
fun tree_pulled(s: &App_record >> _, f: !Font, by: WheelStep, h: PxSumPos): void = let
    val () = font_set_px(f, s.fontpx)
    val v = s.treescroll
    val to = arith_add(tree_past_px(s), by)
    val at = (
        if to < 0 then let
            val up = arith_neg(to)
            val () = tree_measure_above(s, f, v, up)
        in
            tree_place_above(s, v, up)
        end else let
            val rows = tree_visible_count(s)
        in
            tree_place_below(rows, s, f, v, to)
        end
    ): TreePast
    val () = tree_place_set(s, at)
in
    tree_clamp_scroll(s, h)
end

(* A row of the sidebar that has the whole of a narrow window, its name in s.scratch: a folder has its picture before the
   name and tells at the right end whether it is open. *)
fun draw_tree_row_wide(
    f: !Font,
    r: !Rend,
    s: &App_record,
    source: TreeSource,
    row_y: TreeRowY,
    sidew: PxPos,
    row: TreeRow
): void = let
    val row_h = tree_row_tall(s, source)
    val chosen = s.sel = source
    val folder = is_dir_mark(row.dir, DirYes)
    val () =
        if chosen then
            rend_rrect(
                r,
                6,
                arith_add(row_y, 2),
                max(1, arith_sub(sidew, 12)),
                arith_sub(row_h, 4),
                8,
                col_accent()
            )
        else
            ()
    val x = arith_add(18, tree_indent_w(row.depth, s.run.tree_indent))
    val col = if chosen then col_white() else col_text()
    val lines = tree_row_lines(s, source)
    val (pf | tall) = arith_mul_bounded{TREE_LINES_MAX,TREE_LINE_MOST}(lines, s.tree_fit.line)
    prval () = mul_nat_nat_nat(pf)
    val name_y = pen_of(arith_add(row_y, px_half(arith_sub(row_h, tall))))
    val room = tree_name_room(s, row)
    val name_x = tree_name_x(s, row.depth)
    val () = name_lines_paint(lines, f, r, s.scratch, room, name_x, name_y, col)
in
    if folder then let
        val () = ui_draw_icon(
            f,
            r,
            UI_ICON_FOLDER,
            x,
            arith_add(row_y, arith_ndiv(arith_sub(row_h, 16), 2)),
            16,
            col_muted()
        )
        val way =
            if tree_row_is_open(s, source) then
                UI_ICON_DOWN_ARROW
            else
                UI_ICON_RIGHT_ARROW
    in
        ui_draw_icon(
            f,
            r,
            way,
            arith_sub(sidew, 32),
            arith_add(row_y, arith_ndiv(arith_sub(row_h, 10), 2)),
            10,
            col_muted()
        )
    end else
        ()
end

fun draw_tree_row_at(
    f: !Font,
    r: !Rend,
    s: &App_record,
    source: TreeSource,
    row_y: TreeRowY,
    sidew: PxPos,
    row: TreeRow
): void = let
    val depth = row.depth
    val mark = row.dir
    val off = row.text_off
    val n = row.text_len
    val is_sel = s.sel = source
    val row_h = tree_row_tall(s, source)
in
    if is_prompt_rename(s.prompt) andalso is_sel then let
        val () = rend_rrect(
            r,
            6,
            arith_add(row_y, 2),
            max(1, arith_sub(sidew, 12)),
            arith_sub(row_h, 4),
            6,
            col_accent_soft()
        )
        val indent = tree_indent_w(depth, s.run.tree_indent)
        val () = draw_inline_guides_m(depth, r, row_y, row_h, 0, s.run.tree_indent)
        val exp_x = arith_add(14, indent)
        val () =
            if is_dir_mark(mark, DirYes) then
                ui_expander(
                    f,
                    r,
                    exp_x,
                    arith_add(row_y, arith_ndiv(arith_sub(row_h, 8), 2)),
                    toggle_of(tree_row_is_open(s, source)),
                    Off
                )
            else
                ()
        val edit_x = arith_add(22, indent)
        val edit_w = max(48, arith_sub(arith_sub(sidew, 10), edit_x))
        val caret = edit_line_caret(s.promptb, s.line_sel)
        val mark = edit_line_mark(s.promptb, s.line_sel)
    in
        ui_line_edit_draw(
            f,
            r,
            edit_x,
            arith_add(row_y, 3),
            edit_w,
            arith_sub(row_h, 6),
            s.promptb,
            caret,
            mark,
            On,
            ""
        )
    end else let
        val () = tree_row_label(s.tree, off, n, mark, s.scratch)
        val icon = UI_ICON_NONE
        val is_hov =
            s.hoverx >= 6
                andalso s.hoverx < arith_sub(sidew, 6)
                andalso s.hovery >= row_y
                andalso s.hovery < arith_add(row_y, row_h)
        val () =
            if is_on(s.narrow) then
                draw_tree_row_wide(f, r, s, source, row_y, sidew, row)
            else
                ui_cell(
                    f,
                    r,
                    6,
                    row_y,
                    arith_sub(sidew, 12),
                    row_h,
                    depth,
                    toggle_of(is_dir_mark(mark, DirYes)),
                    toggle_of(tree_row_is_open(s, source)),
                    icon,
                    buffer_c_string(s.scratch),
                    "",
                    toggle_of(is_sel),
                    toggle_of(is_hov)
                )
        val flashing =
            source = s.tree_flash_row
                andalso s.tree_flash_until_ns > 0LL
                andalso s.now < s.tree_flash_until_ns
    in
        if flashing then
            rend_rect(
                r,
                6,
                arith_add(row_y, 1),
                arith_sub(sidew, 12),
                arith_sub(row_h, 2),
                col_row_flash()
            )
        else
            ()
    end
end

fun draw_tree_row(
    f: !Font,
    r: !Rend,
    s: &App_record,
    source: TreeSource,
    row_y: TreeRowY,
    sidew: PxPos
): void =
    case+ tree_meta_row(s.tmeta, source) of
    | ~Some_vt(row) => draw_tree_row_at(f, r, s, source, row_y, sidew, row)
    | ~None_vt() => ()

(* left = the rows from viewrow on; the next has its top at row_y. The one the end cuts is drawn, as it can be clicked. *)
fun draw_tree_rows{n,v:nat | n + v <= 2 * TREE_ROWS_MAX} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    s: &App_record,
    viewrow: int(v),
    row_y: TreeRowY,
    end_y: PxSumNat,
    sidew: PxPos
): void =
    if left = 0 then
        ()
    else if row_y >= end_y then
        ()
    else let
        val source = tree_source_for_view(s, viewrow)
    in
        if source >= 0 then let
            val () = draw_tree_row(f, r, s, source, row_y, sidew)
            val below = arith_add(row_y, tree_row_tall(s, source))
        in
            draw_tree_rows(left - 1, f, r, s, arith_add(viewrow, 1), below, end_y, sidew)
        end else
            ()
    end

fun draw_sidebar_files(f: !Font, r: !Rend, s: &App_record, sidew: PxPos, h: PxSumPos): void = let
    val top_y = tree_top_y_of(s)
    (* clamp: a window shorter than the tree top leaves no height for rows *)
    val end_y = side_end(s, h)
    val visible_h = max(0, arith_sub(end_y, top_y))
    val () = ensure_tree_lines(f, s, h)
    val first_y = arith_sub(top_y, tree_past_px(s))
    val rows = tree_page_rows(s, h)
    val total = tree_visible_count(s)
    val () = draw_tree_rows(total, f, r, s, s.treescroll, first_y, end_y, sidew)
    val shover =
        s.hoverx >= arith_sub(sidew, UI_SCROLLBAR_HIT_WIDTH)
            andalso s.hoverx < sidew
            andalso s.hovery >= top_y
    val sdrag = is_drag_tree_scroll(s.drag)
in
    if total > rows then
        ui_scroll_bar(
            r,
            arith_sub(sidew, 8),
            top_y,
            8,
            visible_h,
            Vertical,
            llint_of_int(total),
            rows,
            llint_of_int(s.treescroll),
            toggle_of(shover),
            toggle_of(sdrag)
        )
    else
        ()
end

(* The sidebar's ground and edge, drawn inside its clip; the caller pops the clip once the sidebar
   is drawn. *)
fun draw_side_frame(r: !Rend, s: &App_record, h: PxSumPos): ClipPushed = let
    val body_h = arith_sub(h, s.tb_h)
    val (pf_clip | outer) = rend_clip_push(r, 0, s.tb_h, s.sidew, body_h)
    val () = rend_rect(r, 0, s.tb_h, s.sidew, body_h, col_side())
    val () =
        if is_side_search(s.side) orelse is_on(s.narrow) then
            ()
        else
            ui_divider(r, 0, doc_top_y_of(s), s.sidew, Horizontal)
    val active_div =
        is_drag_split(s.drag) orelse (not(is_drag_file(s.drag)) andalso side_divider_hovered(s))
    val () =
        if is_on(s.narrow) then
            ()
        else if active_div then
            rend_rect(r, arith_sub(s.sidew, 3), s.tb_h, 3, body_h, col_accent())
        else
            ui_divider(r, arith_sub(s.sidew, 1), s.tb_h, body_h, Vertical)
in
    (pf_clip | outer)
end

fun side_title(sd: Sidebar): string =
    if is_side_files(sd) then
        "Gezgin"
    else if is_side_search(sd) then
        "Genel Arama"
    else
        "Ayarlar"

fun draw_side_title(f: !Font, r: !Rend, s: &App_record): void =
    ui_draw_fitted_text(
        f,
        r,
        0,
        s.tb_h,
        s.sidew,
        s.hdr_h,
        12,
        12,
        Off,
        side_title(s.side),
        col_heading()
    )
