#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "airlock.sats"
staload "mem.sats"
staload "core_runtime/performance.sats"
staload "flag.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/layout/layout_engine.sats"
staload "data_ast/document/doc_layout_cache.sats"
staload "data_ast/document/doc_layout_input.sats"
staload "data_ast/document/doc_visual.sats"

macdef MATH_BLOCK_PADDING_PIXELS = 12
(* The row of a list item's marker, which its embed is placed below. *)
macdef LIST_MARKER_ROWS = 1

implement doc_math_block_height(lh) = let
    val [l:int] l = airlock_int(lh)
in
    if l >= 0 then
        l + MATH_BLOCK_PADDING_PIXELS
    else let
        val () = println!(
            "event=math_block_height status=rejected reason=negative_line_height value=",
            l
        )
    in
        MATH_BLOCK_PADDING_PIXELS
    end
end

fun line_source_rows{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int, wc: int): int = let
    val nlines = doc_nlines(d)
    val st = doc_line_start(d, line)
    val en =
        if iadd(line, 1) < nlines then
            doc_line_start(d, iadd(line, 1))
        else
            doc_text_len(d)
    val raw_len = isub(en, st)
    val ends_lf =
        if igt(raw_len, 0) then (
            case+ text_ix(doc_text_len(d), isub(en, 1)) of
            | @{found = true, at = p} => ieq(doc_byte_at(d, p), CHAR_LF)
            | @{found = false, at = _} => false
        ) else
            false
    val llen = (if ends_lf then isub(raw_len, 1) else raw_len): int
    val cols = doc_codepoints(d, st, iadd(st, llen))
    val actual = doc_visual_line_rows(d, line)
in
    if igt(actual, 0) then
        actual
    else if wc > 0 andalso igt(cols, wc) then
        idiv(iadd(cols, isub(wc, 1)), wc)
    else
        1
end

fun line_heading_extra(k: NodeKind, lh: int): int =
    if is_kind(k, KH1) then
        iadd(idiv(imul(lh, 3), 4), 24)
    else if is_kind(k, KH2) then
        iadd(idiv(lh, 2), 18)
    else if is_kind(k, KH3) then
        iadd(idiv(lh, 4), 14)
    else if is_kind(k, KH4) then
        12
    else if is_kind(k, KH5) then
        8
    else
        0

(* The cursor walks forward over the n nodes: each step is a proven index. *)
fun advance_node_cursor_at{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    st: int
): int =
    if i >= n then
        n
    else if doc_node_start_at(d, i) < st then
        advance_node_cursor_at(d, n, i + 1, st)
    else
        i

fun advance_node_cursor{n,t:nat}(d: !DocOf(n, t), n: int(n), cur: int, st: int): int =
    case+ node_ix(n, cur) of
    | @{found = false, at = _} => n
    | @{found = true, at = c} => advance_node_cursor_at(d, n, c, st)

(* Inline embeds. A widget (image or embed) is inline when its line holds non-whitespace
   source outside the widget span [ns, ne) once the leading blockquote marks, indentation,
   list markers (-, *, + or 1. / 1)) and task boxes ([ ], [x]) are stripped: such a widget
   is stamped below the text rows of its line and the line step counts those rows. *)
fun inl_byte{n,t:nat}(d: !DocOf(n, t), p: int, en: int): int =
    case+ doc_byte_in(d, p, en) of
    | @{found = false, at = _} => ~1
    | @{found = true, at = v} => v

fun inl_is_digit(c: int): bool = ige(c, CHAR_ZERO) andalso ile(c, CHAR_NINE)

fun inl_skip_digits{n,t:nat}{k:nat} .<k>. (fuel: int(k), d: !DocOf(n, t), p: int, en: int): int =
    if fuel = 0 then
        p
    else if inl_is_digit(inl_byte(d, p, en)) then
        inl_skip_digits(fuel - 1, d, iadd(p, 1), en)
    else
        p

(* The offset after the leading prefix marks, never past ns. *)
fun inl_prefix_end{n,t:nat}{k:nat} .<k>. (
    fuel: int(k),
    d: !DocOf(n, t),
    p: int,
    ns: int,
    en: int
): int =
    if fuel = 0 then
        p
    else if ige(p, ns) then
        p
    else let
        val c = inl_byte(d, p, en)
        val c1 = inl_byte(d, iadd(p, 1), en)
    in
        if ieq(c, CHAR_SPACE) orelse ieq(c, CHAR_TAB) orelse ieq(c, CHAR_GT) then
            inl_prefix_end(fuel - 1, d, iadd(p, 1), ns, en)
        else if (ieq(c, CHAR_MINUS) orelse ieq(c, CHAR_STAR) orelse ieq(c, CHAR_PLUS))
            andalso ieq(c1, CHAR_SPACE)
        then
            inl_prefix_end(fuel - 1, d, iadd(p, 2), ns, en)
        else if ieq(c, CHAR_LBRACKET)
            andalso ieq(inl_byte(d, iadd(p, 2), en), CHAR_RBRACKET)
            andalso (ieq(c1, CHAR_SPACE)
                orelse ieq(c1, CHAR_LOWER_X)
                orelse ieq(c1, iadd(CHAR_UPPER_A, 23)))
            andalso ieq(inl_byte(d, iadd(p, 3), en), CHAR_SPACE)
        then
            inl_prefix_end(fuel - 1, d, iadd(p, 4), ns, en)
        else if inl_is_digit(c) then let
            val q = inl_skip_digits(fuel - 1, d, p, en)
            val m = inl_byte(d, q, en)
        in
            if (ieq(m, CHAR_DOT) orelse ieq(m, CHAR_RPAREN))
                andalso ieq(inl_byte(d, iadd(q, 1), en), CHAR_SPACE)
            then
                inl_prefix_end(fuel - 1, d, iadd(q, 2), ns, en)
            else
                p
        end else
            p
    end

(* Is there non-whitespace source in [p, en) outside [ns, ne)? *)
fun inl_has_text{n,t:nat}{k:nat} .<k>. (
    fuel: int(k),
    d: !DocOf(n, t),
    p: int,
    ns: int,
    ne: int,
    en: int
): bool =
    if fuel = 0 then
        false
    else if ige(p, en) then
        false
    else if ige(p, ns) andalso ilt(p, ne) then
        inl_has_text(fuel - 1, d, ne, ns, ne, en)
    else let
        val c = inl_byte(d, p, en)
    in
        if ieq(c, CHAR_SPACE)
            orelse ieq(c, CHAR_TAB)
            orelse ieq(c, CHAR_LF)
            orelse ieq(c, CHAR_CR)
            orelse ilt(c, 0)
        then
            inl_has_text(fuel - 1, d, iadd(p, 1), ns, ne, en)
        else
            true
    end

fun embed_is_inline{n,t:nat}(d: !DocOf(n, t), st: int, en: int, ns: int, ne: int): bool = let
    val [k:int] k = airlock_int(isub(en, st))
in
    if k >= 0 then let
        val p0 = inl_prefix_end(k, d, st, ns, en)
    in
        inl_has_text(k + 1, d, p0, ns, ne, en)
    end else
        false
end

fun line_end_of{n,t:nat}(d: !DocOf(n, t), line: int): int =
    if ilt(iadd(line, 1), doc_nlines(d)) then
        doc_line_start(d, iadd(line, 1))
    else
        doc_text_len(d)

(* The text rows of its line a visible image or embed is placed below: every row for one beside
   other text, the marker row for an embed that is a list item's own content, none otherwise. *)
fun widget_rows_above{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    st: int,
    en: int,
    rows: int
): int =
    if embed_is_inline(d, st, en, doc_node_start_at(d, i), doc_node_end_at(d, i)) then
        rows
    else if is_kind(doc_node_kind_at(d, i), KEmbed) andalso doc_node_on_list_line(d, i) then
        LIST_MARKER_ROWS
    else
        0

(* The rows above the first widget starting in [st, en) that has text above it. *)
fun line_widget_rows_at{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    st: int,
    en: int,
    rows: int
): int =
    if i >= n then
        0
    else if doc_node_start_at(d, i) >= en then
        0
    else let
        val k = doc_node_kind_at(d, i)
        val widget = is_kind(k, KImage) orelse is_kind(k, KEmbed)
        val above =
            if widget andalso is_off(doc_node_hidden_at(d, i)) then
                widget_rows_above(d, i, st, en, rows)
            else
                0
    in
        if igt(above, 0) then
            above
        else
            line_widget_rows_at(d, n, i + 1, st, en, rows)
    end

fun line_widget_rows{n,t:nat}(
    d: !DocOf(n, t),
    n: int(n),
    i: int,
    st: int,
    en: int,
    rows: int
): int =
    case+ node_ix(n, i) of
    | @{found = false, at = _} => 0
    | @{found = true, at = c} => line_widget_rows_at(d, n, c, st, en, rows)

fun line_scan_extras_at{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    st: int,
    en: int,
    lh: int,
    is_read: int,
    acc_w: int,
    acc_h: int
): @(int, int) =
    if i >= n then
        @(acc_w, acc_h)
    else let
        val ns = doc_node_start_at(d, i)
    in
        if ns >= en then
            @(acc_w, acc_h)
        else let
            val k = doc_node_kind_at(d, i)
            val h = doc_node_height_at(d, i)
            val is_widget = is_kind(k, KImage) orelse is_kind(k, KEmbed) orelse is_kind(k, KMathb)
            val wh =
                if is_kind(k, KMathb) andalso ieq(h, 0) then
                    doc_math_block_height(lh)
                else
                    h
            val use_w =
                if is_off(doc_node_hidden_at(d, i)) andalso is_widget andalso igt(wh, acc_w) then
                    wh
                else
                    acc_w
            val ex =
                if ieq(is_read, 1) then
                    line_heading_extra(k, lh)
                else
                    0
            val use_h = imax(acc_h, ex)
        in
            line_scan_extras_at(d, n, i + 1, st, en, lh, is_read, use_w, use_h)
        end
    end

fun line_scan_extras{n,t:nat}(
    d: !DocOf(n, t),
    n: int(n),
    i: int,
    st: int,
    en: int,
    lh: int,
    is_read: int
): @(int, int) =
    case+ node_ix(n, i) of
    | @{found = false, at = _} => @(0, 0)
    | @{found = true, at = c} => line_scan_extras_at(d, n, c, st, en, lh, is_read, 0, 0)

(* Does a node starting in [st, en) carry FL_LINE_HIDDEN (a fence, a setext underline,
   a comment or math block line, a standalone block id)? The read view gives
   such a line no height. *)
fun line_hidden_scan{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    en: int
): bool =
    if i >= n then
        false
    else if doc_node_start_at(d, i) >= en then
        false
    else if ine(anth_iand(doc_node_flags_at(d, i), FL_LINE_HIDDEN), 0) then
        true
    else
        line_hidden_scan(d, n, i + 1, en)

fun line_hidden_flag{n,t:nat}(d: !DocOf(n, t), n: int(n), i: int, en: int): bool =
    case+ node_ix(n, i) of
    | @{found = false, at = _} => false
    | @{found = true, at = c} => line_hidden_scan(d, n, c, en)

fun line_calc_step{n,t:nat}(
    d: !DocOf(n, t),
    line: int,
    nn: int(n),
    lh: int,
    is_read: int,
    wc: int,
    cur: &int >> _
): int = let
    val hid = doc_is_line_hidden(d, line)
in
    if ieq(hid, 1) then
        0
    else let
        val st = doc_line_start(d, line)
        val en =
            if ilt(iadd(line, 1), doc_nlines(d)) then
                doc_line_start(d, iadd(line, 1))
            else
                doc_text_len(d)
        val rows = line_source_rows(d, line, wc)
        val () = cur := advance_node_cursor(d, nn, cur, st)
        val prev_line = (
            if doc_line_is_preview(d, is_read, line) then
                1
            else
                0
        ): int
        val vanishes = ieq(prev_line, 1) andalso line_hidden_flag(d, nn, cur, en)
        val @(extra, hpad) = line_scan_extras(d, nn, cur, st, en, lh, prev_line)
        val hk =
            if ieq(prev_line, 1) then
                doc_line_heading_kind(d, line)
            else
                KNone
        val @(snum, sden) = doc_heading_scale_of(hk)
    in
        if vanishes then
            0
        else if ieq(prev_line, 1) andalso igt(extra, 0) then
            iadd(imul(line_widget_rows(d, nn, cur, st, en, rows), lh), iadd(extra, hpad))
        else if ieq(prev_line, 1) andalso igt(snum, sden) then let
            val scaled_lh = imax(lh, idiv(imul(lh, snum), sden))
            val pads = iadd(doc_heading_line_top_pad(line, hk), doc_heading_bottom_pad_of(hk))
        in
            iadd(imul(rows, scaled_lh), pads)
        end else
            iadd(iadd(imul(rows, lh), extra), hpad)
    end
end

(* left = nlines - line lines remain; each step lays out one. *)
fun assign_lines_left{n,t:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    lh: int,
    line: int,
    y: int,
    is_read: int,
    wc: int,
    cur: &int >> _
): int =
    if left = 0 then
        y
    else let
        val step = line_calc_step(d, line, doc_node_count(d), lh, is_read, wc, cur)
        val () = doc_layout_store_line(d, line, y, step)
    in
        assign_lines_left(left - 1, d, lh, iadd(line, 1), iadd(y, step), is_read, wc, cur)
    end

(* Lines [line, nlines) remain; a line past the end leaves nothing to lay out. *)
fun assign_lines_from{nD1,tD1:nat}{l:nat}(
    d: !DocOf(nD1, tD1),
    lh: int,
    line: int(l),
    y: int,
    is_read: int,
    wc: int,
    cur: &int >> _
): int = let
    val nlines = doc_nlines(d)
in
    if line < nlines then
        assign_lines_left(nlines - line, d, lh, line, y, is_read, wc, cur)
    else
        y
end

(* first: the line of the node start; the last line is found walking forward from it. *)
fun stamp_height{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    k: NodeKind,
    first: int
): void =
    if not(doc_visual_active(d))
        orelse is_inline(k)
        orelse is_kind(k, KImage)
        orelse is_kind(k, KEmbed)
        orelse is_kind(k, KMathb)
    then
        ()
    else let
        val finish =
            doc_line_from(d, first, imax(doc_node_start_at(d, i), isub(doc_node_end_at(d, i), 1)))
        val height =
            isub(iadd(doc_line_y(d, finish), doc_line_step(d, finish)), doc_line_y(d, first))
        val stored =
            if ilt(height, 0) then let
                val () = println!(
                    "event=layout_node_height status=rejected reason=negative_height value=",
                    height
                )
            in
                0
            end else
                height
    in
        doc_layout_store_node_height(d, i, stored)
    end

(* line: the line of the node start; k: its kind. *)
fun stamp_y{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    lh: int,
    is_read: int,
    wc: int,
    i: int(i),
    k: NodeKind,
    line: int
): int = let
    val ly = doc_line_y(d, line)
    val widget = is_kind(k, KImage) orelse is_kind(k, KEmbed)
in
    if not(widget) then
        ly
    else let
        val rows = line_source_rows(d, line, wc)
        val above =
            if not(doc_line_is_preview(d, is_read, line)) then
                rows
            else
                widget_rows_above(d, i, doc_line_start(d, line), line_end_of(d, line), rows)
    in
        iadd(ly, imul(above, lh))
    end
end

(* Node i, whose start lies on `line`: its y and its height. *)
fun stamp_node{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    lh: int,
    is_read: int,
    wc: int,
    i: int(i),
    line: int
): void = let
    val k = doc_node_kind_at(d, i)
    val () = doc_layout_store_node_y(d, i, stamp_y(d, lh, is_read, wc, i, k, line))
in
    stamp_height(d, i, k, line)
end

(* Each step stamps one of the n nodes; line is the line of the previous node start (node
   starts do not fall, so a forward cursor finds each start's line, doc_line_from). *)
fun stamp_nodes{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    lh: int,
    is_read: int,
    wc: int,
    i: int(i),
    line: int
): void =
    if i >= n then
        ()
    else let
        val here = doc_line_from(d, line, doc_node_start_at(d, i))
        val () = stamp_node(d, lh, is_read, wc, i, here)
    in
        stamp_nodes(d, n, lh, is_read, wc, i + 1, here)
    end

(* left = nlines - i lines remain; each step fills one. *)
fun plain_line_step{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, lh: int, wc: int): int =
    imul(line_source_rows(d, i, wc), lh)

fun fill_liney_left{nD1,tD1:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(nD1, tD1),
    i: int,
    lh: int,
    y: int,
    wc: int
): int =
    if left = 0 then
        y
    else let
        val step = plain_line_step(d, i, lh, wc)
        val () = doc_layout_store_line(d, i, y, step)
    in
        fill_liney_left(left - 1, d, iadd(i, 1), lh, iadd(y, step), wc)
    end

fun fill_plain_lines{nD1,tD1:nat}{n:nat}(
    d: !DocOf(nD1, tD1),
    lh: int,
    nlines: int(n),
    wc: int
): int = fill_liney_left(nlines, d, 0, lh, 0, wc)

fun doc_layout_calc{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: int,
    n: int,
    is_read: int,
    colw: int
): int = let
    val wc = doc_wrap_cols(colw)
in
    if is_off(doc_is_md(d)) orelse ieq(n, 0) then
        fill_plain_lines(d, lh, doc_nlines(d), wc)
    else let
        val () = doc_layout_ast_prepare(d, lh)
        var cur: int = 0
        val t = assign_lines_from(d, lh, 0, 0, is_read, wc, cur)
        val () = stamp_nodes(d, doc_node_count(d), lh, is_read, wc, 0, 0)
    in
        t
    end
end

(* Incremental relayout after visual rows of lines [first,last] changed with the
   document version unchanged: node visibility and widget heights are as the
   last full layout left them, so only those line steps, the y of every later
   line, and nodes reaching past the first changed line need recomputing. *)
fun restep{nD1,tD1:nat}{n:nat} .<n>. (
    fuel: int(n),
    d: !DocOf(nD1, tD1),
    lh: int,
    is_read: int,
    wc: int,
    line: int,
    last: int,
    cur: &int >> _
): void =
    if fuel = 0 then
        ()
    else if igt(line, last) then
        ()
    else let
        val step = line_calc_step(d, line, doc_node_count(d), lh, is_read, wc, cur)
        val () = doc_layout_store_line(d, line, doc_line_y(d, line), step)
    in
        restep(fuel - 1, d, lh, is_read, wc, iadd(line, 1), last, cur)
    end

fun reflow{nD1,tD1:nat}{n:nat} .<n>. (fuel: int(n), d: !DocOf(nD1, tD1), line: int, y: int): int =
    if ige(line, doc_nlines(d)) then
        y
    else if fuel = 0 then
        y
    else let
        val step = doc_line_step(d, line)
        val () = doc_layout_store_line(d, line, y, step)
    in
        reflow(fuel - 1, d, iadd(line, 1), iadd(y, step))
    end

(* Nodes reaching past offset `from` are stamped again; line is the line cursor of
   stamp_nodes (only the stamped nodes move it). *)
fun restamp{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    lh: int,
    is_read: int,
    wc: int,
    i: int(i),
    from: int,
    line: int
): void =
    if i >= n then
        ()
    else if igt(doc_node_end_at(d, i), from) then let
        val here = doc_line_from(d, line, doc_node_start_at(d, i))
        val () = stamp_node(d, lh, is_read, wc, i, here)
    in
        restamp(d, n, lh, is_read, wc, i + 1, from, here)
    end else
        restamp(d, n, lh, is_read, wc, i + 1, from, line)

(* first is a line of the document (the caller rejects a dirty range outside it before
   calling); last is clamped to the final line, since the rows of trailing lines may
   have changed after the range was marked. *)
fun doc_layout_update{nD1,tD1:nat}{n:nat}{a:nat | a < n}(
    d: !DocOf(nD1, tD1),
    lh: int,
    is_read: int,
    colw: int,
    nlines: int(n),
    a: int(a),
    last: int
): int = let
    val wc = doc_wrap_cols(colw)
    val [l:int] l = airlock_int(last)
    val [b:int] b = ((if l < nlines - 1 then l else nlines - 1): [b:int] int(b))
    var cur: int = 0
    val () = (
        if b >= a then
            restep(b - a + 1, d, lh, is_read, wc, a, b, cur)
        else
            ()
    )
    val start_y =
        if igt(a, 0) then
            iadd(doc_line_y(d, isub(a, 1)), doc_line_step(d, isub(a, 1)))
        else
            0
    val height = reflow(nlines - a + 1, d, a, start_y)
    val () = restamp(d, doc_node_count(d), lh, is_read, wc, 0, doc_line_start(d, a), a)
in
    height
end

implement doc_wrap_cols(colw) = let
    val [c:int] c = airlock_int(idiv(isub(colw, 16), 9))
in
    if c <= 25 then
        25
    else if c >= 120 then
        120
    else
        c
end

(* A document height is a pixel extent: a negative sum cannot be laid out, so it is
   rejected visibly (the document then has no height) rather than carried on. *)
fun layout_height(what: string, h: int): [n:nat] int(n) = let
    val [i:int] i = airlock_int(h)
in
    if i >= 0 then
        i
    else let
        val () = println!(
            "event=doc_layout status=rejected reason=negative_height source=",
            what,
            " value=",
            i
        )
    in
        0
    end
end

fun layout_rebuild{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: int,
    is_read: int,
    colw: int,
    version: int,
    key: int,
    wrap: int
): [n:nat] int(n) = let
    val () = performance_note(PERF_LAYOUT_BUILDS, 1)
    val height = layout_height("build", doc_layout_calc(d, lh, doc_nnodes(d), is_read, colw))
    val () = doc_visual_index(d)
    val () = doc_layout_cache_store(d, version, key, height, is_read, wrap)
in
    height
end

(* The cache matches: re-lay out only the dirty rows, or keep the cached height. *)
fun layout_cached{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: int,
    is_read: int,
    colw: int,
    version: int,
    key: int,
    wrap: int
): [n:nat] int(n) = let
    val @(first, last) = doc_layout_dirty_rows(d)
    val [f:int] f = airlock_int(first)
in
    if f < 0 then
        layout_height("cache", doc_layout_cache_height(d))
    else if is_off(doc_is_md(d)) orelse ieq(doc_nnodes(d), 0) then
        layout_height("cache", doc_layout_cache_height(d))
    else let
        val nlines = doc_nlines(d)
    in
        if f < nlines then let
            val () = performance_note(PERF_LAYOUT_UPDATES, 1)
            val height =
                layout_height("update", doc_layout_update(d, lh, is_read, colw, nlines, f, last))
            val () = doc_visual_index(d)
            val () = doc_layout_cache_store(d, version, key, height, is_read, wrap)
        in
            height
        end else let
            (* A dirty range starting past the last line cannot be re-laid out in place. *)
            val () = println!(
                "event=doc_layout_update status=rejected reason=dirty_range_past_end first=",
                f,
                " lines=",
                nlines
            )
        in
            layout_rebuild(d, lh, is_read, colw, version, key, wrap)
        end
    end
end

(* Lines [first, last] re-laid out in place (their y is set by the reflow that follows);
   last is clamped to the final line, an empty range does nothing. *)
fun restep_lines{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: int,
    is_read: int,
    wc: int,
    first: int,
    last: int
): void = let
    val stop = imin(last, isub(doc_nlines(d), 1))
    val [k:int] k = airlock_int(iadd(isub(stop, first), 1))
    var cur: int = 0
in
    if ilt(first, 0) then
        ()
    else if k > 0 then
        restep(k, d, lh, is_read, wc, first, stop, cur)
    else
        ()
end

(* The y of every line from `line` on, after the steps before it: the document height. *)
fun reflow_from{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int): int = let
    val start_y =
        if igt(line, 0) then
            iadd(doc_line_y(d, isub(line, 1)), doc_line_step(d, isub(line, 1)))
        else
            0
    val [k:int] k = airlock_int(iadd(isub(doc_nlines(d), line), 1))
in
    if k >= 0 then
        reflow(k, d, line, start_y)
    else
        start_y
end

(* Text edits since the cached layout changed lines [first, last] only (doc_layout_edited): those
   nodes are prepared and those lines re-stepped, with any lines whose visual rows changed since
   (doc_layout_mark_rows); the lines below are moved and the nodes from the first such line on
   re-stamped, as doc_layout_update does. *)
fun layout_edited{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: int,
    is_read: int,
    colw: int,
    version: int,
    key: int,
    wrap: int,
    edited: DocLayoutEdited
): [n:nat] int(n) = let
    val () = performance_note(PERF_LAYOUT_UPDATES, 1)
    val wc = doc_wrap_cols(colw)
    val () = doc_layout_ast_prepare_lines(d, lh, edited.first, edited.last)
    val () = restep_lines(d, lh, is_read, wc, edited.first, edited.last)
    val @(rows_first, rows_last) = doc_layout_dirty_rows(d)
    val () = restep_lines(d, lh, is_read, wc, rows_first, rows_last)
    val from =
        if ige(rows_first, 0) then
            imin(edited.first, rows_first)
        else
            edited.first
    val height = layout_height("edit", reflow_from(d, from))
    val () = restamp(d, doc_node_count(d), lh, is_read, wc, 0, doc_line_start(d, from), from)
    val () = doc_visual_index(d)
    val () = doc_layout_cache_store(d, version, key, height, is_read, wrap)
in
    height
end

(* The edited path needs stamped node heights (visual rows) and a markdown node table; the
   cached layout must be the one the edits started from, under the same key and caret lines. *)
fun edits_apply{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    edited: DocLayoutEdited,
    key: int,
    is_read: int
): bool =
    edited.found
        andalso doc_visual_active(d)
        andalso is_on(doc_is_md(d))
        andalso igt(doc_nnodes(d), 0)
        andalso doc_layout_cache_match(d, edited.base, key, is_read)

fun layout_changed{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: int,
    is_read: int,
    colw: int,
    version: int,
    key: int,
    wrap: int
): [n:nat] int(n) = let
    val edited = doc_layout_edited(d)
in
    if edits_apply(d, edited, key, is_read) then
        layout_edited(d, lh, is_read, colw, version, key, wrap, edited)
    else
        layout_rebuild(d, lh, is_read, colw, version, key, wrap)
end

implement doc_layout_mode(d, line_height, is_read, colw) = let
    val lh = if ilt(line_height, 8) then 8 else line_height
    val version = doc_layout_version(d)
    val wrap = doc_wrap_cols(colw)
    val key = iadd(lh, imul(wrap, 1000))
    val result: [h:nat] int(h) =
        if doc_layout_cache_match(d, version, key, is_read) then
            layout_cached(d, lh, is_read, colw, version, key, wrap)
        else
            layout_changed(d, lh, is_read, colw, version, key, wrap)
in
    result
end

implement doc_layout_clocked(clock, d, line_height, is_read, colw) = let
    val t0 = performance_mark(clock)
    val result = doc_layout_mode(d, line_height, is_read, colw)
    val () = performance_mark_end(clock, PERF_PHASE_DOC_LAYOUT, t0)
in
    result
end

implement doc_layout(d, line_height) = doc_layout_mode(d, line_height, 0, 800)
