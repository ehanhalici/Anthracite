#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "foundation/quotient.hats"
#include "foundation/doc_pixel_ops.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES = 256

staload "airlock.sats"
staload "mem.sats"
staload "ui_workspace/common/ui_common.sats"
staload "foundation/pixel.sats"
staload "foundation/instant.sats"
staload "foundation/work_tally.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "core_render/render.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/span/font_span.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/native/text/native_text_analysis.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/visual/visual_layout.sats"

(* Positions are relative to the paragraph start and statically at most L, the
   source length the wrap tables were sized for (WrapTablesOf(L): break flags and
   prefix advances for the positions 0..L), so every table read is proven. *)
datavtype ExactRow(L:int) =
    {r:nat | r <= L} ExactRow of (int(r), RowPixels, Option_vt(FontSpanLayout))

fn span_pixels(layout: !FontSpanLayout):<1> RowPixels = font_span_pixels_of(font_span_width(layout))

fn flag_at{L,i:nat | i <= L}(t: !WrapTablesOf(L), i: int(i)):<> [v:nat | v < 256] int(v) = let
    val+ WrapTables(flags, advances) = t
in
    bufn_get(flags, i)
end

fn advance_at{L,i:nat | i <= L}(t: !WrapTablesOf(L), i: int(i)):<> I32 = let
    val+ WrapTables(flags, advances) = t
in
    bufn_get32(advances, i)
end

(* The tables hold the L + 1 positions 0..L in one allocation, so L < SZ_MAX: the capacity read
   states it (one read per wrapped line, no test). *)
fn tables_bounded{L:nat}(t: !WrapTablesOf(L)):<> [L < SZ_MAX] void = let
    val+ WrapTables(flags, advances) = t
    val capacity = bufn_capacity(flags)
in
    ()
end

fn wrap_tables_free{L:nat}(t: WrapTablesOf(L)):<1> void = let
    val+ ~WrapTables(flags, advances) = t
    val () = bufn_free(flags)
in
    bufn_free(advances)
end

(* The pixels of the units from prefix a to prefix b: no units or less cover no pixel. The difference
   of two words is taken in 64 bits; one past the int range (no shaping writes it) is measured at
   the int's largest, ROW_WIDTH_MAX pixels (user-approved bound kind, 2026-12-18). *)
fn prefix_pixels(b: I32, a: I32):<1> RowPixels = let
    val k = g1int2int_int_llint(b) - g1int2int_int_llint(a)
in
    if k <= 0LL then
        0
    else if k <= 2147483647LL then
        font_span_pixels_of(int_of_llint(k))
    else
        font_span_pixels_of(2147483647)
end

fn span_extent_pixels{L,a,b:nat | a <= b; b <= L}(
    t: !WrapTablesOf(L),
    a: int(a),
    b: int(b)
):<1> RowPixels = prefix_pixels(advance_at(t, b), advance_at(t, a))

(* The first position j in [i, e] that is a boundary (flag > 0), or e. *)
fun boundary{L,i,e:nat | i <= e; e <= L; L < SZ_MAX} .<e-i>. (
    t: !WrapTablesOf(L),
    i: int(i),
    e: int(e)
):<> [j:nat | i <= j; j <= e] int(j) =
    if i >= e then
        i
    else if flag_at(t, i) > 0 then
        i
    else
        boundary(t, i + 1, e)

(* Prefix advances select a candidate without reshaping overlapping prefixes.
   Logical source positions, not visual bidi caret coordinates, are monotonic.
   Each step moves p forward to the next boundary, so e - p shrinks. *)
fun fit{L,s,e,p:nat | s <= p; p <= e; e <= L; L < SZ_MAX} .<e-p>. (
    t: !WrapTablesOf(L),
    s: int(s),
    e: int(e),
    p: int(p),
    last: [x:nat | s <= x; x <= e] int(x),
    allowed: [x:nat | s <= x; x <= e] int(x),
    width: int
):<1> [r:nat | s <= r; r <= e] int(r) = let
    val pixels = prefix_pixels(advance_at(t, p), advance_at(t, s))
in
    if igt(pixels, width) then (
        if allowed > s then
            allowed
        else if last > s then
            last
        else
            p
    ) else if p >= e then
        p
    else if flag_at(t, p) = 5 then
        p
    else let
        val best: [x:nat | s <= x; x <= e] int(x) = if flag_at(t, p) = 3 then p else allowed
        val next = boundary(t, p + 1, e)
    in
        fit(t, s, e, next, p, best, width)
    end
end

(* Scans back from p (at most top) to lower for a break; the first break found, else the
   first boundary seen above lower, else best. *)
fun previous{L,m,p,lw,bst:nat | lw <= p; p <= m; m <= L; lw <= bst; bst <= m} .<p-lw>. (
    t: !WrapTablesOf(L),
    top: int(m),
    p: int(p),
    lw: int(lw),
    best: int(bst)
):<> [r:nat | lw <= r; r <= m] int(r) =
    if p <= lw then
        best
    else if flag_at(t, p) >= 3 then
        p
    else if best = lw andalso flag_at(t, p) > 0 then
        previous(t, top, p - 1, lw, p)
    else
        previous(t, top, p - 1, lw, best)

(* Joining/kerning can change at a row edge: shape the actual row and shrink
   if needed. A single oversized cluster is allowed, ensuring forward progress. *)
fn exact_row_fallback{L,s,e:nat | s <= e; e <= L}(
    t: !WrapTablesOf(L),
    s: int(s),
    e: int(e)
):<1> ExactRow(L) = ExactRow(e, span_extent_pixels(t, s, e), None_vt())

(* Every retry shrinks the row to a smaller end e, so e - s shrinks. *)
fun exact_row{L,s,e:nat | s <= e; e <= L; L < SZ_MAX} .<e-s>. (
    f: !Font,
    analysis: !NativeTextAnalysis,
    t: !WrapTablesOf(L),
    s: int(s),
    e: int(e),
    target: int
):<1> ExactRow(L) =
    if e <= s then
        exact_row_fallback(t, s, e)
    else
        case+ font_text_line_plan(f, analysis, s, e) of
        | ~FontSpanRejected(error) => exact_row_fallback(t, s, e)
        | ~FontSpanAccepted(layout) => let
                val width = span_pixels(layout)
            in
                if ile(width, target) then
                    ExactRow(e, width, Some_vt(layout))
                else let
                    val prev = previous(t, e - 1, e - 1, s, s)
                in
                    if prev <= s then
                        ExactRow(e, width, Some_vt(layout))
                    else let
                        val () = font_span_dispose(layout)
                    in
                        exact_row(f, analysis, t, s, prev, target)
                    end
                end
            end

fn is_specialized_block(k: NodeKind):<1> bool =
    is_kind(k, KQuote)
        orelse is_kind(k, KCallout)
        orelse is_kind(k, KCode)
        orelse is_kind(k, KTable)
        orelse is_kind(k, KTableRow)
        orelse is_kind(k, KTableCell)

fun advance_wrap_cursor_at{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    pos: int
):<1> int =
    if i >= n then
        n
    else if doc_node_end_at(d, i) <= pos orelse not(is_specialized_block(doc_node_kind_at(d, i)))
    then
        advance_wrap_cursor_at(d, n, i + 1, pos)
    else
        i

(* The cursor cur is a stored int: parsed once before the walk. *)
fn advance_wrap_cursor{n,t:nat}(d: !DocOf(n, t), n: int(n), cur: int, pos: int):<1> int = let
    prval () = doc_bounds(d)
in
    case+ node_ix(n, cur) of
    | @{found = false, at = _} => n
    | @{found = true, at = c} => advance_wrap_cursor_at(d, n, c, pos)
end

fun block_kind_at{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    pos: int,
    i: int(i),
    best_k: NodeKind
):<1> NodeKind =
    if i >= n then
        best_k
    else let
        val st = doc_node_start_at(d, i)
    in
        if st > pos then
            best_k
        else let
            val en = doc_node_end_at(d, i)
            val covers = ilt(pos, en)
            val k = doc_node_kind_at(d, i)
            val new_k =
                if covers andalso is_specialized_block(k) then
                    k
                else
                    best_k
        in
            block_kind_at(d, n, pos, i + 1, new_k)
        end
    end

fn block_kind_from{n,t:nat}(d: !DocOf(n, t), n: int(n), pos: int, cur: int):<1> NodeKind = let
    prval () = doc_bounds(d)
in
    case+ node_ix(n, cur) of
    | @{found = false, at = _} => KNone
    | @{found = true, at = c} => block_kind_at(d, n, pos, c, KNone)
end

(* Whether the byte just before the end position `stop` is v (false when that
   position is not in the text). *)
fn byte_before_is{n,t:nat}{s:nat}(d: !DocOf(n, t), stop: int(s), v: int):<1> bool =
    case+ text_ix(doc_text_len(d), stop - 1) of
    | @{found = false, at = _} => false
    | @{found = true, at = p} => ieq(doc_byte_at(d, p), v)

fn line_target_width_kind(k: NodeKind, default_w: Nat):<1> Nat =
    if is_kind(k, KQuote) orelse is_kind(k, KCallout) then
        max(32, default_w - 24)
    else if is_kind(k, KCode) then
        max(32, default_w - 16)
    else
        default_w

typedef RowStyle = VisualRowStyle

(* False: the row table is full (VISUAL_ROW_MAX_COUNT) and the row was not stored. indent: the
   row's hanging indent (VisualRow.indent). *)
fn append_indented(
    rows: &VisualRows >> VisualRows,
    a: Sz,
    b: Sz,
    line: int,
    ordinal: Sz,
    width: RowWidth,
    rs: RowStyle,
    indent: RowPixels
):<1> bool =
    visual_rows_append(
        rows,
        @{
            start = a,
            finish = b,
            width = width,
            line = line,
            ordinal = ordinal,
            px = rs.px,
            height = rs.height,
            ascent = rs.ascent,
            top = rs.top,
            indent = indent
        }
    )

(* A row that starts at the column edge: a first row, or the one row of a line. *)
fn append_known(
    rows: &VisualRows >> VisualRows,
    a: Sz,
    b: Sz,
    line: int,
    ordinal: Sz,
    width: RowWidth,
    rs: RowStyle
):<1> bool = append_indented(rows, a, b, line, ordinal, width, rs, 0)

fn put_opt_layout(plans: !VisualPlans, count: int, opt: Option_vt(FontSpanLayout)):<1> void =
    case+ opt of
    | ~None_vt() => ()
    | ~Some_vt(layout) =>
        if ilt(count, VISUAL_ROW_PLAN_CACHE_ENTRIES) then
            visual_plans_put(plans, count, layout)
        else
            font_span_dispose(layout)

fn row_fit_measure{L,s,c,e:nat | s <= c; c <= e; e <= L; L < SZ_MAX}(
    f: !Font,
    analysis: !NativeTextAnalysis,
    t: !WrapTablesOf(L),
    s: int(s),
    candidate: int(c),
    e: int(e),
    target_w: int
):<1> ExactRow(L) = let
    val approx_w = span_extent_pixels(t, s, candidate)
    val on_break =
        if candidate >= e then
            true
        else
            flag_at(t, candidate) >= 3
in
    if on_break andalso ile(approx_w, target_w) then
        ExactRow(candidate, approx_w, None_vt())
    else
        exact_row(f, analysis, t, s, candidate, target_w)
end

(* A row always ends past its start, even when the measured end is not. *)
fn progress{L,s,r:nat | s < L; r <= L; L < SZ_MAX}(
    s: int(s),
    r: int(r),
    e: int(L)
):<> [x:nat | s + 1 <= x; x <= L] int(x) = if r > s then r else s + 1

(* The continuation rows of a wrapped line (ordinal >= 1): the width they wrap to and the hanging
   indent they start after (VisualRow.indent). A line that starts with blanks hangs its
   continuation rows under its first non-blank byte; any other line wraps them like its first row
   (indent 0). *)
typedef RowHang = @{
    width = int,
    indent = RowPixels
}

(* Blanks (spaces and tabs) at the start of a paragraph of L bytes held in b: positions i..j-1
   are blanks, j <= L. *)
fun blanks_from{c,L,i:nat | i <= L} .<L-i>. (
    b: !BufN(c),
    e: int(L),
    i: int(i)
):<> [j:nat | i <= j; j <= L] int(j) =
    if i >= e then
        i
    else if i >= bufn_len(b) then
        i
    else let
        val v = bufn_get(b, i)
    in
        if v = CHAR_SPACE then
            blanks_from(b, e, i + 1)
        else if v = CHAR_TAB then
            blanks_from(b, e, i + 1)
        else
            i
    end

fn leading_blanks{L:nat}(source: !Buf, e: int(L)):<> [j:nat | j <= L] int(j) = let
    val () = buf_index_borrow(source)
    val j = blanks_from(source, e, 0)
    val () = buf_unindex_borrow(source)
in
    j
end

(* The hang of a paragraph of L bytes whose first row wraps to `target`: its leading blanks as
   shaped (the prefix advance of the wrap tables, so tabs and spaces both measure as drawn). A
   hang of half the target or more is not taken (continuation rows of a few bytes would follow):
   the rows then wrap to the target from the column edge. *)
fn line_hang{L:nat | L < SZ_MAX}(
    t: !WrapTablesOf(L),
    e: int(L),
    source: !Buf,
    target: int
):<1> RowHang = let
    val none = @{width = target, indent = 0}: RowHang
    val lead = leading_blanks(source, e)
in
    if lead = 0 then
        none
    else let
        val indent = span_extent_pixels(t, 0, lead)
        val width = tab_ix(target)
    in
        if width <= 0 then
            none
        else if indent > 0 andalso indent < width - indent then
            @{width = width - indent, indent = indent}
        else
            none
    end
end

(* Rows of one paragraph of L bytes at base: s is the start of the next row, which wraps to
   row_w and starts row_indent after the column edge; every row after it takes the hang. A row
   always ends past s, so L - s shrinks, and the rows before it (ordinal) are at most s. False:
   the row table filled up (rows already stored stay). *)
fun line_rows{L,s:nat | s <= L; L < SZ_MAX}{o,a:nat | o <= s; a + L <= SZ_MAX} .<L-s>. (
    f: !Font,
    rows: &VisualRows >> VisualRows,
    analysis: !NativeTextAnalysis,
    t: !WrapTablesOf(L),
    base: int(a),
    s: int(s),
    e: int(L),
    line: int,
    ordinal: int(o),
    row_w: int,
    row_indent: RowPixels,
    hang: RowHang,
    rs: RowStyle
):<1> bool =
    if s >= e then
        true
    else let
        val+ VisualRows(text, map, lines, data, count, key, plans) = rows
        val next = boundary(t, s + 1, e)
        val candidate = fit(t, s, e, next, s, s, row_w)
        val+ ~ExactRow(endpos, width, opt_layout) =
            row_fit_measure(f, analysis, t, s, candidate, e, row_w)
        val () = put_opt_layout(plans, count, opt_layout)
        val next_s = progress(s, endpos, e)
        val stored =
            append_indented(rows, base + s, base + next_s, line, ordinal, width, rs, row_indent)
    in
        if stored then
            line_rows(
                f,
                rows,
                analysis,
                t,
                base,
                next_s,
                e,
                line,
                ordinal + 1,
                hang.width,
                hang.indent,
                hang,
                rs
            )
        else
            false
    end

(* The rows of a whole paragraph: the first one wraps to target at the column edge, the others
   take the paragraph's hang. *)
fn paragraph_rows{L:nat | L < SZ_MAX}{a:nat | a + L <= SZ_MAX}(
    f: !Font,
    rows: &VisualRows >> VisualRows,
    analysis: !NativeTextAnalysis,
    t: !WrapTablesOf(L),
    source: !Buf,
    e: int(L),
    line: int,
    a: int(a),
    target: int,
    rs: RowStyle
):<1> bool = let
    val hang = line_hang(t, e, source, target)
in
    line_rows(f, rows, analysis, t, a, 0, e, line, 0, target, 0, hang, rs)
end

fun mandatory_inside{L,i:nat | i <= L; L < SZ_MAX} .<L-i>. (
    t: !WrapTablesOf(L),
    e: int(L),
    i: int(i)
):<> bool =
    if i >= e then
        false
    else if flag_at(t, i) = 5 then
        true
    else
        mandatory_inside(t, e, i + 1)

fn has_mandatory{L:nat | L < SZ_MAX}(t: !WrapTablesOf(L), e: int(L)):<> bool =
    if e >= 1 then
        mandatory_inside(t, e, 1)
    else
        false

(* One row for the whole line, keeping the measured plan. *)
fn wrap_one_row(
    rows: &VisualRows >> _,
    layout: FontSpanLayout,
    line: int,
    a: Sz,
    b: Sz,
    rs: RowStyle
):<1> bool = let
    val width = span_pixels(layout)
    val+ VisualRows(t, m, l, data, count, key, plans) = rows
    val () = put_opt_layout(plans, count, Some_vt(layout))
in
    append_known(rows, a, b, line, 0, width, rs)
end

fn wrap_broken{L:nat | L < SZ_MAX}{a:nat | a + L <= SZ_MAX}(
    f: !Font,
    rows: &VisualRows >> _,
    analysis: !NativeTextAnalysis,
    layout: FontSpanLayout,
    t: !WrapTablesOf(L),
    source: !Buf,
    e: int(L),
    line: int,
    a: int(a),
    b: int(a + L),
    target: int,
    rs: RowStyle
):<1> bool = let
    val width = span_pixels(layout)
    val simple =
        if ile(width, target) then
            not(has_mandatory(t, e))
        else
            false
in
    if simple then
        wrap_one_row(rows, layout, line, a, b, rs)
    else let
        val () = font_span_dispose(layout)
    in
        paragraph_rows(f, rows, analysis, t, source, e, line, a, target, rs)
    end
end

(* The break tables refused the length (the line is longer than they address): the line
   stays one unwrapped row, its plan kept, and the event is logged. *)
fn wrap_single{a,b:nat | a <= b; b <= SZ_MAX}(
    f: !Font,
    rows: &VisualRows >> _,
    analysis: !NativeTextAnalysis,
    layout: FontSpanLayout,
    source: !Buf,
    line: int,
    a: int(a),
    b: int(b),
    target: int,
    rs: RowStyle
):<1> bool =
    case+ font_span_wrap_metrics(layout, b - a) of
    | ~WrapMetricsReady(e, t) => let
            val () = tables_bounded(t)
            val ok = wrap_broken(f, rows, analysis, layout, t, source, e, line, a, b, target, rs)
        in
            let
                val () = wrap_tables_free(t)
            in
                ok
            end
        end
    | ~WrapMetricsRefused() => let
            val () = font_report(f, ReportWrapKeptOneRow())
        in
            wrap_one_row(rows, layout, line, a, b, rs)
        end

(* No layout fallback: the break tables come from the source text. When they are refused
   the line is stored as one unwrapped row of width 0, like a rejected analysis. *)
fn wrap_text{a,b:nat | a <= b; b <= SZ_MAX}(
    f: !Font,
    rows: &VisualRows >> _,
    analysis: !NativeTextAnalysis,
    source: !Buf,
    line: int,
    a: int(a),
    b: int(b),
    target: int,
    rs: RowStyle
):<1> bool =
    case+ font_text_wrap_metrics(f, source, b - a) of
    | ~WrapMetricsReady(e, t) => let
            val () = tables_bounded(t)
            val ok = paragraph_rows(f, rows, analysis, t, source, e, line, a, target, rs)
        in
            let
                val () = wrap_tables_free(t)
            in
                ok
            end
        end
    | ~WrapMetricsRefused() => let
            val () = font_report(f, ReportWrapStoredUnwrapped())
        in
            append_known(rows, a, b, line, 0, 0, rs)
        end

fn wrap_analyzed{a,b:nat | a <= b; b <= SZ_MAX}(
    f: !Font,
    rows: &VisualRows >> _,
    analysis: NativeTextAnalysis,
    source: !Buf,
    line: int,
    a: int(a),
    b: int(b),
    target: int,
    rs: RowStyle
):<1> bool = let
    val bytes = native_text_analysis_memory_bytes(analysis)
    val ok =
        case+ font_text_line_plan(f, analysis, 0, b - a) of
        | ~FontSpanAccepted(layout) =>
            wrap_single(f, rows, analysis, layout, source, line, a, b, target, rs)
        | ~FontSpanRejected(error) => wrap_text(f, rows, analysis, source, line, a, b, target, rs)
    val+ VisualRows(t, m, l, data, count, key, plans) = rows
    val () = visual_paragraph_put(plans, line, VisualParagraph(analysis, a, b - a, bytes))
in
    ok
end

(* An extent of a heading row: the body's extent scaled as the size is, at least one pixel. The
   size at most doubles (rpx <= 2 * px), so the extent does too. *)
fn scaled_extent{v,p,x:nat | v <= ROW_LINE_PX_MAX; x <= ROW_PX_MAX; x <= 2 * p; p >= 1}(
    v: int(v),
    rpx: int(x),
    px: int(p)
):<> PxSumNat = let
    val [c:int] (pf | product) = arith_mul_bounded{ROW_LINE_PX_MAX,ROW_PX_MAX}(v, rpx)
    prval () = arith_mul_nat_bound{ROW_LINE_PX_MAX,ROW_PX_MAX}(pf)
    (* product = v * x <= v * 2p < (2v + 1) * p *)
    prval rest = mul_make{v,2 * p - x}()
    prval () = mul_nat_nat_nat(rest)
    prval doubled = mul_distribute(pf, rest)
    prval bound = mul_make{2 * v + 1,p}()
    prval half = mul_make{v,p}()
    prval twice = mul_distribute2(half, half)
    prval () = mul_isfun(mul_distribute(half, half), doubled)
    prval () = mul_isfun(mul_distribute2(twice, mul_make{1,p}()), bound)
    prval () = mul_elim(mul_make{1,p}())
    prval () = quotient_lt{c}{p}(bound)
    prval () = quotient_le{c,p}()
in
    max(1, product / px)
end

(* A heading's size: the body size times num / den (at most 2), at least 1 and at most
   ROW_PX_MAX. *)
fn heading_px{p:pos | p <= ROW_PX_MAX}{n,m:pos | n <= 2 * m; m <= 20}(
    px: int(p),
    num: int(n),
    den: int(m)
):<> [x:pos | x <= ROW_PX_MAX; x <= 2 * p] int(x) = let
    val [c:int] (pf | product) = arith_mul_bounded{ROW_PX_MAX,40}(px, num)
    prval () = arith_mul_nat_bound{ROW_PX_MAX,40}(pf)
    (* product = p * n <= p * 2m < (2p + 1) * m *)
    prval rest = mul_make{p,2 * m - n}()
    prval () = mul_nat_nat_nat(rest)
    prval doubled = mul_distribute(pf, rest)
    prval bound = mul_make{2 * p + 1,m}()
    prval half = mul_make{p,m}()
    prval twice = mul_distribute2(half, half)
    prval () = mul_isfun(mul_distribute(half, half), doubled)
    prval () = mul_isfun(mul_distribute2(twice, mul_make{1,m}()), bound)
    prval () = mul_elim(mul_make{1,m}())
    prval () = quotient_lt{c}{m}(bound)
    prval () = quotient_le{c,m}()
in
    max(1, min(96, product / den))
end

fn line_row_style{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    key: VisualKey,
    line: DocLine
):<1> RowStyle = let
    val prev = ilt(line, key.rawStart) orelse igt(line, key.rawFinish)
    val hk =
        if prev then
            doc_line_heading_kind(d, line)
        else
            KNone
    val @(snum, sden) = doc_heading_scale_of(hk)
    val px = key.px
in
    if prev andalso igt(snum, sden) then (
        if px >= 1 then let
            val rpx = heading_px(px, snum, sden)
        in
            @{
                px = rpx,
                height = scaled_extent(key.height, rpx, px),
                ascent = scaled_extent(key.ascent, rpx, px),
                top = doc_heading_line_top_pad(line, hk)
            }
        end else
        (* a size of 0 scales as one pixel *)
        @{
            px = 1,
            height = max(1, key.height),
            ascent = max(1, key.ascent),
            top = doc_heading_line_top_pad(line, hk)
        }
    ) else
        @{px = px, height = key.height, ascent = key.ascent, top = 0}
end

fn wrap_projected_line{a,b:nat | a <= b; b <= SZ_MAX}(
    f: !Font,
    rows: &VisualRows >> _,
    line: int,
    a: int(a),
    b: int(b),
    target_w: int,
    rs: RowStyle,
    scratch: &Buf >> _
):<1> bool = let
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val () = buf_clear(scratch)
    val () = buffer_append_range_of(scratch, text, a, b)
    val old_px = font_get_px(f)
    val () = font_set_px_val(f, rs.px)
    val stored =
        case+ font_text_paragraph_analysis(f, scratch, b - a) of
        | ~NativeAnalysisRejected(error) => append_known(rows, a, b, line, 0, 0, rs)
        | ~NativeAnalysisAccepted(analysis) =>
            wrap_analyzed(f, rows, analysis, scratch, line, a, b, target_w, rs)
    val () = font_set_px_of(f, old_px)
in
    stored
end

implement visual_wrap_line_input(d, rows, line, cur) = let
    val st = doc_line_start(d, line)
    val raw = (
        if line + 1 < doc_nlines(d) then
            doc_line_start(d, line + 1)
        else
            doc_text_len(d)
    ): [s:nat] int(s)
    (* A line feed, then a carriage return, before the end belongs to the line break. *)
    val en0 = (
        if raw <= st then
            raw
        else if byte_before_is(d, raw, CHAR_LF) then
            raw - 1
        else
            raw
    ): [s:nat] int(s)
    val en = (
        if en0 <= st then
            en0
        else if byte_before_is(d, en0, CHAR_CR) then
            en0 - 1
        else
            en0
    ): [s:nat] int(s)
    val @{found = ok_a, at = a0} = visual_rows_offset(rows, st)
    val @{found = ok_b, at = b0} = visual_rows_offset(rows, en)
    (* A source position outside the projection map is reported as mapped=false; a, b are then 0. *)
    val mapped = ok_a andalso ok_b
    val a = (if mapped then a0 else 0): Sz
    val b = (if mapped then b0 else 0): Sz
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val nn = doc_node_count(d)
    val () = cur := advance_wrap_cursor(d, nn, cur, st)
    val k = block_kind_from(d, nn, st, cur)
    val in_scope = ilt(st, key.sourceFinish) andalso igt(raw, key.sourceStart)
in
    @{
        line = line,
        a = a,
        b = max(a, b),
        target = line_target_width_kind(k, key.width),
        style = line_row_style(d, key, line),
        shaped = mapped andalso igt(b, a) andalso in_scope,
        mapped = mapped
    }
end

(* Appends the rows of one source line. RowsDeferred records a placeholder row
   instead of shaping (VISUAL_ROW_PENDING_WIDTH). Returns (1 for a placeholder, else 0, and
   whether every row was stored: false when the row table is full or the line lies outside the projection map). *)
typedef Placeholders = [x:nat | x <= 1] int(x)

fn line_target(input: VisualLineInput):<> int =
    if input.shaped then
        input.target
    else
        VISUAL_LINE_TARGET_NONE

(* Closes the line record and stores the wrap target the line is shaped for. *)
fn open_line(rows: !VisualRows, input: VisualLineInput):<1> void = let
    val () = visual_rows_close_line(rows, input.line)
in
    visual_rows_set_target(rows, input.line, line_target(input))
end

(* The rows of a line whose record is open: see `one`. *)
fn one_input(
    f: !Font,
    rows: &VisualRows >> VisualRows,
    input: VisualLineInput,
    scratch: &Buf >> _,
    fill: RowsFill
):<1> @(Placeholders, bool) =
    if not(input.mapped) then
        @(0, false)
    else if not(input.shaped) then
        @(0, append_known(rows, input.a, input.b, input.line, 0, 0, input.style))
    else
        case+ fill of
        | RowsDeferred() => let
                val stored = append_known(
                    rows,
                    input.a,
                    input.b,
                    input.line,
                    0,
                    VISUAL_ROW_PENDING_WIDTH,
                    input.style
                )
            in
                @((if stored then 1 else 0): Placeholders, stored)
            end
        | RowsExact() => let
                val () = font_count(f, CountWrapLines)
                val line = input.line
                val stored = wrap_projected_line(
                    f,
                    rows,
                    line,
                    input.a,
                    input.b,
                    input.target,
                    input.style,
                    scratch
                )
            in
                @(0, stored)
            end

fn one{nD1,tD1:nat}{l:nat | l < DOC_LINE_MAX}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    line: int(l),
    cur: &int >> _,
    scratch: &Buf >> _,
    fill: RowsFill
):<1> @(Placeholders, bool) = let
    val input = visual_wrap_line_input(d, rows, line, cur)
    val () = open_line(rows, input)
in
    one_input(f, rows, input, scratch, fill)
end

fn close_lines(rows: !VisualRows, line: int):<1> void = visual_rows_close_line(rows, line)

(* A splice rewrites every first-row word and the pending count; the wrap targets of the lines
   (visual_rows.sats) do not change within one build, so the new table starts as a copy: the
   old table's length is at most its capacity, and the new table was made that long (the reserve
   states it and never grows), so the copy is proven. *)
fn line_table_copy(old_lines: !Buf):<1> Buf = let
    val () = buf_index_borrow(old_lines)
    val length = bufn_len(old_lines)
    var lines = buf_make(length)
    val () = buf_zero(lines)
    val () = buf_extend(lines, length)
    val () = buf_index_var(lines)
    val () = bufn_reserve(lines, length)
    val () = bufn_copy(lines, 0, old_lines, 0, length)
    val () = buf_unindex_var(lines)
    val () = buf_unindex_borrow(old_lines)
in
    lines
end

(* No line shaped: first > last. *)
(* The first shaped line once `line` is shaped too: `line` itself when it is the first. *)
fn first_shaped{c,l:nat}{f:int | c == 0 || (0 <= f && f <= l)}(
    count: int(c),
    first: int(f),
    line: int(l)
):<> [r:nat | r <= l] int(r) = if count = 0 then line else first

fn no_lines():<> VisualWrappedOf(0, 0, ~1) = @{count = 0, first = 0, last = ~1}

(* No row could be stored (the row table is full, or a line lies outside the projection map): the
   lines left get no rows (their line records are closed on the current row count), and the event is
   reported. *)
fn rows_full(f: !Font):<1> void = font_report(f, ReportRowsFull())

(* Closes the line records nlines - left .. nlines. *)
fun close_rest{N,l:nat | l <= N} .<l>. (left: int(l), nlines: int(N), rows: !VisualRows):<1> void =
    if left = 0 then
        close_lines(rows, nlines)
    else let
        val () = close_lines(rows, nlines - left)
    in
        close_rest(left - 1, nlines, rows)
    end

(* The lines nlines - left .. nlines - 1 are left to fill; the pending placeholders are at most
   one per line visited. *)
fun lines{nD1,tD1:nat}{N,l:nat | l <= N; N <= DOC_LINE_MAX}{p:nat | p + l <= N} .<l>. (
    left: int(l),
    nlines: int(N),
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    cur: &int >> _,
    scratch: &Buf >> _,
    fill: RowsFill,
    pending: int(p)
):<1> [q:nat | q <= N] int(q) =
    if left = 0 then let
        val () = close_lines(rows, nlines)
    in
        pending
    end else let
        val p = one(f, d, rows, nlines - left, cur, scratch, fill)
    in
        if p.1 then
            lines(left - 1, nlines, f, r, d, rows, cur, scratch, fill, pending + p.0)
        else let
            val () = rows_full(f)
            val () = close_rest(left - 1, nlines, rows)
        in
            pending + p.0
        end
    end

fn fill{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    fill: RowsFill
):<1> void = let
    val () = font_count(f, CountWrapBuilds)
    var scratch = buf_make(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES)
    var cur: int = 0
    val nlines = doc_nlines(d)
    val pending = lines(nlines, nlines, f, r, d, rows, cur, scratch, fill, 0)
    val () = visual_rows_set_pending(rows, pending)
in
    buf_free(scratch)
end

implement visual_wrap_fill(f, r, d, rows) = fill(f, r, d, rows, RowsExact())

implement visual_wrap_build(f, r, d, rows, rows_fill) = fill(f, r, d, rows, rows_fill)

(* ---- carrying a previous build's rows across a rebuild (visual_wrap_carry) ---- *)
(* Old line j: its rows [first, first + count), projected span [a, b) and first row; found = false
   when the line is outside the old table, has no rows or still holds a placeholder. A found line
   has rows: found implies count > 0. *)
typedef OldLineOf(k:bool,f:int,c:int) = @{
    found = bool(k),
    first = int(f),
    count = int(c),
    a = Sz,
    b = Sz,
    head = VisualRow
}

typedef OldLine = [k:bool][f,c:nat | f + c <= VISUAL_ROW_MAX_S; ~k || c > 0] OldLineOf(k, f, c)

fn no_old_line():<> OldLine = let
    val row: VisualRow = @{
        start = 0,
        finish = 0,
        width = 0,
        line = 0,
        ordinal = 0,
        px = 0,
        height = 0,
        ascent = 0,
        top = 0,
        indent = 0
    }
in
    @{found = false, first = 0, count = 0, a = 0, b = 0, head = row}
end

(* The rows first .. next - 1 of an old line: a line is found when it has rows, both its first and
   its last row are stored and the first is not a placeholder. *)
fn old_span{p,q:nat | p <= VISUAL_ROW_MAX_S; q <= VISUAL_ROW_MAX_S}(
    old: !VisualRows,
    first: int(p),
    next: int(q)
):<1> OldLine =
    if next <= first then
        no_old_line()
    else let
        val @(ok_head, head) = visual_rows_at(old, first)
        val @(ok_tail, tail) = visual_rows_at(old, next - 1)
        val settled = ine(head.width, VISUAL_ROW_PENDING_WIDTH)
    in
        if ok_head andalso ok_tail andalso settled then
            @{
                found = true,
                first = first,
                count = next - first,
                a = head.start,
                b = tail.finish,
                head = head
            }
        else
            no_old_line()
    end

fn old_line{j:int}(old: !VisualRows, j: int(j)):<1> OldLine =
    if j < 0 then
        no_old_line()
    else if j >= visual_rows_lines(old) then
        no_old_line()
    else let
        val @{found = ok_first, at = first} = visual_rows_first(old, j)
        val @{found = ok_next, at = next} = visual_rows_first(old, j + 1)
    in
        if ok_first andalso ok_next then
            old_span(old, first, next)
        else
            no_old_line()
    end

fn same_style(row: VisualRow, style: VisualRowStyle):<1> bool =
    ieq(row.px, style.px)
        andalso ieq(row.height, style.height)
        andalso ieq(row.ascent, style.ascent)
        andalso ieq(row.top, style.top)

(* Every input of the shaping is equal: wrap target, style and the projected bytes. Equal
   implies found. *)
fn same_input{k:bool}{f,c:int}(
    old: !VisualRows,
    rows: !VisualRows,
    j: int,
    o: OldLineOf(k, f, c),
    input: VisualLineInput
):<1> [e:bool | ~e || k] bool(e) = let
    val @{found = stored, value = target} = visual_rows_target(old, j)
    val length = input.b - input.a
    val+ VisualRows(old_text, old_map, old_lines, old_data, old_n, old_key, old_plans) = old
    val+ VisualRows(text, map, lines, data, n, key, plans) = rows
in
    if not(o.found) then
        false
    else if stored
        andalso ieq(target, line_target(input))
        andalso same_style(o.head, input.style)
        andalso ieq(o.b - o.a, length)
        andalso buf_range_eq(old_text, o.a, text, input.a, length)
    then
        true
    else
        false
end

(* equal implies the old line was found, so it has rows. *)
typedef LineMatch = [e,k:bool][f,c:nat | f + c <= VISUAL_ROW_MAX_S; ~e || k; ~k || c > 0] @{
    equal = bool(e),
    line = int,
    old = OldLineOf(k, f, c)
}

(* A difference of two sizes: of two positions, or of two line counts. *)
typedef SizeShift = [v:int | ~SZ_MAX <= v; v <= SZ_MAX] int(v)

(* The old line at the same index or, past inserted or removed lines, `shift` lines on. Equality
   of the inputs decides; the position only proposes a candidate. *)
fn matched(
    old: !VisualRows,
    rows: !VisualRows,
    input: VisualLineInput,
    shift: SizeShift
):<1> LineMatch = let
    val near = old_line(old, input.line)
    val far = input.line + shift
in
    if same_input(old, rows, input.line, near, input) then
        @{equal = true, line = input.line, old = near}
    else if ieq(shift, 0) then
        @{equal = false, line = input.line, old = near}
    else let
        val moved = old_line(old, far)
    in
        if same_input(old, rows, far, moved, input) then
            @{equal = true, line = far, old = moved}
        else
            @{equal = false, line = input.line, old = near}
    end
end

(* The position delta further, or ~1 when that is no position. *)
fn moved_to(p: Sz, delta: SizeShift):<> [k:int | ~1 <= k; k <= SZ_MAX] int(k) = let
    val q = p + delta
in
    if q < 0 then
        ~1
    else if q <= SZ_MAX_VALUE then
        q
    else
        ~1
end

(* False: the row table is full, or the moved row lies outside the positions. *)
fn append_moved(
    rows: &VisualRows >> VisualRows,
    row: VisualRow,
    delta: SizeShift,
    line: int
):<1> bool = let
    val start = moved_to(row.start, delta)
    val finish = moved_to(row.finish, delta)
in
    if start < 0 then
        false
    else if finish < 0 then
        false
    else
        visual_rows_append(
            rows,
            @{
                start = start,
                finish = finish,
                width = row.width,
                line = line,
                ordinal = row.ordinal,
                px = row.px,
                height = row.height,
                ascent = row.ascent,
                top = row.top,
                indent = row.indent
            }
        )
end

(* False: a row could not be stored (append_moved). *)
fun carry_rows{n,i:nat | i + n <= VISUAL_ROW_MAX_S} .<n>. (
    left: int(n),
    old: !VisualRows,
    rows: &VisualRows >> VisualRows,
    r: int(i),
    delta: SizeShift,
    line: int
):<1> bool =
    if left = 0 then
        true
    else let
        val @(ok, row) = visual_rows_at(old, r)
    in
        if ok andalso append_moved(rows, row, delta, line) then
            carry_rows(left - 1, old, rows, r + 1, delta, line)
        else
            false
    end

(* A paragraph analysis whose base (the projected line start) is moved by delta; one moved outside
   the positions is dropped, and its line is analysed again when it is needed. *)
fn paragraph_moved(p: VisualParagraph, delta: SizeShift):<1> Option_vt(VisualParagraph) = let
    val+ ~VisualParagraph(analysis, base, length, bytes) = p
    val at = moved_to(base, delta)
in
    if at >= 0 then
        Some_vt(VisualParagraph(analysis, at, length, bytes))
    else let
        val () = visual_paragraph_dispose(VisualParagraph(analysis, base, length, bytes))
    in
        None_vt()
    end
end

(* The paragraph analysis moves with its line. *)
fn carry_paragraph(
    old: !VisualRows,
    rows: !VisualRows,
    j: int,
    line: int,
    delta: SizeShift
):<1> void = let
    val+ VisualRows(old_text, old_map, old_lines, old_data, old_n, old_key, old_plans) = old
    val+ VisualRows(text, map, lines, data, n, key, plans) = rows
in
    case+ visual_paragraph_take(old_plans, j) of
    | ~None_vt() => ()
    | ~Some_vt(p) =>
        case+ paragraph_moved(p, delta) of
        | ~None_vt() => ()
        | ~Some_vt(moved) => visual_paragraph_put(plans, line, moved)
end

(* A plan names its row by index: it moves with the row from index r of `from` to index `to`. *)
fun move_plans{n,i,k:nat | i + n <= VISUAL_ROW_MAX_S; k + n <= VISUAL_ROW_MAX_S} .<n>. (
    left: int(n),
    from: !VisualPlans,
    r: int(i),
    into: !VisualPlans,
    to: int(k)
):<1> void =
    if left = 0 then
        ()
    else let
        val () =
            case+ visual_plans_take(from, r) of
            | ~None_vt() => ()
            | ~Some_vt(layout) => visual_plans_put(into, to, layout)
    in
        move_plans(left - 1, from, r + 1, into, to + 1)
    end

fn carry_shaped(
    old: !VisualRows,
    rows: &VisualRows >> VisualRows,
    input: VisualLineInput,
    m: LineMatch
):<1> @(Placeholders, bool) =
    if m.equal then let
        val delta = input.a - m.old.a
        val stored = carry_rows(m.old.count, old, rows, m.old.first, delta, input.line)
        val () = carry_paragraph(old, rows, m.line, input.line, delta)
    in
        @(0, stored)
    end else let
        val pending = VISUAL_ROW_PENDING_WIDTH
        val stored = append_known(rows, input.a, input.b, input.line, 0, pending, input.style)
    in
        @((if stored then 1 else 0): Placeholders, stored)
    end

fn row_total(rows: !VisualRows):<> RowCount = let
    val+ VisualRows(text, map, lines, data, n, key, plans) = rows
in
    n
end

(* A line whose inputs are equal holds the same rows: when it got as many rows as before, the
   plan of each old row moves to the row at the same ordinal (any other line keeps none). *)
fn carry_line_plans(
    old: !VisualRows,
    rows: !VisualRows,
    m: LineMatch,
    first: RowCount
):<1> void = let
    val+ VisualRows(old_text, old_map, old_lines, old_data, old_n, old_key, old_plans) = old
    val+ VisualRows(text, map, lines, data, n, key, plans) = rows
in
    if not(m.equal) then
        ()
    else if n - first = m.old.count then
        move_plans(m.old.count, old_plans, m.old.first, plans, first)
    else
        ()
end

fn carry_line{nD1,tD1:nat}{l:nat | l < DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    old: !VisualRows,
    line: int(l),
    shift: SizeShift,
    cur: &int >> _
):<1> @(Placeholders, bool) = let
    val input = visual_wrap_line_input(d, rows, line, cur)
    val first = row_total(rows)
    val () = open_line(rows, input)
    val m = matched(old, rows, input, shift)
    val r = (
        if not(input.mapped) then
            @(0, false)
        else if not(input.shaped) then
            @(0, append_known(rows, input.a, input.b, line, 0, 0, input.style))
        else
            carry_shaped(old, rows, input, m)
    ): @(Placeholders, bool)
    val () =
        if r.1 then
            carry_line_plans(old, rows, m, first)
        else
            ()
in
    r
end

(* The lines nlines - left .. nlines - 1 are left to carry; the pending placeholders are at most
   one per line visited. *)
fun carry_lines{nD1,tD1:nat}{N,l:nat | l <= N; N <= DOC_LINE_MAX}{p:nat | p + l <= N} .<l>. (
    left: int(l),
    nlines: int(N),
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    old: !VisualRows,
    shift: SizeShift,
    cur: &int >> _,
    pending: int(p)
):<1> [q:nat | q <= N] int(q) =
    if left = 0 then let
        val () = close_lines(rows, nlines)
    in
        pending
    end else let
        val c = carry_line(d, rows, old, nlines - left, shift, cur)
        val next = pending + c.0
    in
        if c.1 then
            carry_lines(left - 1, nlines, f, d, rows, old, shift, cur, next)
        else let
            val () = rows_full(f)
            val () = close_rest(left - 1, nlines, rows)
        in
            next
        end
    end

implement visual_wrap_carry(f, d, rows, old) = let
    val () = font_count(f, CountWrapBuilds)
    var cur: int = 0
    val nlines = doc_nlines(d)
    val shift = visual_rows_lines(old) - nlines
    val pending = carry_lines(nlines, nlines, f, d, rows, old, shift, cur, 0)
in
    visual_rows_set_pending(rows, pending)
end

(* Splicing: rows of lines that stay as they are are block-copied from the old
   storage, chosen pending lines are shaped in place. Row indices after a shaped
   line shift, so the plans of copied rows move with them to their new index
   (visual_plans_detach) and the shaped lines get the plans of their new rows. *)
(* Line `line` spans rows [first, next): the two words are one record, proven against the
   reserve (a document line is below DOC_LINE_MAX). *)
fn line_pair_in{c,k:nat | k < DOC_LINE_MAX}(
    lines: &BufN(c) >> BufN(c2),
    k: int(k)
):<1> #[c2:nat] @(I32, I32) = let
    val () = bufn_reserve(lines, 4 * k + 8)
in
    @(bufn_get32(lines, k), bufn_get32(lines, k + 1))
end

fn line_pair{k:nat | k < DOC_LINE_MAX}(lines: &Buf >> _, k: int(k)):<1> @(I32, I32) = let
    val () = buf_index_var(lines)
    val r = line_pair_in(lines, k)
    val () = buf_unindex_var(lines)
in
    r
end

(* The rows first .. first + count - 1 of a row table, as two stored words name them: count = ~1
   when the words are no such range (no writer stores them so). *)
typedef RowRange = [f:nat][c:int | ~1 <= c; f + c <= VISUAL_ROW_MAX_S] @{
    first = int(f),
    count = int(c)
}

fn no_range():<> RowRange = @{first = 0, count = ~1}

fn row_range{f,c:int}(first: int(f), count: int(c)):<> RowRange =
    if first < 0 then
        no_range()
    else if count < 0 then
        no_range()
    else if first > VISUAL_ROW_MAX_COUNT then
        no_range()
    else if count > VISUAL_ROW_MAX_COUNT - first then
        no_range()
    else
        @{first = first, count = count}

(* The same from the first row and the row after the last. *)
fn row_range_to(first: I32, next: I32):<> RowRange =
    if first < 0 then
        no_range()
    else if next < first then
        no_range()
    else
        row_range(first, next - first)

(* The records first .. first + count - 1 of source (inside its capacity), copied behind the n
   records of data, which is grown to hold them. *)
fn records_append
    {c,n,k:nat | 40 * n <= c; c <= SZ_MAX; n + k <= VISUAL_ROW_MAX_S}
    {s,f:nat | 40 * (f + k) <= s; s <= SZ_MAX}
(
    data: &BufN(c) >> BufN(c2),
    n: int(n),
    source: !BufN(s),
    first: int(f),
    count: int(k)
):<1> #[c2:nat | 40 * (n + k) <= c2; c2 <= SZ_MAX] void = let
    val () = bufn_reserve(data, 40 * (n + count))
in
    bufn_copy(data, 40 * n, source, 40 * first, 40 * count)
end

(* Line `line` takes its old rows and their plans. False: they do not fit the table, or the
   stored words name rows past the old table's n rows (no writer stores them so: a line word is
   the row count when the line was closed). *)
fn copy_line{k:nat | k < DOC_LINE_MAX}{s,o:nat | 40 * o <= s; s <= SZ_MAX}(
    rows: &VisualRows >> VisualRows,
    old_lines: &Buf >> _,
    old_data: !BufN(s),
    old_n: int(o),
    old_slots: !VisualPlans,
    line: int(k)
):<1> bool = let
    val pair = line_pair(old_lines, line)
    val span = row_range_to(pair.0, pair.1)
    val () = visual_rows_close_line(rows, line)
    val+ @VisualRows(t, m, l, data, n, k, plans) = rows
    val at = n
in
    if span.count < 0 then let
        prval () = fold@(rows)
    in
        false
    end else if span.first + span.count > old_n then let
        prval () = fold@(rows)
    in
        false
    end else if span.count > VISUAL_ROW_MAX_COUNT - at then let
        prval () = fold@(rows)
    in
        false
    end else let
        val () = records_append(data, at, old_data, span.first, span.count)
        val () = move_plans(span.count, old_slots, span.first, plans, at)
        val () = n := at + span.count
        prval () = fold@(rows)
    in
        true
    end
end

(* The first line is always shaped; the next ones while fewer than the budget were shaped. *)
fn within_budget(budget: WrapBudget, wrapped: int):<1> bool =
    ieq(wrapped, 0) orelse ilt(wrapped, budget)

(* Whether the old rows hold a placeholder for the line; a line outside the old tables is
   reported and not chosen (it is copied, never shaped). *)
fn old_line_pending{s,o:nat | 40 * o <= s; s <= SZ_MAX}(
    f: !Font,
    old_lines: &Buf >> _,
    old_data: !BufN(s),
    old_n: int(o),
    line: int
):<1> bool =
    case+ visual_lines_pending(old_lines, old_data, old_n, line) of
    | LinePending() => true
    | LineSettled() => false
    | LineOutsideTable() => let
            val () = font_report(f, ReportLineOutsideTable(line))
        in
            false
        end

(* A chosen line is shaped in place (false: the row table filled up). *)
fn shape_line{nD1,tD1:nat}{l:nat | l < DOC_LINE_MAX}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    line: int(l),
    cur: &int >> _,
    scratch: &Buf >> _
):<1> bool = let
    val p = one(f, d, rows, line, cur, scratch, RowsExact())
    (* p.0 counts placeholder rows, which an exact shaping never leaves *)
    val () = seen_int(p.0)
in
    p.1
end

(* The lines nlines - left .. nlines - 1 are left; `count` lines were shaped so far (at most the
   lines visited), the first and the last of them `first` and `last`. full: the row table filled
   up; the lines left are copied, never shaped. *)
fun splice
    {nD1,tD1:nat}
    {N,l,c:nat | l <= N; c + l <= N; N <= DOC_LINE_MAX}
    {s,o:nat | 40 * o <= s; s <= SZ_MAX}
    {f,e:int | c == 0 || (0 <= f && f <= e && e < N - l)}
    .<l>.
(
    left: int(l),
    nlines: int(N),
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    old_lines: &Buf >> _,
    old_data: !BufN(s),
    old_slots: !VisualPlans,
    old_n: int(o),
    range: VisualLineRange,
    budget: WrapBudget,
    cur: &int >> _,
    scratch: &Buf >> _,
    count: int(c),
    first: int(f),
    last: int(e),
    full: bool
):<1> VisualWrapped =
    if left = 0 then let
        val () = close_lines(rows, nlines)
    in
        @{count = count, first = first, last = last}
    end else let
        val line = nlines - left
        val chosen =
            not(full)
                andalso ige(line, range.first)
                andalso ile(line, range.last)
                andalso old_line_pending(f, old_lines, old_data, old_n, line)
                andalso within_budget(budget, count)
        val stored: bool =
            if chosen then
                shape_line(f, d, rows, line, cur, scratch)
            else
                copy_line(rows, old_lines, old_data, old_n, old_slots, line)
        val () = if stored then () else rows_full(f)
        val full_next = if stored then full else true
    in
        if chosen then
            splice(
                left - 1,
                nlines,
                f,
                r,
                d,
                rows,
                old_lines,
                old_data,
                old_slots,
                old_n,
                range,
                budget,
                cur,
                scratch,
                count + 1,
                first_shaped(count, first, line),
                line,
                full_next
            )
        else
            splice(
                left - 1,
                nlines,
                f,
                r,
                d,
                rows,
                old_lines,
                old_data,
                old_slots,
                old_n,
                range,
                budget,
                cur,
                scratch,
                count,
                first,
                last,
                full_next
            )
    end

(* A line outside the tables stops the scan: it reports the event and answers "no pending line". *)
fun has_pending_in{n,l:nat | l + n <= DOC_LINE_MAX} .<n>. (
    f: !Font,
    left: int(n),
    rows: !VisualRows,
    line: int(l)
):<1> bool =
    if left = 0 then
        false
    else
        case+ visual_rows_line_pending(rows, line) of
        | LinePending() => true
        | LineSettled() => has_pending_in(f, left - 1, rows, line + 1)
        | LineOutsideTable() => let
                val () = font_report(f, ReportLineOutsideTable(line))
            in
                false
            end

(* The lesser of two lines. *)
fn line_min{a,b:int}(a: int(a), b: int(b)):<> [m:int | m <= a; m <= b] int(m) =
    if a < b then a else b

(* The range's last line is parsed once: a negative one leaves the range empty. *)
(* The table is rebuilt only when a line of the range is pending (has_pending_in); the first such
   line is then always chosen (full is false and within_budget passes at count 0, even when its
   shaping does not fit the table), so a rebuild returns count > 0 and the caller marks it. *)
implement visual_wrap_lines(f, r, d, rows, range, budget) = let
    val nlines = doc_nlines(d)
    val first = range.first
    val last = line_min(nlines - 1, tab_ix(range.last))
    val nothing = no_lines()
in
    if ile(visual_rows_pending(rows), 0) then
        nothing
    else if first > last then
        nothing
    else if not(has_pending_in(f, last - first + 1, rows, first)) then
        nothing
    else let
        val before = visual_rows_pending(rows)
        val+ ~VisualRows(t, m, old_lines0, old_data, n, k, plans0) = rows
        var old_lines: Buf = old_lines0
        var plans: VisualPlans = plans0
        val old_slots = visual_plans_detach(plans)
        var fresh_lines = line_table_copy(old_lines)
        var target = VisualRows(
            t,
            m,
            fresh_lines,
            buf_index_open(buf_make(max(
                VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES,
                bufn_capacity(old_data)
            ))),
            0,
            k,
            plans
        )
        var scratch = buf_make(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES)
        var cur: int = 0
        val bounded: VisualLineRange = @{first = first, last = last}
        val wrapped = splice(
            nlines,
            nlines,
            f,
            r,
            d,
            target,
            old_lines,
            old_data,
            old_slots,
            n,
            bounded,
            budget,
            cur,
            scratch,
            0,
            nothing.first,
            nothing.last,
            false
        )
        val () = visual_rows_set_pending(target, before - wrapped.count)
        val () = visual_plans_dispose(old_slots)
        val () = buf_free(scratch)
        val () = buf_free(old_lines)
        val () = bufn_free(old_data)
        val () = rows := target
    in
        wrapped
    end
end

(* ---- shaping away from the document (workers) ---- *)
fn segment_key(width: PxNat):<> VisualKey =
    @{
        version = 0,
        width = width,
        px = 0,
        height = 0,
        ascent = 0,
        primary = ~1,
        fallback = ~1,
        symbol = ~1,
        emoji = ~1,
        primaryGeneration = 0,
        fallbackGeneration = 0,
        symbolGeneration = 0,
        emojiGeneration = 0,
        projection = VisualSource(),
        sourceStart = 0,
        sourceFinish = 0,
        rawStart = ~1,
        rawFinish = ~2,
        build = 0
    }

(* The row records of the table, appended to out: the data table holds them by its type. *)
fn records_out(out: &Buf >> _, rows: !VisualRows):<1> void = let
    val+ VisualRows(t, m, l, data, count, key, plans) = rows
in
    buf_append_range(out, data, 0, 40 * count)
end

(* A row table of one line, holding a copy of the text and no rows yet; width is the column the
   rows will be placed in, slots how many row plans are kept. The text's length is at most its
   capacity, so the copy is proven. *)
fn segment_rows{s:nat | s <= VISUAL_ROW_PLAN_SLOTS}(
    text: !Buf,
    width: PxNat,
    slots: int(s)
):<1> VisualRows = let
    val () = buf_index_borrow(text)
    val length = bufn_len(text)
    var copy = buf_make(max(1, length))
    val () = buf_append_range(copy, text, 0, length)
    val () = buf_unindex_borrow(text)
    var lines = buf_make(3 * WORD32_BYTES)
    val () = buf_zero(lines)
    val () = buf_extend(lines, 12)
in
    VisualRows(
        copy,
        buf_make(WORD32_BYTES),
        lines,
        buf_index_open(buf_make(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES)),
        0,
        segment_key(width),
        visual_plans_make(slots, 1)
    )
end

(* Wraps the text of a segment_rows table; false when the row table filled up. *)
fn segment_wrap(
    f: !Font,
    rows: &VisualRows >> _,
    length: Sz,
    target: int,
    style: VisualRowStyle
):<1> bool = let
    var scratch = buf_make(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES)
    val () = font_count(f, CountWrapLines)
    val shaped = wrap_projected_line(f, rows, 0, 0, length, target, style, scratch)
    val () = buf_free(scratch)
in
    shaped
end

implement visual_wrap_segment(f, text, target, style, out, complete) = let
    var rows: VisualRows = segment_rows(text, 0, 0)
    val shaped = segment_wrap(f, rows, buf_len(text), target, style)
    val () = complete := shaped
    val () = if shaped then records_out(out, rows) else ()
    val+ VisualRows(t, m, l, data, count, key, plans) = rows
    val paragraph = visual_paragraph_take(plans, 0)
    val () = visual_rows_dispose(rows)
in
    paragraph
end

(* Row plans a text's table keeps: a box shows a handful of rows. *)
macdef TEXT_ROW_PLANS = 8

implement visual_text_rows(f, text, width) = let
    val length = buf_len(text)
    var rows: VisualRows = segment_rows(text, width, TEXT_ROW_PLANS)
    val style: VisualRowStyle = @{
        px = font_get_px(f),
        height = font_line_h(f),
        ascent = font_asc(f),
        top = 0
    }
    (* false only for a table of VISUAL_ROW_MAX_COUNT rows: the rows it holds are the result *)
    val _ =
        if length > 0 then
            segment_wrap(f, rows, length, width, style)
        else
            true
in
    rows
end

macdef SHAPED_LINE_WORDS = 2
macdef SHAPED_LINE_FIRST = 0
macdef SHAPED_LINE_COUNT = 1
(* Room for 16 result lines before the order grows. *)
macdef SHAPED_ORDER_INITIAL_BYTES = 64

(* Line l owns words 2l and 2l + 1; the caller states 8 * (l + n) <= c once. *)
fun shaped_clear{c,n,l:nat | 8 * (l + n) <= c; c <= SZ_MAX} .<n>. (
    left: int(n),
    index: !BufN(c),
    line: int(l)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = bufn_set32(index, SHAPED_LINE_WORDS * line + SHAPED_LINE_COUNT, ~1)
    in
        shaped_clear(left - 1, index, line + 1)
    end

(* Two words per line, at least one word. A document has at most DOC_LINE_MAX lines, so the
   index of 8 * DOC_LINE_MAX bytes fits an int. *)
fn index_bytes{n:nat | n <= DOC_LINE_MAX}(n: int(n)):<> [b:nat | 8 * n <= b] int(b) =
    if n > 0 then 8 * n else 4

implement visual_shaped_make(lines) = let
    val bytes = index_bytes(lines)
    var index = buf_make(bytes)
    val () = buf_extend(index, bytes)
    val () = buf_index_var(index)
    val () = bufn_reserve(index, bytes)
    val () = shaped_clear(lines, index, 0)
    val () = buf_unindex_var(index)
in
    VisualShaped(
        buf_make(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES),
        index,
        visual_paragraphs_make(lines),
        0,
        buf_make(SHAPED_ORDER_INITIAL_BYTES)
    )
end

implement visual_shaped_dispose(shaped) = let
    val+ ~VisualShaped(rows, index, paragraphs, count, order) = shaped
    val () = buf_free(rows)
    val () = buf_free(index)
    val () = buf_free(order)
in
    visual_paragraphs_dispose(paragraphs)
end

implement visual_shaped_count(shaped) = let
    val+ VisualShaped(rows, index, paragraphs, count, order) = shaped
in
    count
end

(* A row word relative to the line, moved to the line's start a. A word that is no position (no
   row is written with one) is reported and stays: the row is then rejected when it is read. *)
fn lifted(f: !Font, v: I32, a: Sz):<1> int =
    if v < 0 then let
        val () = font_report(f, ReportBrokenRow(v))
    in
        v
    end else if v <= SZ_MAX_VALUE then
        v + a
    else
        v

(* Row r owns words 10r .. 10r + 9 (VISUAL_ROW_WORDS = 10, 40 bytes); the caller proved 40 * (r + left) <= c once for the span. *)
fun shift_rows{c,n,r:nat | 40 * (r + n) <= c; c <= SZ_MAX} .<n>. (
    left: int(n),
    f: !Font,
    out: !BufN(c),
    row: int(r),
    a: Sz,
    line: int
):<1> void =
    if left = 0 then
        ()
    else let
        val start = 10 * row + VISUAL_ROW_START
        val finish = 10 * row + VISUAL_ROW_FINISH
        val () = bufn_set32(out, start, lifted(f, bufn_get32(out, start), a))
        val () = bufn_set32(out, finish, lifted(f, bufn_get32(out, finish), a))
        val () = bufn_set32(out, 10 * row + VISUAL_ROW_LINE, line)
    in
        shift_rows(left - 1, f, out, row + 1, a, line)
    end

(* The span r .. r + n - 1 of the table just appended: the reserve states that it is held. *)
fn shift_rows_at{r,n:nat | 40 * (r + n) <= SZ_MAX + SZ_MAX}(
    f: !Font,
    out: &Buf >> _,
    r: int(r),
    n: int(n),
    a: Sz,
    line: int
):<1> void = let
    val () = buf_index_var(out)
    val () = bufn_reserve(out, 40 * (r + n))
    val () = shift_rows(n, f, out, r, a, line)
in
    buf_unindex_var(out)
end

(* Line record (first, count) of line l: words 2l and 2l + 1; the reserve states its end once. *)
fn shaped_note_in{c,l:nat | l < DOC_LINE_MAX}(
    index: &BufN(c) >> BufN(c2),
    line: int(l),
    first: int,
    count: int
):<1> #[c2:nat] void = let
    val () = bufn_reserve(index, 8 * line + 8)
    val () = bufn_set32(index, SHAPED_LINE_WORDS * line + SHAPED_LINE_FIRST, first)
in
    bufn_set32(index, SHAPED_LINE_WORDS * line + SHAPED_LINE_COUNT, count)
end

fn shaped_note{l:nat | l < DOC_LINE_MAX}(
    index: &Buf >> _,
    line: int(l),
    first: int,
    count: int
):<1> void = let
    val () = buf_index_var(index)
    val () = shaped_note_in(index, line, first, count)
in
    buf_unindex_var(index)
end

(* Line l of a document (l < DOC_LINE_MAX): its record's end 8l + 8 fits. *)
fn shaped_line_in{c,l:nat | l < DOC_LINE_MAX}(
    index: &BufN(c) >> BufN(c2),
    line: int(l)
):<1> #[c2:nat] @(I32, I32) = let
    val () = bufn_reserve(index, 8 * line + 8)
in
    @(
        bufn_get32(index, SHAPED_LINE_WORDS * line + SHAPED_LINE_FIRST),
        bufn_get32(index, SHAPED_LINE_WORDS * line + SHAPED_LINE_COUNT)
    )
end

fn shaped_line{l:nat | l < DOC_LINE_MAX}(shaped: !VisualShaped, line: int(l)):<1> @(I32, I32) = let
    val+ @VisualShaped(rows, index, paragraphs, count, order) = shaped
    val () = buf_index_var(index)
    val r = shaped_line_in(index, line)
    val () = buf_unindex_var(index)
    prval () = fold@(shaped)
in
    r
end

fn shaped_paragraph(
    paragraphs: !VisualParagraphs,
    line: int,
    a: Sz,
    paragraph: Option_vt(VisualParagraph)
):<1> void =
    case+ paragraph of
    | ~None_vt() => ()
    | ~Some_vt(p) =>
        case+ paragraph_moved(p, a) of
        | ~None_vt() => ()
        | ~Some_vt(moved) => visual_paragraphs_put(paragraphs, line, moved)

fn paragraph_drop(paragraph: Option_vt(VisualParagraph)):<1> void =
    case+ paragraph of
    | ~None_vt() => ()
    | ~Some_vt(p) => visual_paragraph_dispose(p)

(* The n-th line added with rows is word n of the order. The order holds n words (4 * n <= SZ_MAX),
   so its new length fits an int; the reserve that holds it states 4 * n + 4 <= SZ_MAX for the
   caller. *)
fn shaped_order_put{n:nat | 4 * n <= SZ_MAX}(
    order: &Buf >> _,
    n: int(n),
    line: int
):<1> [4 * n + 4 <= SZ_MAX] void = let
    val length = 4 * n + 4
    val () = buf_index_var(order)
    val () = bufn_reserve(order, length)
    val () = bufn_set32(order, n, line)
    val () = bufn_set_len(order, length)
in
    buf_unindex_var(order)
end

(* The rows of a range of source, behind the rows recorded so far. False: source does not hold the
   range, nothing is recorded. *)
fn shaped_add_rows{l:nat | l < DOC_LINE_MAX}{f,c:nat | f + c <= VISUAL_ROW_MAX_S}(
    ft: !Font,
    shaped: &VisualShaped >> _,
    line: int(l),
    a: Sz,
    source: !Buf,
    first: int(f),
    count: int(c)
):<1> bool = let
    val () = buf_index_borrow(source)
in
    if 40 * (first + count) <= bufn_len(source) then let
        val+ @VisualShaped(rows, index, paragraphs, lines, order) = shaped
        val start = buf_len(rows) / (VISUAL_ROW_WORDS * WORD32_BYTES)
        val () = buf_append_range(rows, source, 40 * first, 40 * count)
        val () = buf_unindex_borrow(source)
        val () = shift_rows_at(ft, rows, start, count, a, line)
        val () = shaped_note(index, line, start, count)
        val () = shaped_order_put(order, lines, line)
        val () = lines := lines + 1
        prval () = fold@(shaped)
    in
        true
    end else let
        val () = buf_unindex_borrow(source)
    in
        false
    end
end

fn shaped_put_paragraph(
    shaped: &VisualShaped >> _,
    line: int,
    a: Sz,
    paragraph: Option_vt(VisualParagraph)
):<1> void = let
    val+ @VisualShaped(rows, index, paragraphs, lines, order) = shaped
    val () = shaped_paragraph(paragraphs, line, a, paragraph)
    prval () = fold@(shaped)
in
    ()
end

(* A result that names no line or no position, or rows its table does not hold, is rejected visibly:
   the line keeps no result. *)
fn shaped_reject(
    f: !Font,
    reason: string,
    line: int,
    paragraph: Option_vt(VisualParagraph)
):<1> void = let
    val () = font_report(f, ReportShapedRefused(reason, line))
in
    paragraph_drop(paragraph)
end

(* count < 0: the worker's row table filled up, so the line has no result (it stays pending). The
   words of a result are parsed here, once. *)
implement visual_shaped_add(f, shaped, line, a, source, first, count, paragraph) = let
    val span = row_range(first, tab_ix(count))
in
    if ilt(count, 0) then
        paragraph_drop(paragraph)
    else if line < 0 then
        shaped_reject(f, "negative_line", line, paragraph)
    else if line >= VISUAL_LINE_COUNT_BOUND - 1 then
        shaped_reject(f, "beyond_lines", line, paragraph)
    else if a < 0 then
        shaped_reject(f, "negative_position", line, paragraph)
    else if a > SZ_MAX_VALUE then
        shaped_reject(f, "beyond_text", line, paragraph)
    else if span.count < 0 then
        shaped_reject(f, "no_row_range", line, paragraph)
    else if shaped_add_rows(f, shaped, line, a, source, span.first, span.count) then
        shaped_put_paragraph(shaped, line, a, paragraph)
    else
        shaped_reject(f, "rows_outside_result", line, paragraph)
end

(* A document line (a natural number) has a record when its two words lie inside the index. *)
fn shaped_in_range{l:nat | l < DOC_LINE_MAX}(shaped: !VisualShaped, line: int(l)):<> bool = let
    val+ VisualShaped(rows, index, paragraphs, count, order) = shaped
in
    SHAPED_LINE_WORDS * line < buf_len(index) / WORD32_BYTES
end

fn shaped_has{l:nat | l < DOC_LINE_MAX}(shaped: !VisualShaped, line: int(l)):<1> bool =
    if shaped_in_range(shaped, line) then let
        val pair = shaped_line(shaped, line)
    in
        ige(pair.1, 0)
    end else
        false

(* Line `line` takes the shaped rows of span from source and its paragraph. False: they do not fit
   the table, or source does not hold them (no writer records such a span: shaped_add_rows appends
   a span's rows before it records the span). *)
fn take_rows{l:nat | l < DOC_LINE_MAX}{s:nat | s <= SZ_MAX}(
    rows: &VisualRows >> VisualRows,
    source: !BufN(s),
    paragraphs: !VisualParagraphs,
    span: RowRange,
    line: int(l)
):<1> bool = let
    val held = bufn_len(source)
    val+ @VisualRows(t, m, l, data, n, k, plans) = rows
    val at = n
in
    if span.count < 0 then let
        prval () = fold@(rows)
    in
        false
    end else if 40 * (span.first + span.count) > held then let
        prval () = fold@(rows)
    in
        false
    end else if span.count > VISUAL_ROW_MAX_COUNT - at then let
        prval () = fold@(rows)
    in
        false
    end else let
        val () = records_append(data, at, source, span.first, span.count)
        val () = n := at + span.count
        val () =
            case+ visual_paragraphs_take(paragraphs, line) of
            | ~None_vt() => ()
            | ~Some_vt(p) => visual_paragraph_put(plans, line, p)
        prval () = fold@(rows)
    in
        true
    end
end

fn take_shaped{l:nat | l < DOC_LINE_MAX}(
    rows: &VisualRows >> VisualRows,
    shaped: !VisualShaped,
    line: int(l)
):<1> bool = let
    val line_rec = shaped_line(shaped, line)
    val span = row_range(line_rec.0, line_rec.1)
    val () = visual_rows_close_line(rows, line)
    val+ @VisualShaped(source, index, paragraphs, count, order) = shaped
    val () = buf_index_var(source)
    val taken = take_rows(rows, source, paragraphs, span, line)
    val () = buf_unindex_var(source)
    prval () = fold@(shaped)
in
    taken
end

(* The lines nlines - left .. nlines - 1 are left; `count` lines were taken so far (at most the
   lines visited), the first and the last of them `first` and `last`. *)
fun apply_lines
    {N,l,c:nat | l <= N; c + l <= N; N <= DOC_LINE_MAX}
    {s,o:nat | 40 * o <= s; s <= SZ_MAX}
    {f,e:int | c == 0 || (0 <= f && f <= e && e < N - l)}
    .<l>.
(
    left: int(l),
    nlines: int(N),
    f: !Font,
    rows: &VisualRows >> VisualRows,
    old_lines: &Buf >> _,
    old_data: !BufN(s),
    old_slots: !VisualPlans,
    old_n: int(o),
    shaped: !VisualShaped,
    count: int(c),
    first: int(f),
    last: int(e)
):<1> VisualWrapped =
    if left = 0 then let
        val () = close_lines(rows, nlines)
    in
        @{count = count, first = first, last = last}
    end else let
        val line = nlines - left
        val chosen =
            old_line_pending(f, old_lines, old_data, old_n, line) andalso shaped_has(shaped, line)
    in
        if chosen then let
            val stored = take_shaped(rows, shaped, line)
            val () = if stored then () else rows_full(f)
        in
            apply_lines(
                left - 1,
                nlines,
                f,
                rows,
                old_lines,
                old_data,
                old_slots,
                old_n,
                shaped,
                count + 1,
                first_shaped(count, first, line),
                line
            )
        end else let
            val stored = copy_line(rows, old_lines, old_data, old_n, old_slots, line)
            val () = if stored then () else rows_full(f)
        in
            apply_lines(
                left - 1,
                nlines,
                f,
                rows,
                old_lines,
                old_data,
                old_slots,
                old_n,
                shaped,
                count,
                first,
                last
            )
        end
    end

(* Whether the splice takes this result line: a document line still pending in the rows (the
   test apply_lines makes, on the same table). *)
fn line_taken{nD1,tD1:nat}(d: !DocOf(nD1, tD1), rows: !VisualRows, line: int):<1> bool =
    if ilt(line, 0) orelse ige(line, doc_nlines(d)) then
        false
    else
        case+ visual_rows_line_pending(rows, line) of
        | LinePending() => true
        | LineSettled() => false
        | LineOutsideTable() => false

(* Words i..n-1 of the order are the result lines not yet looked at. *)
fun takes_from{nD1,tD1:nat}{n,c,i:nat | i <= n; 4 * n <= c; c <= SZ_MAX} .<n-i>. (
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    order: !BufN(c),
    n: int(n),
    i: int(i)
):<1> bool =
    if i >= n then
        false
    else if line_taken(d, rows, bufn_get32(order, i)) then
        true
    else
        takes_from(d, rows, order, n, i + 1)

(* The order holds the n words of the face (4 * n <= SZ_MAX). *)
fn order_takes{nD1,tD1:nat}{n:nat | 4 * n <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    order: &Buf >> _,
    n: int(n)
):<1> bool = let
    val () = buf_index_var(order)
    val () = bufn_reserve(order, 4 * n)
    val taken = takes_from(d, rows, order, n, 0)
in
    buf_unindex_var(order);
    taken
end

(* Whether any result line lands on a pending line: O(result lines), no row is read. *)
fn shaped_takes{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    shaped: !VisualShaped
):<1> bool = let
    val+ @VisualShaped(source, index, paragraphs, count, order) = shaped
    val taken = order_takes(d, rows, order, count)
    prval () = fold@(shaped)
in
    taken
end

(* Only a splice that takes a line rebuilds the table, so it returns count > 0 and its caller
   marks the lines (doc_layout_mark_rows): the rebuilt row data does not carry the visual node
   index stored after the rows (doc_visual_index), and the marked layout rebuilds it. Results
   that land only on settled lines (the main thread shaped them in the band meanwhile) leave the
   rows, and the index, as they are (BUG-050). *)
implement visual_wrap_apply(f, d, rows, shaped) = let
    val nothing = no_lines()
in
    if ile(visual_rows_pending(rows), 0) orelse ile(visual_shaped_count(shaped), 0) then
        nothing
    else if not(shaped_takes(d, rows, shaped)) then
        nothing
    else let
        val before = visual_rows_pending(rows)
        val+ ~VisualRows(t, m, old_lines0, old_data, n, k, plans0) = rows
        var old_lines: Buf = old_lines0
        var plans: VisualPlans = plans0
        val old_slots = visual_plans_detach(plans)
        var fresh_lines = line_table_copy(old_lines)
        var target = VisualRows(
            t,
            m,
            fresh_lines,
            buf_index_open(buf_make(max(
                VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES,
                bufn_capacity(old_data)
            ))),
            0,
            k,
            plans
        )
        val nlines = doc_nlines(d)
        val wrapped = apply_lines(
            nlines,
            nlines,
            f,
            target,
            old_lines,
            old_data,
            old_slots,
            n,
            shaped,
            0,
            nothing.first,
            nothing.last
        )
        val () = visual_rows_set_pending(target, before - wrapped.count)
        val () = visual_plans_dispose(old_slots)
        val () = buf_free(old_lines)
        val () = bufn_free(old_data)
        val () = rows := target
    in
        wrapped
    end
end
