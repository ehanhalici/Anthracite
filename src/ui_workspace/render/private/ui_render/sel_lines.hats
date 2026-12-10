staload "data_font/text/font_text_draw.sats"

fun draw_selection{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: int,
    oy: int,
    scroll: int,
    lh: PxSumNat,
    scratch: &Buf >> _
): void =
    if visual_layout_refresh(f, r, d) then
        visual_draw_selection(f, r, d, colx, oy, scroll, lh, scratch)
    else
        ()

(* The block caret: the caret's blue, see-through so the character under it stays readable. *)
macdef COL_CARET_BLOCK = col_rgba(0x5C, 0x93, 0xED, 0x70)

(* The bytes of one UTF-8 character from its lead byte (a stray continuation byte is one). *)
fun utf8_char_len(b: int): [n:int | 1 <= n; n <= 4] int(n) =
    if b >= 0xF0 then
        4
    else if b >= 0xE0 then
        3
    else if b >= 0xC0 then
        2
    else
        1

(* The end of an n-byte character at q, cut at the text end t. *)
fun char_end{t,q,n:nat | q < t; t <= SZ_MAX; 1 <= n; n <= 4}(
    t: int(t),
    q: int(q),
    n: int(n)
): [e:int | q < e; e <= t] int(e) = let
    val e0 = q + n
in
    if e0 <= t then e0 else t
end

(* The width of the character at the caret as the editor's face draws it; a zero's advance at a
   line end, at the text end, or for a character the face gives no width. *)
fun caret_cell_w{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    scratch: &Buf >> _
): PxPos = let
    val tl = doc_text_len(d)
in
    case+ text_ix(tl, doc_caret(d)) of
    | @{found = false, at = _} => zero_advance(f, r)
    | @{found = true, at = q} => let
            val b = doc_byte_at(d, q)
        in
            if b = 10 then
                zero_advance(f, r)
            else let
                val e = char_end(tl, q, utf8_char_len(b))
                val () = buffer_clear(scratch)
                val () = doc_buf_push_range_m(d, q, e, scratch)
                val n = buf_len(scratch)
                val w = font_width_buf(f, r, scratch, n)
            in
                if w > 0 then w else zero_advance(f, r)
            end
        end
end

fun draw_caret{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: int,
    oy: int,
    scroll: int,
    lh: PxSumNat,
    shape: CaretShape,
    scratch: &Buf >> _
): void = let
    var cx: int = 0
    var cy: int = 0
    val () = caret_xy(f, r, d, colx, oy, scroll, lh, scratch, cx, cy)
    val bar = if igt(lh, 0) then lh else 1
in
    case+ shape of
    | CaretBar() => rend_rect(r, cx, cy, 2, bar, col_caret())
    | CaretBlock() => rend_rect(r, cx, cy, caret_cell_w(f, r, d, scratch), bar, COL_CARET_BLOCK)
end

fun find_first_vis_m{nD1,tD1:nat}{l:nat}{h:int | l <= h; h <= nD1} .<h-l>. (
    d: !DocOf(nD1, tD1),
    lo: int(l),
    hi: int(h),
    target_y: int
): [r:int | l <= r; r <= h] int(r) =
    if lo < hi then let
        prval () = doc_bounds(d)
        val mid = bsearch_mid_lt(lo, hi)
        val y = doc_node_y_at(d, mid)
        val h = doc_node_height_at(d, mid)
        val known = doc_visual_node_bottom(d, mid)
        val bottom = if known.found then known.value else iadd(y, h)
    in
        if ilt(bottom, target_y) then
            find_first_vis_m(d, mid + 1, hi, target_y)
        else
            find_first_vis_m(d, lo, mid, target_y)
    end else
        lo

(* The first node of [0, hi) whose bottom reaches target_y; 0 when hi is past the node table. *)
fun find_first_vis{nD1,tD1:nat}{h:nat}(
    d: !DocOf(nD1, tD1),
    hi: int(h),
    target_y: int
): [r:nat | r <= h] int(r) =
    if hi <= doc_node_count(d) then
        find_first_vis_m(d, 0, hi, target_y)
    else
        0

fun rewind_line_start_m{nD1,tD1:nat}{i:nat | i <= nD1} .<i>. (
    d: !DocOf(nD1, tD1),
    idx: int(i),
    target_line: int
): int =
    if idx <= 0 then
        0
    else let
        val prev = idx - 1
        val pline = doc_line_of(d, doc_node_start_at(d, prev))
    in
        if ieq(pline, target_line) then
            rewind_line_start_m(d, prev, target_line)
        else
            idx
    end

implement first_vis_node(d, scroll) = let
    val n = doc_nnodes(d)
in
    if ile(n, 0) then
        0
    else if ile(scroll, 0) then
        0
    else let
        val raw_idx = find_first_vis(d, n, scroll)
    in
        if raw_idx >= n then
            raw_idx
        else (
            case+ node_ix(doc_node_count(d), raw_idx) of
            | @{found = true, at = x} =>
                rewind_line_start_m(d, x, doc_line_of(d, doc_node_start_at(d, x)))
            | @{found = false, at = _} => raw_idx
        )
    end
end

fun draw_flash_line{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    oy: int,
    scroll: int,
    lh: PxSumNat,
    ox: int,
    colx: int,
    pw: int,
    ph: int,
    scratch: &Buf >> _,
    now: Instant,
    colw: int
): void = let
    var f_st: int = 0
    var f_en: int = 0
    val fl = doc_get_flash_span(d, now, f_st, f_en)
in
    if ige(fl, 0) andalso ilt(fl, doc_nlines(d)) then let
        val fy = isub(iadd(oy, doc_line_y(d, fl)), scroll)
        val fh = imax(lh, doc_line_step(d, fl))
        val () = rend_rect(r, colx, fy, colw, fh, col_flash_line())
        val wcol = col_flash_word()
    in
        if igt(f_en, f_st) then (
            if visual_layout_refresh(f, r, d) then
                visual_draw_band(f, r, d, f_st, f_en, colx, oy, scroll, lh, ph, 0, 0, wcol, scratch)
            else
                ()
        ) else
            ()
    end else
        ()
end

fun draw_doc_content{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh: PxSumNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    viewmode: ViewMode,
    column: TextColumn,
    py: &int >> _,
    pa: &int >> _,
    pen_x: &int >> _,
    pen_line: &int >> _,
    hovy: int
): void = let
    val colx = column.x
    val now = cache_frame_now(c)
    val () = draw_flash_line(f, r, d, oy, scroll, lh, ox, colx, pw, ph, scratch, now, column.w)
in
    if doc_nnodes(d) > 0 then let
        val start_i = first_vis_node(d, scroll)
    in
        draw_nodes_impl(
            f,
            r,
            d,
            ox,
            oy,
            pw,
            ph,
            scroll,
            lh,
            vault,
            c,
            scratch,
            start_i,
            py,
            pa,
            pen_x,
            pen_line,
            viewmode,
            hovy,
            column
        )
    end else if visual_layout_refresh(f, r, d) then
        (* the drawn width is not needed here *)
        seen_int(visual_draw_slice(
            f,
            r,
            d,
            0,
            doc_text_len(d),
            colx,
            oy,
            scroll,
            lh,
            ph,
            col_text(),
            scratch
        ))
    else
        ()
end

(* The reading view (heading_top_pad.hats declares it). *)
implement draw_read_view(f, r, d, view, selection, vault, c, scratch, viewmode, hovy) = let
    var py: int = view.y
    var pa: int = 0
    var pen_x: int = view.column.x
    var pen_line: int = ~1
    val () =
        case+ selection of
        | ReadSelectionOwn() =>
            draw_selection(f, r, d, view.column.x, view.y, view.scroll, view.lh, scratch)
        | ReadSelectionNone() => ()
    val () = draw_doc_content(
        f,
        r,
        d,
        view.x,
        view.y,
        view.w,
        view.h,
        view.scroll,
        view.lh,
        vault,
        c,
        scratch,
        viewmode,
        view.column,
        py,
        pa,
        pen_x,
        pen_line,
        hovy
    )
    val () = (* the last pen position after the final node is not needed *) seen_int(py)
    val () = seen_int(pa)
in
end

(* Line numbers stay faint beside the text; the caret's line number is the caret's blue. *)
macdef COL_GUTTER_FAINT = col_rgba(0x8E, 0x90, 0x96, 0x48)

macdef COL_GUTTER_CARET = col_rgba(0x5B, 0x92, 0xEC, 0xFF)

(* The caret's line, or ~1 when no line number is marked (read view, inactive cursor). *)
typedef GutterCaret = [c:int | c >= ~1] int(c)

fun gutter_color{l:nat}(line: int(l), caret: GutterCaret): uint =
    if line = caret then
        COL_GUTTER_CARET
    else
        COL_GUTTER_FAINT

(* Whether the indent guides are drawn: in the edit view only. *)
datatype GuideMode =
    | GuidesOff
    | GuidesOn

(* One indent guide: a 1 px line down the whole line, at the x of the text offset p. *)
fun draw_guide_at{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int,
    colx: int,
    oy: int,
    scroll: int,
    yy: int,
    step: int,
    scratch: &Buf >> _
): void = let
    val pt = visual_offset_point(f, d, p, colx, oy, scroll, scratch)
in
    rend_rect(r, pt.x, yy, 1, step, col_tree_guide())
end

(* The guides of a line's leading spaces and tabs from p: one at every indent level, that is
   where the count k of spaces since the last level (or tab) is 0. A tab starts a new level. *)
fun draw_guides_m
    {nD1,tD1:nat}
    {p:nat}
    {t:int | p <= t; t <= tD1}
    {k:nat}
    {s:int | k < s; s <= 8}
    .<t-p>.
(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    t: int(t),
    k: int(k),
    indent: int(s),
    colx: int,
    oy: int,
    scroll: int,
    yy: int,
    step: int,
    scratch: &Buf >> _
): void =
    if p < t then let
        prval () = doc_bounds(d)
        val b = doc_byte_at(d, p)
    in
        if b = 32 orelse b = 9 then let
            val () =
                if k = 0 then
                    draw_guide_at(f, r, d, p, colx, oy, scroll, yy, step, scratch)
                else
                    ()
            val next = (
                if b = 9 then
                    0
                else if k + 1 < indent then
                    k + 1
                else
                    0
            ): [j:nat | j < s] int(j)
        in
            draw_guides_m(f, r, d, p + 1, t, next, indent, colx, oy, scroll, yy, step, scratch)
        end else
            ()
    end else
        ()

(* The indent guides of a line with leading whitespace; a line without (a blank one too) has
   none. *)
fun draw_line_guides{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    line: int,
    indent: IndentSpaces,
    colx: int,
    oy: int,
    scroll: int,
    yy: int,
    step: int,
    scratch: &Buf >> _
): void = let
    val t = doc_text_len(d)
    val s = doc_line_start(d, line)
in
    if s < t then
        draw_guides_m(f, r, d, s, t, 0, indent, colx, oy, scroll, yy, step, scratch)
    else
        ()
end

fun draw_gutter_num{l:nat | l < DOC_LINE_MAX}(
    f: !Font,
    r: !Rend,
    line: int(l),
    colx: int,
    yy: int,
    color: uint,
    scratch: &Buf >> _
): void = let
    val () = buffer_clear(scratch)
    val () = buffer_append_integer(scratch, line + 1)
    val slen = buf_len(scratch)
    val tw = font_width_buf(f, r, scratch, slen)
    val num_end = gutter_num_end_x(f, r, colx)
    val tx = isub(num_end, tw)
in
    (* the drawn width is not needed here *)
    seen_int(font_draw_buf(f, r, tx, yy, scratch, slen, color))
end

fun draw_gutter_line{nD1,tD1:nat}{l:nat | l < DOC_LINE_MAX}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    line: int(l),
    colx: int,
    oy: int,
    scroll: int,
    ph: int,
    caret: GutterCaret,
    guides: GuideMode,
    indent: IndentSpaces,
    scratch: &Buf >> _
): void = let
    val step = doc_line_step(d, line)
in
    if step > 0 then let
        val yy = isub(iadd(oy, doc_line_y(d, line)), scroll)
    in
        if ilt(yy, isub(oy, step)) orelse igt(yy, iadd(oy, ph)) then
            ()
        else let
            val () =
                case+ guides of
                | GuidesOn() =>
                    draw_line_guides(f, r, d, line, indent, colx, oy, scroll, yy, step, scratch)
                | GuidesOff() => ()
        in
            draw_gutter_num(f, r, line, colx, yy, gutter_color(line, caret), scratch)
        end
    end else
        ()
end

fun draw_gutter_range_m{nD1,tD1:nat}{i:nat}{n:int | i <= n; n <= DOC_LINE_MAX} .<n-i>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    li: int(i),
    en: int(n),
    colx: int,
    oy: int,
    scroll: int,
    ph: int,
    caret: GutterCaret,
    guides: GuideMode,
    indent: IndentSpaces,
    scratch: &Buf >> _
): void =
    if li < en then let
        val () = draw_gutter_line(f, r, d, li, colx, oy, scroll, ph, caret, guides, indent, scratch)
    in
        draw_gutter_range_m(
            f,
            r,
            d,
            li + 1,
            en,
            colx,
            oy,
            scroll,
            ph,
            caret,
            guides,
            indent,
            scratch
        )
    end else
        ()

fun draw_line_gutter{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh: PxSumNat,
    caret: GutterCaret,
    guides: GuideMode,
    indent: IndentSpaces,
    scratch: &Buf >> _
): void = let
    val n = doc_nlines(d)
    (* clamp: the line before the first visible one does not exist when the view is within one line of the document top *)
    val first = line_at_y_fast(d, scroll, lh)
    val start_li = (if first > 0 then first - 1 else 0): [k:nat | k < DOC_LINE_MAX] int(k)
    val past = line_at_y_fast(d, iadd(scroll, ph), lh) + 2
    val end_li = (if n < past then n else past): [k:nat | k <= DOC_LINE_MAX] int(k)
in
    if start_li <= end_li then
        draw_gutter_range_m(
            f,
            r,
            d,
            start_li,
            end_li,
            colx,
            oy,
            scroll,
            ph,
            caret,
            guides,
            indent,
            scratch
        )
    else
        ()
end

fun draw_document_prepared_ex{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh: PxSumNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    viewmode: ViewMode,
    height: int,
    column: TextColumn,
    shover: Toggle,
    sdrag: Toggle,
    hovy: int,
    look: EditorLook
): void = let
    val colx = column.x
    val () = rend_clip_push(r, ox, oy, pw, ph)
    val show_active = is_view_edit(viewmode) andalso doc_cursor_active(d)
    val caret: GutterCaret =
        if show_active then
            doc_line_of(d, doc_caret(d))
        else
            ~1
    (* the guides read the visual rows: the edit view brings them up to date first *)
    val guides =
        if is_view_edit(viewmode) andalso visual_layout_refresh(f, r, d) then
            GuidesOn()
        else
            GuidesOff()
    val () =
        draw_line_gutter(f, r, d, colx, oy, pw, ph, scroll, lh, caret, guides, look.indent, scratch)
    val selection =
        if is_view_read(viewmode) orelse doc_cursor_active(d) then
            ReadSelectionOwn()
        else
            ReadSelectionNone()
    val view = @{x = ox, y = oy, w = pw, h = ph, scroll = scroll, column = column, lh = lh}
    val () = draw_read_view(f, r, d, view, selection, vault, c, scratch, viewmode, hovy)
    val () =
        if show_active then
            draw_caret(f, r, d, colx, oy, scroll, lh, look.caret, scratch)
        else
            ()
    val () = rend_clip_pop(r)
in
    if igt(height, ph) then
        ui_scroll_bar(
            r,
            isub(iadd(ox, pw), 8),
            oy,
            8,
            ph,
            Vertical,
            height,
            ph,
            scroll,
            shover,
            sdrag
        )
    else
        ()
end

(* The work scope of a reading view of d whose top is at scroll, ph high: the document's own,
   anchored on the line at its top (none before its first layout), so the band around the view is
   laid out first and shaped heights move the line and the view together. *)
fun read_view_scope{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    enabled: bool,
    scroll: int,
    ph: int,
    lh: PxSumNat
): EmbedWorkScope = let
    val line =
        if doc_layout_cache_height(d) > 0 then
            line_at_y_fast(d, scroll, lh)
        else
            ~1
in
    @{
        active = enabled,
        document = doc_identity(d),
        anchorLine = line,
        scroll = isub(scroll, if ilt(line, 0) then 0 else doc_line_y(d, line)),
        height = ph,
        foreground = true,
        childDelta = 0,
        band = EmbedWorkVisible()
    }
end

fun draw_document_scrolled_ex{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh0: PxSumNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode,
    shover: Toggle,
    sdrag: Toggle,
    hovy: int,
    look: EditorLook,
    out_h: &int >> _
): int = let
    val lh: PxSumNat =
        if font_text_active(f) then
            font_document_line_px(f, lh0)
        else
            lh0
    val colx = editor_colx(f, r, ox, pw, look.columns)
    val width = editor_colw(f, r, ox, pw, look.columns)
    val state = work_state(c)
    val scope = read_view_scope(d, state.enabled, scroll, ph, lh)
    val () = work_set_scope(c, scope)
    val raw_height = prepare_document_layout(f, d, c, r, vault, lh, width, mode)
    (* clamp: a document shorter than one line has no scroll range *)
    val max_scroll = imax(0, isub(raw_height, lh))
    val anchored =
        if state.enabled then
            (* clamp: a scroll above the top (overscroll, or a deferred layout anchored above line 0) pins the view at 0 *)
            imin(max_scroll, imax(0, work_top(d, scope)))
        else
            (* clamp: a scroll above the top (overscroll, or a deferred layout anchored above line 0) pins the view at 0 *)
            imin(max_scroll, imax(0, scroll))
    val view = follow_view(
        f,
        r,
        d,
        c,
        vault,
        lh,
        width,
        mode,
        ph,
        scope,
        @{top = anchored, height = raw_height}
    )
    val adjusted = view.top
    (* clamp: a pane shorter than one line leaves no bottom padding *)
    val total_height = iadd(view.height, imax(0, isub(ph, lh)))
    val () = out_h := total_height
    val () = draw_document_prepared_ex(
        f,
        r,
        d,
        ox,
        oy,
        pw,
        ph,
        adjusted,
        lh,
        vault,
        c,
        scratch,
        mode,
        total_height,
        @{x = colx, w = width},
        shover,
        sdrag,
        hovy,
        look
    )
    val () = work_set_scope(c, state.scope)
in
    adjusted
end

fun draw_document_scrolled{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    lh0: PxSumNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode
): int = let
    var dummy_h: int = 0
in
    draw_document_scrolled_ex(
        f,
        r,
        d,
        ox,
        oy,
        pw,
        ph,
        scroll,
        lh0,
        vault,
        c,
        scratch,
        mode,
        Off,
        Off,
        ~1,
        editor_look_default(),
        dummy_h
    )
end

implement draw_doc(f, r, d, ox, oy, pw, ph, scroll, lh, vault, c, scratch, mode) =
    (* the drawn width is not needed here *)
    seen_int(draw_document_scrolled(f, r, d, ox, oy, pw, ph, scroll, lh, vault, c, scratch, mode))

(* How a tab frame is drawn: the active tab, the tab under the pointer, or a plain one. *)
datatype TabLook =
      TabLookActive
    | TabLookHovered
    | TabLookPlain

(* The left edge of a frame: a separator line follows a plain frame, nothing follows the others. *)
datatype TabEdge =
      TabEdgeSeparated
    | TabEdgeBare

fun tab_edge_after(look: TabLook): TabEdge =
    case+ look of
    | TabLookPlain() => TabEdgeSeparated()
    | TabLookActive() => TabEdgeBare()
    | TabLookHovered() => TabEdgeBare()

fun draw_tab_bg_and_sep(
    r: !Rend,
    bx: int,
    tab_w: int,
    tb_h: int,
    look: TabLook,
    edge: TabEdge
): void =
    case+ look of
    | TabLookActive() => let
            val () = rend_rrect_ex(
                r,
                bx,
                4,
                tab_w,
                isub(tb_h, 4),
                8,
                8,
                0,
                0,
                col_bg(),
                col_bg(),
                1,
                col_line(),
                1
            )
        in
            rend_rect(r, iadd(bx, 1), isub(tb_h, 1), isub(tab_w, 2), 1, col_bg())
        end
    | TabLookHovered() => rend_rrect(
            r,
            iadd(bx, 2),
            6,
            imax(1, isub(tab_w, 4)),
            imax(1, isub(tb_h, 12)),
            6,
            col_tab_hover()
        )
    | TabLookPlain() => (
            case+ edge of
            | TabEdgeSeparated() => rend_rect(r, bx, idiv(isub(tb_h, 16), 2), 1, 16, col_line())
            | TabEdgeBare() => ()
        )

fun draw_tab_close_btn(
    f: !Font,
    r: !Rend,
    bx: int,
    tab_w: int,
    tb_h: int,
    hx: int,
    hy: int
): void = let
    val pill_x = isub(iadd(bx, tab_w), 22)
    val pill_y = idiv(isub(tb_h, 18), 2)
    val over_x =
        ige(hx, isub(iadd(bx, tab_w), 24))
            andalso ilt(hx, iadd(bx, tab_w))
            andalso ige(hy, 0)
            andalso ilt(hy, tb_h)
    val () =
        if over_x then
            rend_rrect(r, pill_x, pill_y, 18, 18, 5, col_surface_hi())
        else
            ()
    val xcol = if over_x then col_heading() else col_muted()
in
    ui_draw_icon(f, r, UI_ICON_CLOSE, isub(iadd(bx, tab_w), 17), idiv(isub(tb_h, 8), 2), 8, xcol)
end

fun tab_is_hovered(bx: int, tab_w: int, tb_h: int, hx: int, hy: int): bool =
    ige(hx, bx) andalso ilt(hx, iadd(bx, tab_w)) andalso ige(hy, 0) andalso ilt(hy, tb_h)

fun tab_look(i: int, active: int, bx: int, tab_w: int, tb_h: int, hx: int, hy: int): TabLook =
    if ieq(i, active) then
        TabLookActive()
    else if tab_is_hovered(bx, tab_w, tb_h, hx, hy) then
        TabLookHovered()
    else
        TabLookPlain()

fun draw_tab_frame_hover(
    f: !Font,
    r: !Rend,
    title: !Buf,
    bx: int,
    tab_w: int,
    tb_h: int,
    hx: int,
    hy: int,
    look: TabLook,
    edge: TabEdge
): void = let
    val () = draw_tab_bg_and_sep(r, bx, tab_w, tb_h, look, edge)
    val title_h = isub(tb_h, 8)
in
    case+ look of
    | TabLookActive() => let
            (* the active tab under the pointer also shows its close button *)
            val hovered = tab_is_hovered(bx, tab_w, tb_h, hx, hy)
            val pad_r = if hovered then 26 else 8
            val () =
                ui_draw_fitted_buf(f, r, bx, 4, tab_w, title_h, 8, pad_r, Off, title, col_white())
        in
            if hovered then
                draw_tab_close_btn(f, r, bx, tab_w, tb_h, hx, hy)
            else
                ()
        end
    | TabLookHovered() => let
            val () =
                ui_draw_fitted_buf(f, r, bx, 4, tab_w, title_h, 8, 26, Off, title, col_heading())
        in
            draw_tab_close_btn(f, r, bx, tab_w, tb_h, hx, hy)
        end
    | TabLookPlain() =>
        ui_draw_fitted_buf(f, r, bx, 4, tab_w, title_h, 8, 8, Off, title, col_muted())
end

fun tab_pane_match(filter: int, tab_pane: !Buf, i: int): bool =
    if filter < 0 then
        true
    else if i < buf_len(tab_pane) then
        buf_byte_is(tab_pane, i, filter)
    else
        ieq(0, filter)
