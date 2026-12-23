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
staload "data_ast/layout/layout.sats"
staload "data_ast/layout/layout_engine.sats"
staload "data_ast/layout/layout_inline.sats"
#include "foundation/quotient.hats"
#include "data_ast/span_last_byte.hats"
staload "data_ast/document/doc_layout_cache.sats"
staload "data_ast/document/doc_layout_input.sats"
staload "data_ast/document/doc_visual.sats"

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
    line: DocLine,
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
    line: DocLine,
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
fun advance_node_cursor{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    st: DocPos
):<!ntm> natLte(n) =
    if i >= n then
        n
    else if doc_node_start_at(d, i) < st then let
        prval () = doc_bounds(d)
    in
        advance_node_cursor(d, n, i + 1, st)
    end else
        i

fn line_end_of{n,t:nat}(d: !DocOf(n, t), line: DocLine):<1> DocPos = let
    prval () = doc_bounds(d)
in
    if line + 1 < doc_nlines(d) then
        doc_line_start(d, line + 1)
    else
        doc_text_len(d)
end

(* The text rows of its line a visible image or embed is placed below: every row for one beside
   other text, the marker row for an embed that is a list item's own content, none otherwise. *)
fn widget_rows_above{n,t:nat}{i:nat | i < n}{r:pos}(
    d: !DocOf(n, t),
    i: int(i),
    st: DocPos,
    en: DocPos,
    rows: int(r)
):<1> [w:nat | w <= r] int(w) =
    if embed_is_inline(d, st, en, doc_node_start_at(d, i), doc_node_end_at(d, i)) then
        rows
    else if is_kind(doc_node_kind_at(d, i), KEmbed) andalso doc_node_on_list_line(d, i) then
        LIST_MARKER_ROWS
    else
        0

(* The rows above the first widget starting in [st, en) that has text above it. *)
fun line_widget_rows{n,t:nat}{i:nat | i <= n}{r:pos} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    st: DocPos,
    en: DocPos,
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
            line_widget_rows(d, n, i + 1, st, en, rows)
    end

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
fun line_scan_extras
    {n,t:nat}
    {i:nat | i <= n}
    {h:nat | h <= PX_SUM_MAX}
    {a,x:nat | a <= WIDGET_MAX; x <= 3 * h + 24}
    .<n-i>.
(
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    en: DocPos,
    lh: int(h),
    preview: Toggle,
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
                if is_on(preview) then
                    line_heading_extra(k, lh)
                else
                    0
            ): [e:nat | e <= 3 * h + 24] int(e)
            val use_h = (if ex > acc_h then ex else acc_h): [e:nat | e <= 3 * h + 24] int(e)
        in
            line_scan_extras(d, n, i + 1, en, lh, preview, use_w, use_h)
        end
    end

(* Does a node starting in [st, en) carry FL_LINE_HIDDEN (a fence, a setext underline,
   a comment or math block line, a standalone block id)? The read view gives
   such a line no height. *)
fun line_hidden_scan{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    en: DocPos
):<1> bool =
    if i >= n then
        false
    else if doc_node_start_at(d, i) >= en then
        false
    else if anth_bit(doc_node_flags_at(d, i), FL_LINE_HIDDEN) != 0 then
        true
    else let
        prval () = doc_bounds(d)
    in
        line_hidden_scan(d, n, i + 1, en)
    end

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

(* The step of a line shown rendered: 0 when its markup hides it, else its rows with the tallest
   widget or its heading's height and pads. cur: the first node that starts on it, or n. *)
fn preview_line_step{n,t:nat}{h:nat | h <= PX_SUM_MAX}{r:pos | r <= DOC_PX_ROWS}{c:nat | c <= n}(
    d: !DocOf(n, t),
    line: DocLine,
    nn: int(n),
    lh: int(h),
    rows: int(r),
    st: DocPos,
    en: DocPos,
    cur: int(c)
):<1> [s:nat | s <= ROW * r + LINE] llint(s) =
    if line_hidden_scan(d, nn, cur, en) then
        llint_of_int(0)
    else let
        val @(extra, hpad) = line_scan_extras(d, nn, cur, en, lh, On, 0, 0)
        val hk = doc_line_heading_kind(d, line)
        val @(snum, sden) = doc_heading_scale_of(hk)
    in
        if extra > 0 then
            llint_add(
                rows_times_lh(line_widget_rows(d, nn, cur, st, en, rows), lh),
                llint_of_int(extra + hpad)
            )
        else if snum > sden then let
            val pads = doc_heading_line_top_pad(line, hk) + doc_heading_bottom_pad_of(hk)
        in
            llint_add(rows_times_2lh(rows, heading_row_px(lh, snum, sden)), llint_of_int(pads))
        end else
            llint_add(rows_times_lh(rows, lh), llint_of_int(extra + hpad))
    end

fn line_calc_step{n,t:nat}{h:nat | h <= PX_SUM_MAX}{r:pos | r <= DOC_PX_ROWS}(
    d: !DocOf(n, t),
    line: DocLine,
    nn: int(n),
    lh: int(h),
    read: Toggle,
    rows: int(r),
    st: DocPos,
    en: DocPos,
    cur: &natLte(n) >> _
):<1> [s:nat | s <= ROW * r + LINE] llint(s) =
    if doc_is_line_hidden(d, line) = 1 then
        llint_of_int(0)
    else let
        val () = cur := advance_node_cursor(d, nn, cur, st)
    in
        if doc_line_is_preview(d, read, line) then
            preview_line_step(d, line, nn, lh, rows, st, en, cur)
        else let
            val @(extra, _) = line_scan_extras(d, nn, cur, en, lh, Off, 0, 0)
        in
            llint_add(rows_times_lh(rows, lh), llint_of_int(extra))
        end
    end

(* The bytes [s, e) of a line and whether its stored start opens a span of the text at or after b
   (the bytes laid out before it): a line that does not has no bytes of its own to wrap. A flat
   triple, the flag's index the condition, so a line costs no allocation. *)
fn line_span{nD1,tD1:nat}{b:nat | b <= tD1}(
    d: !DocOf(nD1, tD1),
    line: DocLine,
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
    read: Toggle,
    wc: WrapCols,
    cur: &natLte(n) >> _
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
            val step = line_calc_step(d, line, doc_node_count(d), lh, read, rows, st, en, cur)
            val () = doc_layout_store_line_px(d, line, y, step)
        in
            assign_lines_left(
                arith_sub(left, 1),
                d,
                lh,
                arith_add(line, 1),
                en,
                llint_add(y, step),
                read,
                wc,
                cur
            )
        end else let
            val step = line_calc_step(
                d,
                line,
                doc_node_count(d),
                lh,
                read,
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
                read,
                wc,
                cur
            )
        end
    end
end

fn assign_lines_all{nD1,tD1:nat}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    read: Toggle,
    wc: WrapCols,
    cur: &natLte(nD1) >> _
):<1> DocPx = assign_lines_left(doc_nlines(d), d, lh, 0, 0, llint_of_int(0), read, wc, cur)

(* first: the line of the node start; the last line is found walking forward from it. *)
fn stamp_height{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    k: NodeKind,
    first: DocLine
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
    read: Toggle,
    wc: WrapCols,
    i: int(i),
    k: NodeKind,
    line: DocLine
):<1> DocPx = let
    val ly = doc_line_top(d, line)
    val widget = is_kind(k, KImage) orelse is_kind(k, KEmbed)
in
    if not(widget) then
        ly
    else let
        val rows = line_source_rows(d, line, wc)
        val above = (
            if not(doc_line_is_preview(d, read, line)) then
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
    read: Toggle,
    wc: WrapCols,
    i: int(i),
    line: DocLine
):<1> void = let
    val k = doc_node_kind_at(d, i)
    val () = doc_layout_store_node_top(d, i, stamp_y(d, lh, read, wc, i, k, line))
in
    stamp_height(d, i, k, line)
end

(* Each step stamps one of the n nodes; line is the line of the previous node start (node
   starts do not fall, so a forward cursor finds each start's line, doc_line_from). *)
fun stamp_nodes{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    lh: PxSumNat,
    read: Toggle,
    wc: WrapCols,
    i: int(i),
    line: DocLine
):<1> void =
    if i >= n then
        ()
    else let
        prval () = doc_bounds(d)
        val here = doc_line_from(d, line, doc_node_start_at(d, i))
        val () = stamp_node(d, lh, read, wc, i, here)
    in
        stamp_nodes(d, n, lh, read, wc, i + 1, here)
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
    read: Toggle,
    colw: PxSumNat
):<1> DocPx = let
    val wc = doc_wrap_cols(colw)
in
    if is_off(doc_is_md(d)) orelse doc_node_count(d) = 0 then
        fill_plain_lines(d, lh, wc)
    else let
        val () = doc_layout_ast_prepare(d, lh)
        var cur: natLte(nD1) = 0
        val t = assign_lines_all(d, lh, read, wc, cur)
        val () = stamp_nodes(d, doc_node_count(d), lh, read, wc, 0, 0)
    in
        t
    end
end

(* The step of a line laid out again in place: its span from the text start. *)
fn line_restep{nD1,tD1:nat}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    read: Toggle,
    wc: WrapCols,
    line: DocLine,
    cur: &natLte(nD1) >> _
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
                read,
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
                read,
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
   line, and nodes reaching past the first changed line need recomputing; when the
   last changed line ends where it did, so do no line and no node below it (relayout_below). *)
fun restep
    {nD1,tD1:nat}
    {l:nat}
    {e:int | l <= e + 1; e < DOC_LINE_MAX}
    {h:nat | h <= PX_SUM_MAX}
    .<e+1-l>.
(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    read: Toggle,
    wc: WrapCols,
    line: int(l),
    last: int(e),
    cur: &natLte(nD1) >> _
):<1> void =
    if line > last then
        ()
    else let
        val step = line_restep(d, lh, read, wc, line, cur)
        val () = doc_layout_store_line_px(d, line, doc_line_top(d, line), step)
    in
        restep(d, lh, read, wc, line + 1, last, cur)
    end

(* The y at which the lines moved by an incremental relayout end, or ~1 for a stored value outside
   the bound of the layout walk (one no layout stored): the layout is then built again. A coordinate
   only once its sign is tested, and no box, so a relayout costs no allocation. *)
typedef Reflowed = [v:int | ~1 <= v; v <= DOC_PX_MAX] llint(v)

fn reflow_rejected():<> llint(~1) = llint_of_int(~1)

(* Lines [line, stop) remain, of the n lines of the document: each step stores one, the measure is
   the lines left. Every stored step is checked against the bound of its line before it moves the
   lines below (WALK). *)
fun reflow
    {nD1,tD1:nat}
    {n,s,l:nat | l <= s; s <= n; n <= DOC_LINE_MAX}
    {b:nat | b <= tD1}
    {v:nat | v <= WALK(b,n - l)}
    .<s-l>.
(
    nlines: int(n),
    stop: int(s),
    d: !DocOf(nD1, tD1),
    line: int(l),
    b: int(b),
    y: llint(v)
):<1> Reflowed = let
    prval () = doc_bounds(d)
in
    if line >= stop then
        y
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
                    reflow(nlines, stop, d, arith_add(line, 1), en, llint_add(y, step))
                end else let
                    val () = rejected_value("layout_line_step", "beyond_line_bound", step)
                in
                    reflow_rejected()
                end
            else if step <= line_step_bound(1) then let
                val () = doc_layout_store_line_px(d, line, y, step)
            in
                reflow(nlines, stop, d, arith_add(line, 1), b, llint_add(y, step))
            end else let
                val () = rejected_value("layout_line_step", "beyond_line_bound", step)
            in
                reflow_rejected()
            end
        end
    end
end

(* The y of the lines [a, stop) after the stored lines above them: from the stored y and step of
   line a - 1, checked against the bound of the layout walk at a (WALK with the bytes before line
   a). The y they end at is the y of line `stop`, or the height when no line is left. *)
fn reflow_at{nD1,tD1:nat}{n,a,s:nat | a < s; s <= n; n <= DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    nlines: int(n),
    a: int(a),
    stop: int(s)
):<1> Reflowed = let
    prval () = doc_bounds(d)
    val t = doc_text_len(d)
    val b = doc_line_start(d, a)
in
    if a = 0 then
        reflow(nlines, stop, d, a, 0, llint_of_int(0))
    else if lte_g1int_int(b, t) then let
        val y = llint_add(doc_line_top(d, arith_sub(a, 1)), doc_line_extent(d, arith_sub(a, 1)))
        val bound = llint_add(
            llint_mul(llint_of_int(ROW_VALUE), llint_of_int(b)),
            llint_mul(
                llint_of_int(ROW_LINE_VALUE),
                llint_of_int(arith_add(arith_sub(DOC_LINE_LIMIT, nlines), a))
            )
        )
    in
        if y <= bound then
            reflow(nlines, stop, d, a, b, y)
        else let
            val () = rejected_value("layout_line_y", "beyond_walk_bound", y)
        in
            reflow_rejected()
        end
    end else let
        val () = rejected_value("layout_line_start", "beyond_text", llint_of_int(b))
    in
        reflow_rejected()
    end
end

(* Nodes reaching past offset `from` that start before offset `upto` are stamped again (node starts
   do not fall, so the first one from there on ends the walk); line is the line cursor of
   stamp_nodes (only the stamped nodes move it). *)
fun restamp{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    lh: PxSumNat,
    read: Toggle,
    wc: WrapCols,
    i: int(i),
    from: DocPos,
    upto: DocPos,
    line: DocLine
):<1> void =
    if i >= n then
        ()
    else if doc_node_end_at(d, i) > from then let
        prval () = doc_bounds(d)
        val start = doc_node_start_at(d, i)
    in
        if start >= upto then
            ()
        else let
            val here = doc_line_from(d, line, start)
            val () = stamp_node(d, lh, read, wc, i, here)
        in
            restamp(d, n, lh, read, wc, i + 1, from, upto, here)
        end
    end else let
        prval () = doc_bounds(d)
    in
        restamp(d, n, lh, read, wc, i + 1, from, upto, line)
    end

(* The nodes reaching past the start of line `line`, stamped to the end of the document. *)
fn restamp_all{n,t:nat}(
    d: !DocOf(n, t),
    lh: PxSumNat,
    read: Toggle,
    wc: WrapCols,
    line: DocLine
):<1> void =
    restamp(d, doc_node_count(d), lh, read, wc, 0, doc_line_start(d, line), doc_text_len(d), line)

(* The lines were moved (to end at moved): the nodes reaching past the start of line `line` follow them. *)
fn relayout_stamped{n,t:nat}(
    d: !DocOf(n, t),
    lh: PxSumNat,
    read: Toggle,
    wc: WrapCols,
    line: DocLine,
    moved: Reflowed
):<1> Reflowed = let
    val () =
        if moved >= llint_of_int(0) then
            restamp_all(d, lh, read, wc, line)
        else
            ()
in
    moved
end

(* Whether no line of [line, n) is folded away. *)
fun lines_shown{nD1,tD1:nat}{n,l:nat | l <= n; n <= DOC_LINE_MAX} .<n-l>. (
    d: !DocOf(nD1, tD1),
    nlines: int(n),
    line: int(l)
):<1> bool =
    if line >= nlines then
        true
    else if doc_is_line_hidden(d, line) = 1 then
        false
    else
        lines_shown(d, nlines, arith_add(line, 1))

(* The lines [stop, n) kept their steps and line `stop` its y, so they and the height stand as the
   cached layout left them, and so do the nodes that start on them: a parse carries their y and
   height (doc_node_readd). A node starting on a folded line is the exception: the fold sweep of an
   edit clears its height (sync_one_node_hidden), so a folded line below has every node stamped. *)
fn relayout_settled{nD1,tD1:nat}{n,a,s:nat | a < s; s < n; n <= DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    read: Toggle,
    wc: WrapCols,
    nlines: int(n),
    a: int(a),
    stop: int(s)
):<1> Reflowed = let
    val () =
        if lines_shown(d, nlines, stop) then
            restamp(
                d,
                doc_node_count(d),
                lh,
                read,
                wc,
                0,
                doc_line_start(d, a),
                doc_line_start(d, stop),
                a
            )
        else
            restamp_all(d, lh, read, wc, a)
in
    doc_layout_cache_extent(d)
end

(* The last line of a dirty range cut to the lines of the document. *)
fn clamp_last{n:nat}(nlines: int(n), last: DocLine):<> [b:int | ~1 <= b; b < n] int(b) =
    if last < nlines then last else nlines - 1

(* After lines a .. last of the cached layout were stepped again (last is clamped to the final
   line): the y of every line from a on and the y and height of the nodes reaching past its start;
   the result is the document height. The lines below `last` are left alone when it ends where it
   did. *)
fn relayout_below{nD1,tD1:nat}{n,a:nat | a < n; n <= DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    read: Toggle,
    wc: WrapCols,
    nlines: int(n),
    a: int(a),
    last: DocLine
):<1> Reflowed = let
    val stop = arith_add(max(a, clamp_last(nlines, last)), 1)
    val moved = reflow_at(d, nlines, a, stop)
in
    if moved < llint_of_int(0) then
        moved
    else if stop >= nlines then
        relayout_stamped(d, lh, read, wc, a, moved)
    else if moved = doc_line_top(d, stop) then
        relayout_settled(d, lh, read, wc, nlines, a, stop)
    else
        relayout_stamped(d, lh, read, wc, a, reflow_at(d, nlines, stop, nlines))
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
    read: Toggle,
    colw: PxSumNat,
    nlines: int(n),
    a: int(a),
    last: DocLine
):<1> Reflowed = let
    val wc = doc_wrap_cols(colw)
    val [b:int] b = clamp_last(nlines, last)
    var cur: natLte(nD1) = 0
    val () = (
        if b >= a then
            restep(d, lh, read, wc, a, b, cur)
        else
            ()
    )
in
    relayout_below(d, lh, read, wc, nlines, a, last)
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
    read: Toggle,
    colw: PxSumNat,
    version: DocCounter,
    key: LayoutKey,
    wrap: WrapCols
):<1> LaidOut = let
    val height = doc_layout_calc(d, lh, read, colw)
    val () = doc_visual_index(d)
    val () = doc_layout_cache_keep(d, version, key, height, read, wrap)
in
    laid_out("build", height, LayoutBuilt())
end

(* The end of a layout in place (source: what it was made by): the moved layout is kept, a rejected
   one is built again. *)
fn layout_moved{nD1,tD1:nat}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    read: Toggle,
    colw: PxSumNat,
    version: DocCounter,
    key: LayoutKey,
    wrap: WrapCols,
    source: string,
    moved: Reflowed
):<1> LaidOut =
    if moved >= llint_of_int(0) then let
        val () = doc_visual_index(d)
        val () = doc_layout_cache_keep(d, version, key, moved, read, wrap)
    in
        laid_out(source, moved, LayoutUpdated())
    end else
        update_fell_back(layout_rebuild(d, lh, read, colw, version, key, wrap))

(* The cache matches: re-lay out only the dirty rows, or keep the cached height. *)
fn layout_cached{nD1,tD1:nat}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    read: Toggle,
    colw: PxSumNat,
    version: DocCounter,
    key: LayoutKey,
    wrap: WrapCols
):<1> LaidOut = let
    val @(first, last) = doc_layout_dirty_rows(d)
in
    if first < 0 then
        laid_out("cache", doc_layout_cache_extent(d), LayoutKept())
    else if is_off(doc_is_md(d)) orelse doc_node_count(d) = 0 then
        laid_out("cache", doc_layout_cache_extent(d), LayoutKept())
    else let
        val nlines = doc_nlines(d)
    in
        if first < nlines then
            layout_moved(
                d,
                lh,
                read,
                colw,
                version,
                key,
                wrap,
                "update",
                doc_layout_update(d, lh, read, colw, nlines, first, last)
            )
        else let
            (* A dirty range starting past the last line cannot be re-laid out in place. *)
            val () = println!(
                "event=doc_layout_update status=rejected reason=dirty_range_past_end first=",
                first,
                " lines=",
                nlines
            )
        in
            layout_rebuild(d, lh, read, colw, version, key, wrap)
        end
    end
end

(* Lines [first, last] re-laid out in place (their y is set by the reflow that follows);
   last is clamped to the final line, an empty range does nothing. *)
fn restep_lines{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    read: Toggle,
    wc: WrapCols,
    first: DocLine,
    last: DocLine
):<1> void = let
    val stop = clamp_last(doc_nlines(d), last)
    var cur: natLte(nD1) = 0
in
    if first <= stop then
        restep(d, lh, read, wc, first, stop, cur)
    else
        ()
end

(* The document height when the first line laid out again lies past the table: there are no lines to
   move, so it is the end of the line before it, and 0 when that one lies past the table too. *)
fn height_before{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: DocLine):<1> Reflowed =
    if line = 0 then
        llint_of_int(0)
    else let
        (* both read 0 for a line past the table *)
        val y = llint_add(doc_line_top(d, line - 1), doc_line_extent(d, line - 1))
    in
        if y <= docpx_max() then
            y
        else let
            val () = rejected_value("layout_line_y", "beyond_doc_px", y)
        in
            reflow_rejected()
        end
    end

(* After the lines `from` .. `last` were stepped again: the y of the lines and nodes they move. *)
fn relayout_from{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    read: Toggle,
    wc: WrapCols,
    from: DocLine,
    last: DocLine
):<1> Reflowed = let
    val nlines = doc_nlines(d)
in
    if from < nlines then
        relayout_below(d, lh, read, wc, nlines, from, last)
    else
        relayout_stamped(d, lh, read, wc, from, height_before(d, from))
end

(* Text edits since the cached layout changed lines [first, last] only (doc_layout_edited): those
   nodes are prepared and those lines re-stepped, with any lines whose visual rows changed since
   (doc_layout_mark_rows); the lines below are moved and the nodes from the first such line on
   re-stamped, as doc_layout_update does (relayout_below). A stored value outside the layout bound
   builds the layout again. *)
fn layout_edited{nD1,tD1:nat}{h:nat | h <= PX_SUM_MAX}(
    d: !DocOf(nD1, tD1),
    lh: int(h),
    read: Toggle,
    colw: PxSumNat,
    version: DocCounter,
    key: LayoutKey,
    wrap: WrapCols,
    edited: DocLayoutEdited
):<1> LaidOut = let
    val wc = doc_wrap_cols(colw)
    val () = doc_layout_ast_prepare_lines(d, lh, edited.first, edited.last)
    val () = restep_lines(d, lh, read, wc, edited.first, edited.last)
    val @(rows_first, rows_last) = doc_layout_dirty_rows(d)
    val moved = (
        if rows_first < 0 then
            relayout_from(d, lh, read, wc, edited.first, edited.last)
        else let
            val () = restep_lines(d, lh, read, wc, rows_first, rows_last)
            val from = min(edited.first, rows_first)
        in
            relayout_from(d, lh, read, wc, from, max(edited.last, rows_last))
        end
    ): Reflowed
in
    layout_moved(d, lh, read, colw, version, key, wrap, "edit", moved)
end

(* The edited path needs stamped node heights (visual rows) and a markdown node table; the
   cached layout must be the one the edits started from, under the same key and caret lines. *)
fn edits_apply{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    edited: DocLayoutEdited,
    key: LayoutKey,
    read: Toggle
):<1> bool = let
    val @{found = found, base = base, first = _, last = _} = edited
in
    if found then
        doc_visual_active(d)
            andalso is_on(doc_is_md(d))
            andalso doc_node_count(d) > 0
            andalso doc_layout_cache_match(d, base, key, read)
    else
        false
end

fn layout_changed{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    read: Toggle,
    colw: PxSumNat,
    version: DocCounter,
    key: LayoutKey,
    wrap: WrapCols
):<1> LaidOut = let
    val edited = doc_layout_edited(d)
in
    if edits_apply(d, edited, key, read) then
        layout_edited(d, lh, read, colw, version, key, wrap, edited)
    else
        layout_rebuild(d, lh, read, colw, version, key, wrap)
end

fn layout_laid{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    line_height: PxSumNat,
    read: Toggle,
    colw: PxSumNat
):<1> LaidOut = let
    val [h:int] lh = (if line_height < 8 then 8 else line_height): PxSumNat
    val version = doc_layout_version(d)
    val wrap = doc_wrap_cols(colw)
    val key = arith_add(lh, arith_mul(wrap, 1000))
in
    if doc_layout_cache_match(d, version, key, read) then
        layout_cached(d, lh, read, colw, version, key, wrap)
    else
        layout_changed(d, lh, read, colw, version, key, wrap)
end

implement doc_layout_mode(f, d, line_height, read, colw) = let
    val laid = layout_laid(d, line_height, read, colw)
    val () = layout_work_count(f, laid.work)
in
    layout_height(laid)
end

implement doc_layout_clocked(f, d, line_height, read, colw) = let
#ifdef ANTHRACITE_PHASE_PROBE
#then
    val t0 = performance_mark()
#endif
    val laid = layout_laid(d, line_height, read, colw)
#ifdef ANTHRACITE_PHASE_PROBE
#then
    val () = performance_mark_end(PERF_PHASE_DOC_LAYOUT, t0)
#endif
    val () = layout_work_count(f, laid.work)
in
    laid.height
end

implement doc_layout(d, line_height) = layout_height(layout_laid(d, line_height, Off, 800))
