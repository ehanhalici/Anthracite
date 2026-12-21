#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
#include "foundation/doc_pixel_ops.hats"
staload "mem.sats"
#ifdef ANTHRACITE_PHASE_PROBE
#then
staload "core_runtime/performance.sats"
#endif
staload "flag.sats"
staload "foundation/work_tally.sats"
staload "data_font/resources/font.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/layout/layout_engine.sats"
staload "data_ast/layout/layout_inline.sats"
#include "data_ast/layout/layout_gate.hats"
#include "foundation/quotient.hats"
#include "data_ast/span_last_byte.hats"
staload "data_ast/document/doc_layout_cache.sats"
staload "data_ast/document/doc_layout_input.sats"
staload "data_ast/document/doc_visual.sats"

(* A line of the table, or the count of lines: the walk may step one past the last. *)
typedef LineNo = [l:nat | l <= DOC_LINE_MAX] int(l)

macdef MATH_BLOCK_PADDING_PIXELS = 12
(* The row of a list item's marker, which its embed is placed below. *)
macdef LIST_MARKER_ROWS = 1

(* The layout walk (assign_lines_left): a row of a line, or a block placed on it, is at most
   ROW = 2^29 tall, a line's own extras at most LINE = 2^30 (foundation/doc_pixel.sats). *)
stadef ROW = DOC_PX_ROW_STEP
stadef LINE = DOC_PX_LINE_STEP
stadef WALK(b:int,k:int) = ROW * b + (ROW + LINE) * (DOC_LINE_MAX - k)

macdef ROW_VALUE = 536870912
macdef LINE_VALUE = 1073741824
macdef ROW_LINE_VALUE = 1610612736
macdef DOC_LINE_MAX_VALUE = 268435455
macdef LAYOUT_INT_MAX = 2147483647

(* A widget's stored height: a block (PX_SUM_MAX) and the math block pad. *)
stadef WIDGET_MAX = PX_SUM_MAX + 12

macdef WIDGET_MAX_VALUE = 134217740

fn rejected_value(event: string, reason: string, value: llint):<1> void =
    println!("event=", event, " status=rejected reason=", reason, " value=", value)

implement doc_math_block_height(lh) = arith_add(lh, MATH_BLOCK_PADDING_PIXELS)

(* The rows of a line holding the bytes [st, en) of the text: its visual rows when shaped, else its
   code points (without the closing newline) wrapped at wc columns, else 1. A row holds at least one
   byte and an empty line is one row, so they are at most en - st + 1. *)
fn line_rows_in{nD1,tD1:nat}{s,e:nat | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    line: int,
    st: int(s),
    en: int(e),
    wc: WrapCols
):<1> [r:pos | r <= e - s + 1] int(r) = let
    prval () = doc_bounds(d)
    val [l:int] le = (
        if st >= en then
            en
        else if doc_byte_at(d, arith_sub(en, 1)) = CHAR_LF then
            arith_sub(en, 1)
        else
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
fn line_source_rows{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    line: LineNo,
    wc: WrapCols
):<1> [r:pos | r <= DOC_PX_ROWS] int(r) = let
    prval () = doc_bounds(d)
    val t = doc_text_len(d)
    val [s:int] st = doc_line_start(d, line)
    val [e:int] en = (
        if arith_add(line, 1) < doc_nlines(d) then
            doc_line_start(d, arith_add(line, 1))
        else
            t
    ): [e:nat] int(e)
in
    if not(lte_g1int_int(st, en)) then
        1
    else if lte_g1int_int(en, t) then
        line_rows_in(d, line, st, en, wc)
    else
        1
end

(* The extra height of a heading line in the read view: a fraction of the line height (at most 3 / 4
   of it, written with the quotient, so at most 3 * lh) and a constant pad. *)
fn line_heading_extra{h:nat | h <= PX_SUM_MAX}(
    k: NodeKind,
    lh: int(h)
):<1> [x:nat | x <= 3 * h + 24] int(x) =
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
):<!ntm> int =
    if i >= n then
        n
    else if doc_node_start_at(d, i) < st then let
        prval () = doc_bounds(d)
    in
        advance_node_cursor_at(d, n, i + 1, st)
    end else
        i

fn advance_node_cursor{n,t:nat}(d: !DocOf(n, t), n: int(n), cur: int, st: int):<!ntm> int =
    case+ node_ix(n, cur) of
    | @{found = false, at = _} => n
    | @{found = true, at = c} => advance_node_cursor_at(d, n, c, st)

fn line_end_of{n,t:nat}(d: !DocOf(n, t), line: LineNo):<1> int =
    if arith_add(line, 1) < doc_nlines(d) then
        doc_line_start(d, arith_add(line, 1))
    else
        doc_text_len(d)

(* The text rows of its line a visible image or embed is placed below: every row for one beside
   other text, the marker row for an embed that is a list item's own content, none otherwise. *)
fn widget_rows_above{n,t:nat}{i:nat | i < n}{r:pos}(
    d: !DocOf(n, t),
    i: int(i),
    st: int,
    en: int,
    rows: int(r)
):<1> [w:nat | w <= r] int(w) =
    if embed_is_inline(d, st, en, doc_node_start_at(d, i), doc_node_end_at(d, i)) then
        rows
    else if is_kind(doc_node_kind_at(d, i), KEmbed) andalso doc_node_on_list_line(d, i) then
        LIST_MARKER_ROWS
    else
        0

(* The rows above the first widget starting in [st, en) that has text above it. *)
fun line_widget_rows_at{n,t:nat}{i:nat | i <= n}{r:pos} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    st: int,
    en: int,
    rows: int(r)
):<1> [w:nat | w <= r] int(w) =
    if i >= n then
        0
    else if doc_node_start_at(d, i) >= en then
        0
    else let
        prval () = doc_bounds(d)
        val k = doc_node_kind_at(d, i)
        val widget = is_kind(k, KImage) orelse is_kind(k, KEmbed)
        val above = (
            if widget andalso is_off(doc_node_hidden_at(d, i)) then
                widget_rows_above(d, i, st, en, rows)
            else
                0
        ): [w:nat | w <= r] int(w)
    in
        if above > 0 then
            above
        else
            line_widget_rows_at(d, n, i + 1, st, en, rows)
    end

fn line_widget_rows{n,t:nat}{r:pos}(
    d: !DocOf(n, t),
    n: int(n),
    i: int,
    st: int,
    en: int,
    rows: int(r)
):<1> [w:nat | w <= r] int(w) =
    case+ node_ix(n, i) of
    | @{found = false, at = _} => 0
    | @{found = true, at = c} => line_widget_rows_at(d, n, c, st, en, rows)

(* A stored widget height is at most a block (PX_SUM_MAX) and its pad: one above it was never
   placed by a block bind; it is rejected visibly and the line gets no widget height from it. *)
fn widget_extent{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i)
):<1> [h:nat | h <= WIDGET_MAX] int(h) = let
    val h = doc_node_extent_at(d, i)
in
    if h <= llint_of_int(WIDGET_MAX_VALUE) then
        int_of_llint(h)
    else let
        val () = rejected_value("layout_widget_height", "over_block_limit", h)
    in
        0
    end
end

(* The height of node i as a widget (image, embed, display math): 0 when it is none or is hidden.
   Display math not measured yet stands a text line high. *)
fn visible_widget_height{n,t:nat}{i:nat | i < n}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(n, t),
    i: int(i),
    k: NodeKind,
    lh: int(h)
):<1> [w:nat | w <= WIDGET_MAX] int(w) =
    if not(is_kind(k, KImage) orelse is_kind(k, KEmbed) orelse is_kind(k, KMathb)) then
        0
    else if not(is_off(doc_node_hidden_at(d, i))) then
        0
    else let
        val measured = widget_extent(d, i)
    in
        if measured > 0 then
            measured
        else if is_kind(k, KMathb) then
            doc_math_block_height(lh)
        else
            0
    end

(* The tallest visible widget (image, embed, display math) of the nodes starting in [st, en) and
   the largest heading extra of the read view. *)
fun line_scan_extras_at
    {n,t:nat}
    {i:nat | i <= n}
    {h:nat | h <= PX_SUM_MAX}
    {a,x:nat | a <= WIDGET_MAX; x <= 3 * h + 24}
    .<n-i>.
(
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    st: int,
    en: int,
    lh: int(h),
    is_read: int,
    acc_w: int(a),
    acc_h: int(x)
):<1> [a2,x2:nat | a2 <= WIDGET_MAX; x2 <= 3 * h + 24] @(int(a2), int(x2)) =
    if i >= n then
        @(acc_w, acc_h)
    else let
        val ns = doc_node_start_at(d, i)
    in
        if ns >= en then
            @(acc_w, acc_h)
        else let
            prval () = doc_bounds(d)
            val k = doc_node_kind_at(d, i)
            val wh = visible_widget_height(d, i, k, lh)
            val use_w = (if wh > acc_w then wh else acc_w): [w:nat | w <= WIDGET_MAX] int(w)
            val ex = (
                if ieq(is_read, 1) then
                    line_heading_extra(k, lh)
                else
                    0
            ): [e:nat | e <= 3 * h + 24] int(e)
            val use_h = (if ex > acc_h then ex else acc_h): [e:nat | e <= 3 * h + 24] int(e)
        in
            line_scan_extras_at(d, n, i + 1, st, en, lh, is_read, use_w, use_h)
        end
    end

fn line_scan_extras{n,t:nat}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(n, t),
    n: int(n),
    i: int,
    st: int,
    en: int,
    lh: int(h),
    is_read: int
):<1> [a,x:nat | a <= WIDGET_MAX; x <= 3 * h + 24] @(int(a), int(x)) =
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
):<1> bool =
    if i >= n then
        false
    else if doc_node_start_at(d, i) >= en then
        false
    else if ine(anth_iand(doc_node_flags_at(d, i), FL_LINE_HIDDEN), 0) then
        true
    else let
        prval () = doc_bounds(d)
    in
        line_hidden_scan(d, n, i + 1, en)
    end

fn line_hidden_flag{n,t:nat}(d: !DocOf(n, t), n: int(n), i: int, en: int):<1> bool =
    case+ node_ix(n, i) of
    | @{found = false, at = _} => false
    | @{found = true, at = c} => line_hidden_scan(d, n, c, en)

(* rows * x for x at most a document line height (or twice it): at most rows * that bound, by the
   product lemma of arith.sats. *)
fn rows_times_lh{r:nat | r <= DOC_PX_ROWS}{x:nat | x <= PX_SUM_MAX}(
    rows: int(r),
    x: int(x)
):<> [c:nat | c <= r * PX_SUM_MAX] llint(c) = let
    prval pf = mul_make{r,x}()
    prval () = arith_mul_nat_bound{r,PX_SUM_MAX}(pf)
in
    llint_mul(llint_of_int(rows), llint_of_int(x))
end

fn rows_times_2lh{r:nat | r <= DOC_PX_ROWS}{x:nat | x <= 2 * PX_SUM_MAX}(
    rows: int(r),
    x: int(x)
):<> [c:nat | c <= r * (2 * PX_SUM_MAX)] llint(c) = let
    prval pf = mul_make{r,x}()
    prval () = arith_mul_nat_bound{r,2 * PX_SUM_MAX}(pf)
in
    llint_mul(llint_of_int(rows), llint_of_int(x))
end

(* The row height of a heading line: lh scaled by n / d (n <= 2d), at least lh. The quotient is at
   most 2 * lh; one above it is rejected visibly and the row keeps lh. *)
fn heading_row_px{h:nat | h <= PX_SUM_MAX}{n,dd:pos | n <= 2 * dd; dd <= 20}(
    lh: int(h),
    snum: int(n),
    sden: int(dd)
):<1> [x:nat | h <= x; x <= 2 * h] int(x) = let
    prval pf = mul_make{h,n}()
    prval () = arith_mul_nat_bound{PX_SUM_MAX,40}(pf)
    prval pdm = divmod_istot{h * n,dd}()
    prval () = divmod_mul_elim(pdm)
    val q = llint_ndiv(llint_mul(llint_of_int(lh), llint_of_int(snum)), llint_of_int(sden))
in
    if q <= llint_of_int(arith_add(lh, lh)) then let
        val v = int_of_llint(q)
    in
        if v > lh then v else lh
    end else let
        val () = rejected_value("layout_heading_row", "over_twice_line_height", q)
    in
        lh
    end
end

fn line_calc_step{n,t:nat}{h:nat | h <= PX_SUM_MAX}{r:pos | r <= DOC_PX_ROWS}(
    d: !DocOf(n, t),
    line: int,
    nn: int(n),
    lh: int(h),
    is_read: int,
    rows: int(r),
    st: int,
    en: int,
    cur: &int >> _
):<1> [s:nat | s <= ROW * r + LINE] llint(s) = let
    val hid = doc_is_line_hidden(d, line)
in
    if ieq(hid, 1) then
        llint_of_int(0)
    else let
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
            llint_of_int(0)
        else if ieq(prev_line, 1) andalso extra > 0 then
            llint_add(
                rows_times_lh(line_widget_rows(d, nn, cur, st, en, rows), lh),
                llint_of_int(arith_add(extra, hpad))
            )
        else if ieq(prev_line, 1) andalso snum > sden then let
            val pads = arith_add(doc_heading_line_top_pad(line, hk), doc_heading_bottom_pad_of(hk))
        in
            llint_add(rows_times_2lh(rows, heading_row_px(lh, snum, sden)), llint_of_int(pads))
        end else
            llint_add(rows_times_lh(rows, lh), llint_of_int(arith_add(extra, hpad)))
    end
end

(* The bytes [s, e) of a line and whether its stored start opens a span of the text at or after b
   (the bytes laid out before it): a line that does not has no bytes of its own to wrap. A flat
   triple, the flag's index the condition, so a line costs no allocation. *)
fn line_span{nD1,tD1:nat}{b:nat | b <= tD1}(
    d: !DocOf(nD1, tD1),
    line: LineNo,
    b: int(b)
):<1> [s,e:int] @(bool(b <= s && s <= e && e <= tD1), int(s), int(e)) = let
    val t = doc_text_len(d)
    val [s:int] st = doc_line_start(d, line)
    val [e:int] en = (
        if arith_add(line, 1) < doc_nlines(d) then
            doc_line_start(d, arith_add(line, 1))
        else
            t
    ): [e:nat] int(e)
in
    if not(lte_g1int_int(b, st)) then
        @(false, st, en)
    else if not(lte_g1int_int(st, en)) then
        @(false, st, en)
    else if lte_g1int_int(en, t) then
        @(true, st, en)
    else
        @(false, st, en)
end

(* ROW * m + LINE as a document coordinate: the most a line of m rows (its bytes + 1) may step. *)
fn line_step_bound{m:nat | m <= DOC_PX_ROWS + 1}(m: int(m)):<> llint(ROW * m + LINE) =
    llint_add(llint_mul(llint_of_int(ROW_VALUE), llint_of_int(m)), llint_of_int(LINE_VALUE))

(* The largest document coordinate, 2^60. *)
fn docpx_max():<> llint(DOC_PX_MAX) =
    llint_mul(llint_of_int(DOC_PX_WORD_VALUE), llint_of_int(DOC_PX_WORD_VALUE))

(* left = nlines - line lines remain; each step lays out one. A walk that has consumed b bytes and
   left k lines has y <= ROW * b + (ROW + LINE) * (DOC_LINE_MAX - k) (WALK): a line of r rows
   (r <= its bytes + 1) steps at most ROW * r + LINE, so the next line's bound holds; at the end
   y < 2^60 (b < 2^30, DOC_LINE_MAX < 2^28). *)
fun assign_lines_left
    {n,t:nat}
    {k,l:nat | k <= DOC_LINE_MAX; l + k <= DOC_LINE_MAX}
    {b:nat | b <= t}
    {v:nat | v <= WALK(b,k)}
    {h:nat | h <= PX_SUM_MAX}
    .<k>.
(
    left: int(k),
    d: !DocOf(n, t),
    lh: int(h),
    line: int(l),
    b: int(b),
    y: llint(v),
    is_read: int,
    wc: WrapCols,
    cur: &int >> _
):<1> DocPx = let
    prval () = doc_bounds(d)
in
    if left = 0 then
        y
    else let
        val @(inside, st, en) = line_span(d, line, b)
    in
        if inside then let
            val rows = line_rows_in(d, line, st, en, wc)
            val step = line_calc_step(d, line, doc_node_count(d), lh, is_read, rows, st, en, cur)
            val () = doc_layout_store_line_px(d, line, y, step)
        in
            assign_lines_left(
                arith_sub(left, 1),
                d,
                lh,
                arith_add(line, 1),
                en,
                llint_add(y, step),
                is_read,
                wc,
                cur
            )
        end else let
            val step = line_calc_step(
                d,
                line,
                doc_node_count(d),
                lh,
                is_read,
                1,
                doc_line_start(d, line),
                line_end_of(d, line),
                cur
            )
            val () = doc_layout_store_line_px(d, line, y, step)
        in
            assign_lines_left(
                arith_sub(left, 1),
                d,
                lh,
                arith_add(line, 1),
                b,
                llint_add(y, step),
                is_read,
                wc,
                cur
            )
        end
    end
end

fn assign_lines_all{nD1,tD1:nat}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    is_read: int,
    wc: WrapCols,
    cur: &int >> _
):<1> DocPx = assign_lines_left(doc_nlines(d), d, lh, 0, 0, llint_of_int(0), is_read, wc, cur)

(* first: the line of the node start; the last line is found walking forward from it. *)
fn stamp_height{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    k: NodeKind,
    first: int
):<1> void =
    if not(doc_visual_active(d))
        orelse is_inline(k)
        orelse is_kind(k, KImage)
        orelse is_kind(k, KEmbed)
        orelse is_kind(k, KMathb)
    then
        ()
    else let
        val finish =
            doc_line_from(d, first, span_last_byte(doc_node_start_at(d, i), doc_node_end_at(d, i)))
        val height = llint_sub(
            llint_add(doc_line_top(d, finish), doc_line_extent(d, finish)),
            doc_line_top(d, first)
        )
    in
        if height < llint_of_int(0) then let
            val () = rejected_value("layout_node_height", "negative_height", height)
        in
            doc_layout_store_node_extent(d, i, llint_of_int(0))
        end else if height <= docpx_max() then
            doc_layout_store_node_extent(d, i, height)
        else let
            val () = rejected_value("layout_node_height", "beyond_doc_px", height)
        in
            doc_layout_store_node_extent(d, i, llint_of_int(0))
        end
    end

(* line: the line of the node start; k: its kind. A widget below text rows sits that many rows
   lower; a y past the document coordinates is rejected visibly and the node keeps its line's y. *)
fn stamp_y{n,t:nat}{i:nat | i < n}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(n, t),
    lh: int(h),
    is_read: int,
    wc: WrapCols,
    i: int(i),
    k: NodeKind,
    line: LineNo
):<1> DocPx = let
    val ly = doc_line_top(d, line)
    val widget = is_kind(k, KImage) orelse is_kind(k, KEmbed)
in
    if not(widget) then
        ly
    else let
        val rows = line_source_rows(d, line, wc)
        val above = (
            if not(doc_line_is_preview(d, is_read, line)) then
                rows
            else
                widget_rows_above(d, i, doc_line_start(d, line), line_end_of(d, line), rows)
        ): [w:nat | w <= DOC_PX_ROWS] int(w)
        val y = llint_add(ly, rows_times_lh(above, lh))
    in
        if y <= docpx_max() then
            y
        else let
            val () = rejected_value("layout_node_y", "beyond_doc_px", y)
        in
            ly
        end
    end
end

(* Node i, whose start lies on `line`: its y and its height. *)
fn stamp_node{n,t:nat}{i:nat | i < n}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(n, t),
    lh: int(h),
    is_read: int,
    wc: WrapCols,
    i: int(i),
    line: LineNo
):<1> void = let
    val k = doc_node_kind_at(d, i)
    val () = doc_layout_store_node_top(d, i, stamp_y(d, lh, is_read, wc, i, k, line))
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
):<1> void =
    if i >= n then
        ()
    else let
        prval () = doc_bounds(d)
        val here = doc_line_from(d, line, doc_node_start_at(d, i))
        val () = stamp_node(d, lh, is_read, wc, i, here)
    in
        stamp_nodes(d, n, lh, is_read, wc, i + 1, here)
    end

(* left = nlines - i lines remain; each step fills one: a line of r rows steps r * lh, inside the
   bound of the layout walk (assign_lines_left). *)
fun fill_liney_left
    {nD1,tD1:nat}
    {k,l:nat | k <= DOC_LINE_MAX; l + k <= DOC_LINE_MAX}
    {b:nat | b <= tD1}
    {v:nat | v <= WALK(b,k)}
    {h:nat | h <= PX_SUM_MAX}
    .<k>.
(
    left: int(k),
    d: !DocOf(nD1, tD1),
    i: int(l),
    lh: int(h),
    b: int(b),
    y: llint(v),
    wc: WrapCols
):<1> DocPx = let
    prval () = doc_bounds(d)
in
    if left = 0 then
        y
    else let
        val @(inside, st, en) = line_span(d, i, b)
    in
        if inside then let
            val step = rows_times_lh(line_rows_in(d, i, st, en, wc), lh)
            val () = doc_layout_store_line_px(d, i, y, step)
        in
            fill_liney_left(arith_sub(left, 1), d, arith_add(i, 1), lh, en, llint_add(y, step), wc)
        end else let
            val step = rows_times_lh(1, lh)
            val () = doc_layout_store_line_px(d, i, y, step)
        in
            fill_liney_left(arith_sub(left, 1), d, arith_add(i, 1), lh, b, llint_add(y, step), wc)
        end
    end
end

fn fill_plain_lines{nD1,tD1:nat}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    wc: WrapCols
):<1> DocPx = fill_liney_left(doc_nlines(d), d, 0, lh, 0, llint_of_int(0), wc)

fn doc_layout_calc{nD1,tD1:nat}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    n: int,
    is_read: int,
    colw: int
):<1> DocPx = let
    val wc = doc_wrap_cols(colw)
in
    if is_off(doc_is_md(d)) orelse ieq(n, 0) then
        fill_plain_lines(d, lh, wc)
    else let
        val () = doc_layout_ast_prepare(d, lh)
        var cur: int = 0
        val t = assign_lines_all(d, lh, is_read, wc, cur)
        val () = stamp_nodes(d, doc_node_count(d), lh, is_read, wc, 0, 0)
    in
        t
    end
end

(* The step of a line laid out again in place: its span from the text start. *)
fn line_restep{nD1,tD1:nat}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    is_read: int,
    wc: WrapCols,
    line: LineNo,
    cur: &int >> _
):<1> DocPx = let
    prval () = doc_bounds(d)
in
    let
        val @(inside, st, en) = line_span(d, line, 0)
    in
        if inside then
            line_calc_step(
                d,
                line,
                doc_node_count(d),
                lh,
                is_read,
                line_rows_in(d, line, st, en, wc),
                st,
                en,
                cur
            )
        else
            line_calc_step(
                d,
                line,
                doc_node_count(d),
                lh,
                is_read,
                1,
                doc_line_start(d, line),
                line_end_of(d, line),
                cur
            )
    end
end

(* Incremental relayout after visual rows of lines [first,last] changed with the
   document version unchanged: node visibility and widget heights are as the
   last full layout left them, so only those line steps, the y of every later
   line, and nodes reaching past the first changed line need recomputing. *)
fun restep
    {nD1,tD1:nat}
    {l:nat}
    {e:int | l <= e + 1; e < DOC_LINE_MAX}
    {h:nat | h <= PX_SUM_MAX}
    .<e+1-l>.
(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    is_read: int,
    wc: WrapCols,
    line: int(l),
    last: int(e),
    cur: &int >> _
):<1> void =
    if line > last then
        ()
    else let
        val step = line_restep(d, lh, is_read, wc, line, cur)
        val () = doc_layout_store_line_px(d, line, doc_line_top(d, line), step)
    in
        restep(d, lh, is_read, wc, line + 1, last, cur)
    end

(* The y of the lines moved by an incremental relayout, or a stored value outside the bound of the
   layout walk (one no layout stored): the layout is then built again. *)
datavtype Reflowed =
    | ReflowedTo of DocPx
    | ReflowRejected of ()

(* Lines [line, nlines) remain: each step stores one, the measure is the lines left. Every stored
   step is checked against the bound of its line before it moves the lines below (WALK). *)
fun reflow
    {nD1,tD1:nat}
    {n,l:nat | l <= n; n <= DOC_LINE_MAX}
    {b:nat | b <= tD1}
    {v:nat | v <= WALK(b,n - l)}
    .<n-l>.
(nlines: int(n), d: !DocOf(nD1, tD1), line: int(l), b: int(b), y: llint(v)):<1> Reflowed = let
    prval () = doc_bounds(d)
in
    if line >= nlines then
        ReflowedTo(y)
    else let
        val step = doc_line_extent(d, line)
    in
        let
            val @(inside, st, en) = line_span(d, line, b)
        in
            if inside then
                if step <= line_step_bound(arith_add(arith_sub(en, b), 1)) then let
                    val () = doc_layout_store_line_px(d, line, y, step)
                in
                    reflow(nlines, d, arith_add(line, 1), en, llint_add(y, step))
                end else let
                    val () = rejected_value("layout_line_step", "beyond_line_bound", step)
                in
                    ReflowRejected()
                end
            else if step <= line_step_bound(1) then let
                val () = doc_layout_store_line_px(d, line, y, step)
            in
                reflow(nlines, d, arith_add(line, 1), b, llint_add(y, step))
            end else let
                val () = rejected_value("layout_line_step", "beyond_line_bound", step)
            in
                ReflowRejected()
            end
        end
    end
end

(* The y of line a (0 < a < n) after the stored lines above it: the stored y and step of line
   a - 1, checked against the bound of the layout walk at a (WALK with the bytes before line a). *)
fn reflow_at{nD1,tD1:nat}{n,a:nat | a < n; n <= DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    nlines: int(n),
    a: int(a)
):<1> Reflowed = let
    prval () = doc_bounds(d)
    val t = doc_text_len(d)
    val b = doc_line_start(d, a)
in
    if a = 0 then
        reflow(nlines, d, a, 0, llint_of_int(0))
    else if lte_g1int_int(b, t) then let
        val y = llint_add(doc_line_top(d, arith_sub(a, 1)), doc_line_extent(d, arith_sub(a, 1)))
        val bound = llint_add(
            llint_mul(llint_of_int(ROW_VALUE), llint_of_int(b)),
            llint_mul(
                llint_of_int(ROW_LINE_VALUE),
                llint_of_int(arith_add(arith_sub(DOC_LINE_MAX_VALUE, nlines), a))
            )
        )
    in
        if y <= bound then
            reflow(nlines, d, a, b, y)
        else let
            val () = rejected_value("layout_line_y", "beyond_walk_bound", y)
        in
            ReflowRejected()
        end
    end else let
        val () = rejected_value("layout_line_start", "beyond_text", llint_of_int(b))
    in
        ReflowRejected()
    end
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
):<1> void =
    if i >= n then
        ()
    else if igt(doc_node_end_at(d, i), from) then let
        prval () = doc_bounds(d)
        val here = doc_line_from(d, line, doc_node_start_at(d, i))
        val () = stamp_node(d, lh, is_read, wc, i, here)
    in
        restamp(d, n, lh, is_read, wc, i + 1, from, here)
    end else let
        prval () = doc_bounds(d)
    in
        restamp(d, n, lh, is_read, wc, i + 1, from, line)
    end

(* The last line of a dirty range cut to the lines of the document: the last line itself when it
   is one, the final line when it lies past them, and ~1 (before every line) when it is negative. *)
fn clamp_last{n:nat}(nlines: int(n), last: int):<1> [b:int | ~1 <= b; b < n] int(b) = let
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
fn doc_layout_update
    {nD1,tD1:nat}
    {n:nat | n <= DOC_LINE_MAX}
    {a:nat | a < n}
    {h:nat | h <= PX_SUM_MAX}
(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    is_read: int,
    colw: int,
    nlines: int(n),
    a: int(a),
    last: int
):<1> Reflowed = let
    val wc = doc_wrap_cols(colw)
    val [b:int] b = clamp_last(nlines, last)
    var cur: int = 0
    val () = (
        if b >= a then
            restep(d, lh, is_read, wc, a, b, cur)
        else
            ()
    )
in
    case+ reflow_at(d, nlines, a) of
    | ~ReflowedTo(height) => let
            val () = restamp(d, doc_node_count(d), lh, is_read, wc, 0, doc_line_start(d, a), a)
        in
            ReflowedTo(height)
        end
    | ~ReflowRejected() => ReflowRejected()
end

(* The work a layout did: none (the cached height kept), a full build, an update in place, or an
   update that fell back to a full build. *)
datatype LayoutWork =
    | LayoutKept
    | LayoutBuilt
    | LayoutUpdated
    | LayoutUpdatedThenBuilt

(* What a layout ended with: the document's height, the way it was made (build, cache, update,
   edit) and the work it did. *)
typedef LaidOut = @{
    source = string,
    height = DocPx,
    work = LayoutWork
}

fn laid_out(source: string, height: DocPx, work: LayoutWork):<> LaidOut =
    @{source = source, height = height, work = work}

(* An update that could not re-lay out in place and built the layout (laid) instead. *)
fn update_fell_back(laid: LaidOut):<> LaidOut =
    laid_out(laid.source, laid.height, LayoutUpdatedThenBuilt())

(* The work of a layout, counted on f: the shell publishes it to the layout counters
   (core_runtime/work_publish.sats). *)
fn layout_work_count(f: !Font, work: LayoutWork):<!wrt> void =
    case+ work of
    | LayoutKept() => ()
    | LayoutBuilt() => font_count(f, CountLayoutBuilds())
    | LayoutUpdated() => font_count(f, CountLayoutUpdates())
    | LayoutUpdatedThenBuilt() => let
            val () = font_count(f, CountLayoutUpdates())
        in
            font_count(f, CountLayoutBuilds())
        end

(* The int faces: a document coordinate past an int is rejected visibly (the document then has no
   height) rather than narrowed silently. *)
fn layout_height(laid: LaidOut):<1> [n:nat] int(n) = let
    val h = laid.height
in
    if h <= llint_of_int(LAYOUT_INT_MAX) then
        int_of_llint(h)
    else let
        val () = println!(
            "event=doc_layout status=rejected reason=beyond_int source=",
            laid.source,
            " value=",
            h
        )
    in
        0
    end
end

fn layout_rebuild{nD1,tD1:nat}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    is_read: int,
    colw: int,
    version: int,
    key: int,
    wrap: int
):<1> LaidOut = let
    val height = doc_layout_calc(d, lh, doc_nnodes(d), is_read, colw)
    val () = doc_visual_index(d)
    val () = doc_layout_cache_keep(d, version, key, height, is_read, wrap)
in
    laid_out("build", height, LayoutBuilt())
end

(* The cache matches: re-lay out only the dirty rows, or keep the cached height. *)
fn layout_cached{nD1,tD1:nat}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    is_read: int,
    colw: int,
    version: int,
    key: int,
    wrap: int
):<1> LaidOut = let
    val @(first, last) = doc_layout_dirty_rows(d)
in
    if ilt(first, 0) then
        laid_out("cache", doc_layout_cache_extent(d), LayoutKept())
    else if is_off(doc_is_md(d)) orelse ieq(doc_nnodes(d), 0) then
        laid_out("cache", doc_layout_cache_extent(d), LayoutKept())
    else let
        val nlines = doc_nlines(d)
        val f = index_below(nlines, first)
    in
        if f >= 0 then
            case+ doc_layout_update(d, lh, is_read, colw, nlines, f, last) of
            | ~ReflowedTo(height) => let
                    val () = doc_visual_index(d)
                    val () = doc_layout_cache_keep(d, version, key, height, is_read, wrap)
                in
                    laid_out("update", height, LayoutUpdated())
                end
            | ~ReflowRejected() =>
                update_fell_back(layout_rebuild(d, lh, is_read, colw, version, key, wrap))
        else let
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
fn restep_lines{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    is_read: int,
    wc: WrapCols,
    first: int,
    last: int
):<1> void = let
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

(* The line right after the last one (the only line past the table that has a line before it in the
   table) is the end of the last line; every other line outside the table (negative, or further
   past) has no line before it in the table, so the height is 0 as the line geometry reads it. *)
fn reflow_past{nD1,tD1:nat}{n:nat | n <= DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    nlines: int(n),
    line: int
):<1> Reflowed = let
    val after = index_below(arith_add(nlines, 1), line)
in
    if after >= 1 then let
        val y =
            llint_add(doc_line_top(d, arith_sub(after, 1)), doc_line_extent(d, arith_sub(after, 1)))
    in
        if y <= docpx_max() then
            ReflowedTo(y)
        else let
            val () = rejected_value("layout_line_y", "beyond_doc_px", y)
        in
            ReflowRejected()
        end
    end else
        ReflowedTo(llint_of_int(0))
end

(* The y of every line from `line` on, after the steps before it: the document height. A line
   past the table has no lines to move: the height is the end of the line before it. *)
fn reflow_from{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int):<1> Reflowed = let
    val nlines = doc_nlines(d)
    val l = index_below(nlines, line)
in
    if l >= 0 then
        reflow_at(d, nlines, l)
    else
        reflow_past(d, nlines, line)
end

(* Text edits since the cached layout changed lines [first, last] only (doc_layout_edited): those
   nodes are prepared and those lines re-stepped, with any lines whose visual rows changed since
   (doc_layout_mark_rows); the lines below are moved and the nodes from the first such line on
   re-stamped, as doc_layout_update does. A stored value outside the layout bound builds the
   layout again. *)
fn layout_edited{nD1,tD1:nat}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    is_read: int,
    colw: int,
    version: int,
    key: int,
    wrap: int,
    edited: DocLayoutEdited
):<1> LaidOut = let
    val wc = doc_wrap_cols(colw)
    val () = doc_layout_ast_prepare_lines(d, lh, edited.first, edited.last)
    val () = restep_lines(d, lh, is_read, wc, edited.first, edited.last)
    val @(rows_first, rows_last) = doc_layout_dirty_rows(d)
    val () = restep_lines(d, lh, is_read, wc, rows_first, rows_last)
    val from =
        if ige(rows_first, 0) then
            min(edited.first, rows_first)
        else
            edited.first
in
    case+ reflow_from(d, from) of
    | ~ReflowedTo(height) => let
            val () =
                restamp(d, doc_node_count(d), lh, is_read, wc, 0, doc_line_start(d, from), from)
            val () = doc_visual_index(d)
            val () = doc_layout_cache_keep(d, version, key, height, is_read, wrap)
        in
            laid_out("edit", height, LayoutUpdated())
        end
    | ~ReflowRejected() =>
        update_fell_back(layout_rebuild(d, lh, is_read, colw, version, key, wrap))
end

(* The edited path needs stamped node heights (visual rows) and a markdown node table; the
   cached layout must be the one the edits started from, under the same key and caret lines. *)
fn edits_apply{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    edited: DocLayoutEdited,
    key: int,
    is_read: int
):<1> bool =
    edited.found
        andalso doc_visual_active(d)
        andalso is_on(doc_is_md(d))
        andalso igt(doc_nnodes(d), 0)
        andalso doc_layout_cache_match(d, edited.base, key, is_read)

fn layout_changed{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    is_read: int,
    colw: int,
    version: int,
    key: int,
    wrap: int
):<1> LaidOut = let
    val edited = doc_layout_edited(d)
in
    if edits_apply(d, edited, key, is_read) then
        layout_edited(d, lh, is_read, colw, version, key, wrap, edited)
    else
        layout_rebuild(d, lh, is_read, colw, version, key, wrap)
end

fn layout_laid{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    line_height: PxSumNat,
    is_read: int,
    colw: int
):<1> LaidOut = let
    val [h:int] lh = (if line_height < 8 then 8 else line_height): PxSumNat
    val version = doc_layout_version(d)
    val wrap = doc_wrap_cols(colw)
    val key = arith_add(lh, arith_mul(wrap, 1000))
in
    if doc_layout_cache_match(d, version, key, is_read) then
        layout_cached(d, lh, is_read, colw, version, key, wrap)
    else
        layout_changed(d, lh, is_read, colw, version, key, wrap)
end

implement doc_layout_mode(f, d, line_height, is_read, colw) = let
    val laid = layout_laid(d, line_height, is_read, colw)
    val () = layout_work_count(f, laid.work)
in
    layout_height(laid)
end

implement doc_layout_clocked(f, d, line_height, is_read, colw) = let
#ifdef ANTHRACITE_PHASE_PROBE
#then
    val t0 = performance_mark()
#endif
    val laid = layout_laid(d, line_height, is_read, colw)
#ifdef ANTHRACITE_PHASE_PROBE
#then
    val () = performance_mark_end(PERF_PHASE_DOC_LAYOUT, t0)
#endif
    val () = layout_work_count(f, laid.work)
in
    laid.height
end

implement doc_layout(d, line_height) = layout_height(layout_laid(d, line_height, 0, 800))
