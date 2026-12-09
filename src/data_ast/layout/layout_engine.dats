#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "airlock.sats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "core_runtime/performance.sats"
staload "flag.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/layout/layout_engine.sats"
staload "data_ast/layout/layout_inline.sats"
#include "data_ast/layout/layout_gate.hats"
#include "foundation/quotient.hats"
staload "data_ast/document/doc_layout_cache.sats"
staload "data_ast/document/doc_layout_input.sats"
staload "data_ast/document/doc_visual.sats"

macdef MATH_BLOCK_PADDING_PIXELS = 12
(* The row of a list item's marker, which its embed is placed below. *)
macdef LIST_MARKER_ROWS = 1

implement doc_math_block_height(lh) = arith_add(lh, MATH_BLOCK_PADDING_PIXELS)

(* The rows of a line holding the bytes [st, en) of the text: its visual rows when shaped, else its
   code points (without the closing newline) wrapped at wc columns, else 1. A row holds at least one
   byte and an empty line is one row, so they are at most en - st + 1. *)
fun line_rows_in{nD1,tD1:nat}{s,e:nat | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    line: int,
    st: int(s),
    en: int(e),
    wc: WrapCols
): [r:pos | r <= e - s + 1] int(r) = let
    prval () = doc_bounds(d)
    val [l:int] le = (
        if st < en then (
            if doc_byte_at(d, arith_sub(en, 1)) = CHAR_LF then
                arith_sub(en, 1)
            else
                en
        ) else
            en
    ): [l:nat | s <= l; l <= e] int(l)
    val cols = doc_codepoints_span(d, st, le)
    val actual = doc_visual_line_rows_upto(d, line, arith_add(arith_sub(en, st), 1))
in
    if actual > 0 then
        actual
    else if cols > wc then
        (* the rows of cols columns wrapped at wc: (cols - 1) / wc + 1, at most cols *)
        arith_add(quotient(arith_sub(cols, 1), wc), 1)
    else
        1
end

(* A stored line start that does not open a span of the text (it lies past the next line's start
   or past the text) has no bytes to wrap: the line is one row. *)
fun line_source_rows{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    line: int,
    wc: WrapCols
): [r:pos] int(r) = let
    val t = doc_text_len(d)
    val [s:int] st = doc_line_start(d, line)
    val [e:int] en = (
        if iadd(line, 1) < doc_nlines(d) then
            doc_line_start(d, iadd(line, 1))
        else
            t
    ): [e:nat] int(e)
in
    if lte_g1int_int(st, en) then (
        if lte_g1int_int(en, t) then
            line_rows_in(d, line, st, en, wc)
        else
            1
    ) else
        1
end

(* The extra height of a heading line in the read view: a fraction of the line height (at most 3 / 4
   of it, written with the quotient, so at most 3 * lh) and a constant pad. *)
fun line_heading_extra{h:nat | h <= PX_SUM_MAX}(
    k: NodeKind,
    lh: int(h)
): [x:nat | x <= 3 * h + 24] int(x) =
    if is_kind(k, KH1) then
        arith_add(quotient(arith_mul(lh, 3), 4), 24)
    else if is_kind(k, KH2) then
        arith_add(quotient(lh, 2), 18)
    else if is_kind(k, KH3) then
        arith_add(quotient(lh, 4), 14)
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
    lh: PxSumNat,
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
    lh: PxSumNat,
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
    lh: PxSumNat,
    is_read: int,
    wc: WrapCols,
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
    lh: PxSumNat,
    line: int,
    y: int,
    is_read: int,
    wc: WrapCols,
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
    lh: PxSumNat,
    line: int(l),
    y: int,
    is_read: int,
    wc: WrapCols,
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
    lh: PxSumNat,
    is_read: int,
    wc: WrapCols,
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
    lh: PxSumNat,
    is_read: int,
    wc: WrapCols,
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
    lh: PxSumNat,
    is_read: int,
    wc: WrapCols,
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
fun plain_line_step{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, lh: PxSumNat, wc: WrapCols): int =
    imul(line_source_rows(d, i, wc), lh)

fun fill_liney_left{nD1,tD1:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(nD1, tD1),
    i: int,
    lh: PxSumNat,
    y: int,
    wc: WrapCols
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
    lh: PxSumNat,
    nlines: int(n),
    wc: WrapCols
): int = fill_liney_left(nlines, d, 0, lh, 0, wc)

fun doc_layout_calc{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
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
fun restep{nD1,tD1:nat}{l,e:int | l <= e + 1} .<e+1-l>. (
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    is_read: int,
    wc: WrapCols,
    line: int(l),
    last: int(e),
    cur: &int >> _
): void =
    if line > last then
        ()
    else let
        val step = line_calc_step(d, line, doc_node_count(d), lh, is_read, wc, cur)
        val () = doc_layout_store_line(d, line, doc_line_y(d, line), step)
    in
        restep(d, lh, is_read, wc, line + 1, last, cur)
    end

(* Lines [line, nlines) remain: each step stores one, the measure is the lines left. *)
fun reflow{nD1,tD1:nat}{n,l:nat | l <= n} .<n-l>. (
    nlines: int(n),
    d: !DocOf(nD1, tD1),
    line: int(l),
    y: int
): int =
    if line >= nlines then
        y
    else let
        val step = doc_line_step(d, line)
        val () = doc_layout_store_line(d, line, y, step)
    in
        reflow(nlines, d, line + 1, iadd(y, step))
    end

(* Nodes reaching past offset `from` are stamped again; line is the line cursor of
   stamp_nodes (only the stamped nodes move it). *)
fun restamp{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    lh: PxSumNat,
    is_read: int,
    wc: WrapCols,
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

(* The last line of a dirty range cut to the lines of the document: the last line itself when it
   is one, the final line when it lies past them, and ~1 (before every line) when it is negative. *)
fun clamp_last{n:nat}(nlines: int(n), last: int): [b:int | ~1 <= b; b < n] int(b) = let
    val g = index_below(nlines, last)
in
    if g >= 0 then
        g
    else if ilt(last, 0) then
        ~1
    else
        nlines - 1
end

(* first is a line of the document (the caller rejects a dirty range outside it before
   calling); last is clamped to the final line, since the rows of trailing lines may
   have changed after the range was marked. *)
fun doc_layout_update{nD1,tD1:nat}{n:nat}{a:nat | a < n}(
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    is_read: int,
    colw: int,
    nlines: int(n),
    a: int(a),
    last: int
): int = let
    val wc = doc_wrap_cols(colw)
    val [b:int] b = clamp_last(nlines, last)
    var cur: int = 0
    val () = (
        if b >= a then
            restep(d, lh, is_read, wc, a, b, cur)
        else
            ()
    )
    val start_y =
        if igt(a, 0) then
            iadd(doc_line_y(d, isub(a, 1)), doc_line_step(d, isub(a, 1)))
        else
            0
    val height = reflow(nlines, d, a, start_y)
    val () = restamp(d, doc_node_count(d), lh, is_read, wc, 0, doc_line_start(d, a), a)
in
    height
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
    lh: PxSumNat,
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
    lh: PxSumNat,
    is_read: int,
    colw: int,
    version: int,
    key: int,
    wrap: int
): [n:nat] int(n) = let
    val @(first, last) = doc_layout_dirty_rows(d)
in
    if ilt(first, 0) then
        layout_height("cache", doc_layout_cache_height(d))
    else if is_off(doc_is_md(d)) orelse ieq(doc_nnodes(d), 0) then
        layout_height("cache", doc_layout_cache_height(d))
    else let
        val nlines = doc_nlines(d)
        val f = index_below(nlines, first)
    in
        if f >= 0 then let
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
                first,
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
    lh: PxSumNat,
    is_read: int,
    wc: WrapCols,
    first: int,
    last: int
): void = let
    val nlines = doc_nlines(d)
    val f = index_below(nlines, first)
    val stop = clamp_last(nlines, last)
    var cur: int = 0
in
    if f < 0 then
        ()
    else if f <= stop then
        restep(d, lh, is_read, wc, f, stop, cur)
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
    val nlines = doc_nlines(d)
    val l = index_below(nlines, line)
in
    if l >= 0 then
        reflow(nlines, d, l, start_y)
    else
        start_y
end

(* Text edits since the cached layout changed lines [first, last] only (doc_layout_edited): those
   nodes are prepared and those lines re-stepped, with any lines whose visual rows changed since
   (doc_layout_mark_rows); the lines below are moved and the nodes from the first such line on
   re-stamped, as doc_layout_update does. *)
fun layout_edited{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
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
    lh: PxSumNat,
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
    val lh: PxSumNat = if line_height < 8 then 8 else line_height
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

implement doc_layout_clocked(d, line_height, is_read, colw) = let
    val t0 = performance_mark()
    val result = doc_layout_mode(d, line_height, is_read, colw)
    val () = performance_mark_end(PERF_PHASE_DOC_LAYOUT, t0)
in
    result
end

implement doc_layout(d, line_height) = doc_layout_mode(d, line_height, 0, 800)
