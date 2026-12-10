#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES = 256
macdef SHAPE_UNITS_PER_PIXEL = 64
(* VISUAL_ROW_PENDING_WIDTH and VISUAL_LINE_TARGET_NONE of visual_rows.sats, spelled here: a macdef
   of a non-strict .sats expands with that file's checked unary minus. *)
macdef ROW_PENDING_WIDTH = ~1
macdef LINE_TARGET_NONE = ~1

staload "airlock.sats"
staload "os/diag.sats"
staload "mem.sats"
staload "foundation/instant.sats"
staload "core_runtime/performance.sats"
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
staload "ui_workspace/visual/visual_layout.sats"

(* Positions are relative to the paragraph start and statically at most L, the
   source length the wrap tables were sized for (WrapTablesOf(L): break flags and
   prefix advances for the positions 0..L), so every table read is proven. *)
datavtype ExactRow(L:int) =
    {r:nat | r <= L} ExactRow of (int(r), int, Option_vt(FontSpanLayout))

(* A caller's int parsed once: a negative one reads ~1, and the caller rejects it. *)
fun nat_gate(x: int): [k:int | ~1 <= k] int(k) = let
    val k = airlock_int(x)
in
    if k >= 0 then k else ~1
end

(* The whole pixels covering a width in shaping units: 0 for 0, else ceil(units / 64), that is
   q + 1 with q = (units - 1) / 64. q + 1 <= units, so it is written units - ((units - q) - 1),
   which needs no upper bound on units. *)
fun pixels_of{w:nat}(units: int(w)): [p:nat | p <= w] int(p) =
    if units = 0 then
        0
    else let
        val q = (units - 1) / SHAPE_UNITS_PER_PIXEL
    in
        units - ((units - q) - 1)
    end

(* A width of no units or less covers no pixel. *)
fun units_to_pixels(units: int): [p:nat] int(p) = let
    val k = nat_gate(units)
in
    if k > 0 then pixels_of(k) else 0
end

fun span_pixels(layout: !FontSpanLayout): int = pixels_of(font_span_width(layout))

fun flag_at{L,i:nat | i <= L}(t: !WrapTablesOf(L), i: int(i)): [v:nat | v < 256] int(v) = let
    val+ WrapTables(flags, advances) = t
in
    bufn_get(flags, i)
end

fun advance_at{L,i:nat | i <= L}(t: !WrapTablesOf(L), i: int(i)): int = let
    val+ WrapTables(flags, advances) = t
in
    bufn_get32(advances, i)
end

(* The tables hold the L + 1 positions 0..L in one allocation, so L < SZ_MAX: the capacity read
   states it (one read per wrapped line, no test). *)
fun tables_bounded{L:nat}(t: !WrapTablesOf(L)): [L < SZ_MAX] void = let
    val+ WrapTables(flags, advances) = t
    val capacity = bufn_capacity(flags)
in
    ()
end

fun wrap_tables_free{L:nat}(t: WrapTablesOf(L)): void = let
    val+ ~WrapTables(flags, advances) = t
    val () = bufn_free(flags)
in
    bufn_free(advances)
end

fun span_extent_pixels{L,a,b:nat | a <= b; b <= L}(
    t: !WrapTablesOf(L),
    a: int(a),
    b: int(b)
): [p:nat] int(p) = units_to_pixels(isub(advance_at(t, b), advance_at(t, a)))

(* The first position j in [i, e] that is a boundary (flag > 0), or e. *)
fun boundary{L,i,e:nat | i <= e; e <= L; L < SZ_MAX} .<e-i>. (
    t: !WrapTablesOf(L),
    i: int(i),
    e: int(e)
): [j:nat | i <= j; j <= e] int(j) =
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
): [r:nat | s <= r; r <= e] int(r) = let
    val pixels = units_to_pixels(isub(advance_at(t, p), advance_at(t, s)))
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
): [r:nat | lw <= r; r <= m] int(r) =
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
fun exact_row_fallback{L,s,e:nat | s <= e; e <= L}(
    t: !WrapTablesOf(L),
    s: int(s),
    e: int(e)
): ExactRow(L) = ExactRow(e, span_extent_pixels(t, s, e), None_vt())

(* Every retry shrinks the row to a smaller end e, so e - s shrinks. *)
fun exact_row{L,s,e:nat | s <= e; e <= L; L < SZ_MAX} .<e-s>. (
    f: !Font,
    analysis: !NativeTextAnalysis,
    t: !WrapTablesOf(L),
    s: int(s),
    e: int(e),
    target: int
): ExactRow(L) =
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

fun is_specialized_block(k: NodeKind): bool =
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
): int =
    if i >= n then
        n
    else if doc_node_end_at(d, i) <= pos orelse not(is_specialized_block(doc_node_kind_at(d, i)))
    then
        advance_wrap_cursor_at(d, n, i + 1, pos)
    else
        i

(* The cursor cur is a stored int: parsed once before the walk. *)
fun advance_wrap_cursor{n,t:nat}(d: !DocOf(n, t), n: int(n), cur: int, pos: int): int = let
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
): NodeKind =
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

fun block_kind_from{n,t:nat}(d: !DocOf(n, t), n: int(n), pos: int, cur: int): NodeKind = let
    prval () = doc_bounds(d)
in
    case+ node_ix(n, cur) of
    | @{found = false, at = _} => KNone
    | @{found = true, at = c} => block_kind_at(d, n, pos, c, KNone)
end

(* Whether the byte just before the end position `stop` is v (false when that
   position is not in the text). *)
fun byte_before_is{n,t:nat}{s:nat}(d: !DocOf(n, t), stop: int(s), v: int): bool =
    case+ text_ix(doc_text_len(d), stop - 1) of
    | @{found = false, at = _} => false
    | @{found = true, at = p} => ieq(doc_byte_at(d, p), v)

fun line_target_width_kind(k: NodeKind, default_w: int): int =
    if is_kind(k, KQuote) orelse is_kind(k, KCallout) then
        imax(32, isub(default_w, 24))
    else if is_kind(k, KCode) then
        imax(32, isub(default_w, 16))
    else
        default_w

typedef RowStyle = VisualRowStyle

(* False: the row table is full (VISUAL_ROW_MAX_COUNT) and the row was not stored. indent: the
   row's hanging indent (VisualRow.indent). *)
fun append_indented(
    rows: &VisualRows >> VisualRows,
    a: int,
    b: int,
    line: int,
    ordinal: int,
    width: int,
    rs: RowStyle,
    indent: int
): bool =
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
fun append_known(
    rows: &VisualRows >> VisualRows,
    a: int,
    b: int,
    line: int,
    ordinal: int,
    width: int,
    rs: RowStyle
): bool = append_indented(rows, a, b, line, ordinal, width, rs, 0)

fun put_opt_layout(plans: !VisualPlans, count: int, opt: Option_vt(FontSpanLayout)): void =
    case+ opt of
    | ~None_vt() => ()
    | ~Some_vt(layout) =>
        if ilt(count, VISUAL_ROW_PLAN_CACHE_ENTRIES) then
            visual_plans_put(plans, count, layout)
        else
            font_span_dispose(layout)

fun row_fit_measure{L,s,c,e:nat | s <= c; c <= e; e <= L; L < SZ_MAX}(
    f: !Font,
    analysis: !NativeTextAnalysis,
    t: !WrapTablesOf(L),
    s: int(s),
    candidate: int(c),
    e: int(e),
    target_w: int
): ExactRow(L) = let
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
fun progress{L,s,r:nat | s < L; r <= L; L < SZ_MAX}(
    s: int(s),
    r: int(r),
    e: int(L)
): [x:nat | s + 1 <= x; x <= L] int(x) = if r > s then r else s + 1

(* The continuation rows of a wrapped line (ordinal >= 1): the width they wrap to and the hanging
   indent they start after (VisualRow.indent). A line that starts with blanks hangs its
   continuation rows under its first non-blank byte; any other line wraps them like its first row
   (indent 0). *)
typedef RowHang = @{
    width = int,
    indent = int
}

(* Blanks (spaces and tabs) at the start of a paragraph of L bytes held in b: positions i..j-1
   are blanks, j <= L. *)
fun blanks_from{c,L,i:nat | i <= L} .<L-i>. (
    b: !BufN(c),
    e: int(L),
    i: int(i)
): [j:nat | i <= j; j <= L] int(j) =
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

fun leading_blanks{L:nat}(source: !Buf, e: int(L)): [j:nat | j <= L] int(j) = let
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
fun line_hang{L:nat | L < SZ_MAX}(
    t: !WrapTablesOf(L),
    e: int(L),
    source: !Buf,
    target: int
): RowHang = let
    val none = @{width = target, indent = 0}: RowHang
    val lead = leading_blanks(source, e)
in
    if lead = 0 then
        none
    else let
        val indent = span_extent_pixels(t, 0, lead)
        val width = nat_gate(target)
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
fun line_rows{L,s:nat | s <= L; L < SZ_MAX}{o:nat | o <= s} .<L-s>. (
    f: !Font,
    rows: &VisualRows >> VisualRows,
    analysis: !NativeTextAnalysis,
    t: !WrapTablesOf(L),
    base: int,
    s: int(s),
    e: int(L),
    line: int,
    ordinal: int(o),
    row_w: int,
    row_indent: int,
    hang: RowHang,
    rs: RowStyle
): bool =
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
        val stored = append_indented(
            rows,
            iadd(base, s),
            iadd(base, next_s),
            line,
            ordinal,
            width,
            rs,
            row_indent
        )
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
fun paragraph_rows{L:nat | L < SZ_MAX}(
    f: !Font,
    rows: &VisualRows >> VisualRows,
    analysis: !NativeTextAnalysis,
    t: !WrapTablesOf(L),
    source: !Buf,
    e: int(L),
    line: int,
    a: int,
    target: int,
    rs: RowStyle
): bool = let
    val hang = line_hang(t, e, source, target)
in
    line_rows(f, rows, analysis, t, a, 0, e, line, 0, target, 0, hang, rs)
end

fun mandatory_inside{L,i:nat | i <= L; L < SZ_MAX} .<L-i>. (
    t: !WrapTablesOf(L),
    e: int(L),
    i: int(i)
): bool =
    if i >= e then
        false
    else if flag_at(t, i) = 5 then
        true
    else
        mandatory_inside(t, e, i + 1)

fun has_mandatory{L:nat | L < SZ_MAX}(t: !WrapTablesOf(L), e: int(L)): bool =
    if e >= 1 then
        mandatory_inside(t, e, 1)
    else
        false

(* One row for the whole line, keeping the measured plan. *)
fun wrap_one_row(
    f: !Font,
    rows: &VisualRows >> _,
    layout: FontSpanLayout,
    line: int,
    a: int,
    b: int,
    rs: RowStyle
): bool = let
    val width = span_pixels(layout)
    val+ VisualRows(t, m, l, data, count, key, plans) = rows
    val () = put_opt_layout(plans, count, Some_vt(layout))
in
    append_known(rows, a, b, line, 0, width, rs)
end

fun wrap_broken{L:nat | L < SZ_MAX}(
    f: !Font,
    rows: &VisualRows >> _,
    analysis: !NativeTextAnalysis,
    layout: FontSpanLayout,
    t: !WrapTablesOf(L),
    source: !Buf,
    e: int(L),
    line: int,
    a: int,
    b: int,
    target: int,
    rs: RowStyle
): bool = let
    val width = span_pixels(layout)
    val simple =
        if ile(width, target) then
            not(has_mandatory(t, e))
        else
            false
in
    if simple then
        wrap_one_row(f, rows, layout, line, a, b, rs)
    else let
        val () = font_span_dispose(layout)
    in
        paragraph_rows(f, rows, analysis, t, source, e, line, a, target, rs)
    end
end

(* The break tables refused the length (the line is longer than they address): the line
   stays one unwrapped row, its plan kept, and the event is logged. *)
fun wrap_single(
    f: !Font,
    rows: &VisualRows >> _,
    analysis: !NativeTextAnalysis,
    layout: FontSpanLayout,
    source: !Buf,
    line: int,
    a: int,
    b: int,
    target: int,
    rs: RowStyle
): bool =
    case+ font_span_wrap_metrics(layout, isub(b, a)) of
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
            val () = log_warn("visual_wrap", "line too long for break tables; kept as one row", "")
        in
            wrap_one_row(f, rows, layout, line, a, b, rs)
        end

(* No layout fallback: the break tables come from the source text. When they are refused
   the line is stored as one unwrapped row of width 0, like a rejected analysis. *)
fun wrap_text(
    f: !Font,
    rows: &VisualRows >> _,
    analysis: !NativeTextAnalysis,
    source: !Buf,
    line: int,
    a: int,
    b: int,
    target: int,
    rs: RowStyle
): bool =
    case+ font_text_wrap_metrics(f, source, isub(b, a)) of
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
            val () = log_warn("visual_wrap", "line too long for break tables; stored unwrapped", "")
        in
            append_known(rows, a, b, line, 0, 0, rs)
        end

fun wrap_analyzed(
    f: !Font,
    rows: &VisualRows >> _,
    analysis: NativeTextAnalysis,
    source: !Buf,
    line: int,
    a: int,
    b: int,
    target: int,
    rs: RowStyle
): bool = let
    val bytes = native_text_analysis_memory_bytes(analysis)
    val ok =
        case+ font_text_line_plan(f, analysis, 0, isub(b, a)) of
        | ~FontSpanAccepted(layout) =>
            wrap_single(f, rows, analysis, layout, source, line, a, b, target, rs)
        | ~FontSpanRejected(error) => wrap_text(f, rows, analysis, source, line, a, b, target, rs)
    val+ VisualRows(t, m, l, data, count, key, plans) = rows
    val () = visual_paragraph_put(plans, line, VisualParagraph(analysis, a, isub(b, a), bytes))
in
    ok
end

fun line_row_style{nD1,tD1:nat}(d: !DocOf(nD1, tD1), key: VisualKey, line: int): RowStyle = let
    val prev = ilt(line, key.rawStart) orelse igt(line, key.rawFinish)
    val hk =
        if prev then
            doc_line_heading_kind(d, line)
        else
            KNone
    val @(snum, sden) = doc_heading_scale_of(hk)
in
    if prev andalso igt(snum, sden) then let
        val rpx = imax(1, imin(96, idiv(imul(key.px, snum), sden)))
        val rh = imax(1, idiv(imul(key.height, rpx), imax(1, key.px)))
        val rasc = imax(1, idiv(imul(key.ascent, rpx), imax(1, key.px)))
    in
        @{px = rpx, height = rh, ascent = rasc, top = doc_heading_line_top_pad(line, hk)}
    end else
        @{px = key.px, height = key.height, ascent = key.ascent, top = 0}
end

fun wrap_projected_line(
    f: !Font,
    rows: &VisualRows >> _,
    line: int,
    a: int,
    b: int,
    target_w: int,
    rs: RowStyle,
    scratch: &Buf >> _
): bool = let
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val () = buf_clear(scratch)
    val () = buf_append_at(scratch, text, a, isub(b, a))
    val old_px = font_get_px(f)
    val () = font_set_px_val(f, rs.px)
    val stored =
        case+ font_text_paragraph_analysis(f, scratch, isub(b, a)) of
        | ~NativeAnalysisRejected(error) => append_known(rows, a, b, line, 0, 0, rs)
        | ~NativeAnalysisAccepted(analysis) =>
            wrap_analyzed(f, rows, analysis, scratch, line, a, b, target_w, rs)
    val () = font_set_px_val(f, old_px)
in
    stored
end

implement visual_wrap_line_input(d, rows, line, cur) = let
    val st = doc_line_start(d, line)
    val raw = (
        if ilt(iadd(line, 1), doc_nlines(d)) then
            doc_line_start(d, iadd(line, 1))
        else
            doc_text_len(d)
    ): [s:nat] int(s)
    (* A line feed, then a carriage return, before the end belongs to the line break. *)
    val en0 = (
        if raw > st then (
            if byte_before_is(d, raw, CHAR_LF) then
                raw - 1
            else
                raw
        ) else
            raw
    ): [s:nat] int(s)
    val en = (
        if en0 > st then (
            if byte_before_is(d, en0, CHAR_CR) then
                en0 - 1
            else
                en0
        ) else
            en0
    ): [s:nat] int(s)
    val @(ok_a, a0) = visual_rows_offset(rows, st)
    val @(ok_b, b0) = visual_rows_offset(rows, en)
    (* A source position outside the projection map is reported as mapped=false; a, b are then 0. *)
    val mapped = ok_a andalso ok_b
    val a = (if mapped then a0 else 0)
    val b = (if mapped then b0 else 0)
    val+ VisualRows(text, map, lines, data, count, key, plans) = rows
    val nn = doc_node_count(d)
    val () = cur := advance_wrap_cursor(d, nn, cur, st)
    val k = block_kind_from(d, nn, st, cur)
    val in_scope = ilt(st, key.sourceFinish) andalso igt(raw, key.sourceStart)
in
    @{
        line = line,
        a = a,
        b = imax(a, b),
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

fun line_target(input: VisualLineInput): int =
    if input.shaped then
        input.target
    else
        LINE_TARGET_NONE

(* Closes the line record and stores the wrap target the line is shaped for. *)
fun open_line(rows: !VisualRows, input: VisualLineInput): void = let
    val () = visual_rows_close_line(rows, input.line)
in
    visual_rows_set_target(rows, input.line, line_target(input))
end

(* The rows of a line whose record is open: see `one`. *)
fun one_input(
    f: !Font,
    rows: &VisualRows >> VisualRows,
    input: VisualLineInput,
    scratch: &Buf >> _,
    fill: RowsFill
): @(Placeholders, bool) =
    if not(input.mapped) then
        @(0, false)
    else if not(input.shaped) then
        @(0, append_known(rows, input.a, input.b, input.line, 0, 0, input.style))
    else (
        case+ fill of
        | RowsDeferred() => let
                val stored = append_known(
                    rows,
                    input.a,
                    input.b,
                    input.line,
                    0,
                    ROW_PENDING_WIDTH,
                    input.style
                )
            in
                @((if stored then 1 else 0): Placeholders, stored)
            end
        | RowsExact() => let
                val () = performance_note(PERF_WRAP_LINES, 1)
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
    )

fun one{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    line: int,
    cur: &int >> _,
    scratch: &Buf >> _,
    fill: RowsFill
): @(Placeholders, bool) = let
    val input = visual_wrap_line_input(d, rows, line, cur)
    val () = open_line(rows, input)
in
    one_input(f, rows, input, scratch, fill)
end

fun close_lines(rows: !VisualRows, line: int): void = visual_rows_close_line(rows, line)

(* A splice rewrites every first-row word and the pending count; the wrap targets of the lines
   (visual_rows.sats) do not change within one build, so the new table starts as a copy: the
   old table's length is at most its capacity, and the new table was made that long (the reserve
   states it and never grows), so the copy is proven. *)
fun line_table_copy(old_lines: !Buf): Buf = let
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
fun no_lines(): VisualWrapped = let
    val z: [c:nat] int(c) = 0
in
    @{count = z, first = 0, last = ~1}
end

(* Sets the length of b to n; a negative n is rejected visibly and the length stays. *)
fun extend_to(b: &Buf >> _, n: int): void = let
    val k = nat_gate(n)
in
    if k >= 0 then
        buf_extend(b, k)
    else
        println!("event=visual_buffer status=rejected reason=negative_length length=", n)
end

(* No row could be stored (the row table is full, or a line lies outside the projection map): the
   lines left get no rows (their line records are closed on the current row count), and the event is logged. *)
fun rows_full(): void =
    log_error(
        "visual_wrap",
        "row table full or line outside the projection; the remaining lines have no rows",
        ""
    )

(* Closes the line records nlines - left .. nlines. *)
fun close_rest{N,l:nat | l <= N} .<l>. (left: int(l), nlines: int(N), rows: !VisualRows): void =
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
): [q:nat | q <= N] int(q) =
    if left = 0 then let
        val () = close_lines(rows, nlines)
    in
        pending
    end else let
        val p = one(f, r, d, rows, nlines - left, cur, scratch, fill)
    in
        if p.1 then
            lines(left - 1, nlines, f, r, d, rows, cur, scratch, fill, pending + p.0)
        else let
            val () = rows_full()
            val () = close_rest(left - 1, nlines, rows)
        in
            pending + p.0
        end
    end

fun fill{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    fill: RowsFill
): void = let
    val () = performance_note(PERF_WRAP_BUILDS, 1)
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
typedef OldLineOf(k:bool,c:int) = @{
    found = bool(k),
    first = int,
    count = int(c),
    a = int,
    b = int,
    head = VisualRow
}

typedef OldLine = [k:bool][c:int | ~k || c > 0] OldLineOf(k, c)

fun no_old_line(): OldLine = let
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

fun old_of{k:bool}{c:int | ~k || c > 0}(
    found: bool(k),
    first: int,
    count: int(c),
    head: VisualRow,
    tail: VisualRow
): OldLine =
    @{found = found, first = first, count = count, a = head.start, b = tail.finish, head = head}

(* The row count next - first is parsed once: a line is found when it has rows, both its first
   and its last row are stored and the first is not a placeholder. *)
fun old_span(old: !VisualRows, first: int, next: int): OldLine = let
    val @(ok_head, head) = visual_rows_at(old, first)
    val @(ok_tail, tail) = visual_rows_at(old, isub(next, 1))
    val settled = ine(head.width, ROW_PENDING_WIDTH)
    val count = nat_gate(isub(next, first))
in
    if count > 0 then (
        if ok_head andalso ok_tail andalso settled then
            old_of(true, first, count, head, tail)
        else
            old_of(false, first, count, head, tail)
    ) else
        old_of(false, first, count, head, tail)
end

fun old_line(old: !VisualRows, j: int): OldLine =
    if ige(j, 0) andalso ilt(j, visual_rows_lines(old)) then let
        val @(ok_first, first) = visual_rows_first(old, j)
        val @(ok_next, next) = visual_rows_first(old, iadd(j, 1))
    in
        if ok_first andalso ok_next then
            old_span(old, first, next)
        else
            no_old_line()
    end else
        no_old_line()

fun same_style(row: VisualRow, style: VisualRowStyle): bool =
    ieq(row.px, style.px)
        andalso ieq(row.height, style.height)
        andalso ieq(row.ascent, style.ascent)
        andalso ieq(row.top, style.top)

(* Every input of the shaping is equal: wrap target, style and the projected bytes. Equal
   implies found. *)
fun same_input{k:bool}{c:int}(
    old: !VisualRows,
    rows: !VisualRows,
    j: int,
    o: OldLineOf(k, c),
    input: VisualLineInput
): [e:bool | ~e || k] bool(e) = let
    val @(stored, target) = visual_rows_target(old, j)
    val length = isub(input.b, input.a)
    val+ VisualRows(old_text, old_map, old_lines, old_data, old_n, old_key, old_plans) = old
    val+ VisualRows(text, map, lines, data, n, key, plans) = rows
in
    if o.found then (
        if stored
            andalso ieq(target, line_target(input))
            andalso same_style(o.head, input.style)
            andalso ieq(isub(o.b, o.a), length)
            andalso buf_range_eq(old_text, o.a, text, input.a, length)
        then
            true
        else
            false
    ) else
        false
end

(* equal implies the old line was found, so it has rows. *)
typedef LineMatch = [e,k:bool][c:int | ~e || k; ~k || c > 0] @{
    equal = bool(e),
    line = int,
    old = OldLineOf(k, c)
}

(* The old line at the same index or, past inserted or removed lines, `shift` lines on. Equality
   of the inputs decides; the position only proposes a candidate. *)
fun matched(
    old: !VisualRows,
    rows: !VisualRows,
    input: VisualLineInput,
    shift: int
): LineMatch = let
    val near = old_line(old, input.line)
    val far = iadd(input.line, shift)
in
    if same_input(old, rows, input.line, near, input) then
        @{equal = true, line = input.line, old = near}
    else if ine(shift, 0) then let
        val moved = old_line(old, far)
    in
        if same_input(old, rows, far, moved, input) then
            @{equal = true, line = far, old = moved}
        else
            @{equal = false, line = input.line, old = near}
    end else
        @{equal = false, line = input.line, old = near}
end

fun moved_row(row: VisualRow, delta: int, line: int): VisualRow =
    @{
        start = iadd(row.start, delta),
        finish = iadd(row.finish, delta),
        width = row.width,
        line = line,
        ordinal = row.ordinal,
        px = row.px,
        height = row.height,
        ascent = row.ascent,
        top = row.top,
        indent = row.indent
    }

(* False: the row table filled up (VISUAL_ROW_MAX_COUNT). *)
fun carry_rows{n:nat} .<n>. (
    left: int(n),
    old: !VisualRows,
    rows: &VisualRows >> VisualRows,
    r: int,
    delta: int,
    line: int
): bool =
    if left = 0 then
        true
    else let
        val @(ok, row) = visual_rows_at(old, r)
    in
        if ok andalso visual_rows_append(rows, moved_row(row, delta, line)) then
            carry_rows(left - 1, old, rows, iadd(r, 1), delta, line)
        else
            false
    end

(* The paragraph analysis moves with its line; its base is the projected line start. *)
fun carry_paragraph(old: !VisualRows, rows: !VisualRows, j: int, line: int, delta: int): void = let
    val+ VisualRows(old_text, old_map, old_lines, old_data, old_n, old_key, old_plans) = old
    val+ VisualRows(text, map, lines, data, n, key, plans) = rows
in
    case+ visual_paragraph_take(old_plans, j) of
    | ~None_vt() => ()
    | ~Some_vt(p) => let
            val+ ~VisualParagraph(analysis, base, length, bytes) = p
        in
            visual_paragraph_put(
                plans,
                line,
                VisualParagraph(analysis, iadd(base, delta), length, bytes)
            )
        end
end

(* A plan names its row by index: it moves with the row from index r of `from` to index `to`. *)
fun move_plans{n:nat} .<n>. (
    left: int(n),
    from: !VisualPlans,
    r: int,
    into: !VisualPlans,
    to: int
): void =
    if left = 0 then
        ()
    else let
        val () =
            case+ visual_plans_take(from, r) of
            | ~None_vt() => ()
            | ~Some_vt(layout) => visual_plans_put(into, to, layout)
    in
        move_plans(left - 1, from, iadd(r, 1), into, iadd(to, 1))
    end

fun move_plans_checked(
    count: int,
    from: !VisualPlans,
    r: int,
    into: !VisualPlans,
    to: int
): void = let
    val n = nat_gate(count)
in
    if n >= 0 then
        move_plans(n, from, r, into, to)
    else
        ()
end

fun carry_shaped(
    old: !VisualRows,
    rows: &VisualRows >> VisualRows,
    input: VisualLineInput,
    m: LineMatch
): @(Placeholders, bool) =
    if m.equal then let
        val delta = isub(input.a, m.old.a)
        val stored = carry_rows(m.old.count, old, rows, m.old.first, delta, input.line)
        val () = carry_paragraph(old, rows, m.line, input.line, delta)
    in
        @(0, stored)
    end else let
        val pending = ROW_PENDING_WIDTH
        val stored = append_known(rows, input.a, input.b, input.line, 0, pending, input.style)
    in
        @((if stored then 1 else 0): Placeholders, stored)
    end

fun row_total(rows: !VisualRows): int = let
    val+ VisualRows(text, map, lines, data, n, key, plans) = rows
in
    n
end

(* A line whose inputs are equal holds the same rows: when it got as many rows as before, the
   plan of each old row moves to the row at the same ordinal (any other line keeps none). *)
fun carry_line_plans(old: !VisualRows, rows: !VisualRows, m: LineMatch, first: int): void = let
    val+ VisualRows(old_text, old_map, old_lines, old_data, old_n, old_key, old_plans) = old
    val+ VisualRows(text, map, lines, data, n, key, plans) = rows
in
    if m.equal then (
        if ieq(isub(n, first), m.old.count) then
            move_plans(m.old.count, old_plans, m.old.first, plans, first)
        else
            ()
    ) else
        ()
end

fun carry_line{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    old: !VisualRows,
    line: int,
    shift: int,
    cur: &int >> _
): @(Placeholders, bool) = let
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
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    old: !VisualRows,
    shift: int,
    cur: &int >> _,
    pending: int(p)
): [q:nat | q <= N] int(q) =
    if left = 0 then let
        val () = close_lines(rows, nlines)
    in
        pending
    end else let
        val c = carry_line(d, rows, old, nlines - left, shift, cur)
        val next = pending + c.0
    in
        if c.1 then
            carry_lines(left - 1, nlines, d, rows, old, shift, cur, next)
        else let
            val () = rows_full()
            val () = close_rest(left - 1, nlines, rows)
        in
            next
        end
    end

implement visual_wrap_carry(d, rows, old) = let
    val () = performance_note(PERF_WRAP_BUILDS, 1)
    var cur: int = 0
    val nlines = doc_nlines(d)
    val shift = visual_rows_lines(old) - nlines
    val pending = carry_lines(nlines, nlines, d, rows, old, shift, cur, 0)
in
    visual_rows_set_pending(rows, pending)
end

(* Splicing: rows of lines that stay as they are are block-copied from the old
   storage, chosen pending lines are shaped in place. Row indices after a shaped
   line shift, so the plans of copied rows move with them to their new index
   (visual_plans_detach) and the shaped lines get the plans of their new rows. *)
(* Line `line` spans rows [first, next): the two words are one record, proven against the
   reserve (a document line is below DOC_LINE_MAX). *)
fun line_pair_in{c,k:nat | k < DOC_LINE_MAX}(
    lines: &BufN(c) >> BufN(c2),
    k: int(k)
): #[c2:nat] @(int, int) = let
    val () = bufn_reserve(lines, 4 * k + 8)
in
    @(bufn_get32(lines, k), bufn_get32(lines, k + 1))
end

fun line_pair{k:nat | k < DOC_LINE_MAX}(lines: &Buf >> _, k: int(k)): @(int, int) = let
    val () = buf_index_var(lines)
    val r = line_pair_in(lines, k)
    val () = buf_unindex_var(lines)
in
    r
end

fun copy_line{k:nat | k < DOC_LINE_MAX}(
    rows: &VisualRows >> VisualRows,
    old_lines: &Buf >> _,
    old_data: !Buf,
    old_slots: !VisualPlans,
    line: int(k)
): void = let
    val pair = line_pair(old_lines, line)
    val first = pair.0
    val count = isub(pair.1, first)
    val () = visual_rows_close_line(rows, line)
    val+ ~VisualRows(t, m, l, data0, n, k, plans) = rows
    var data: Buf = data0
    val row_bytes = VISUAL_ROW_WORDS * WORD32_BYTES
    val () = buf_ensure(data, imul(iadd(n, count), row_bytes))
    val () = buf_copy_range(
        data,
        imul(n, row_bytes),
        old_data,
        imul(first, row_bytes),
        imul(count, row_bytes)
    )
    val () = move_plans_checked(count, old_slots, first, plans, n)
in
    rows := VisualRows(t, m, l, data, iadd(n, count), k, plans)
end

(* The first line is always shaped; the next ones while fewer than the budget were shaped. *)
fun within_budget(budget: WrapBudget, wrapped: int): bool =
    ieq(wrapped, 0) orelse ilt(wrapped, budget)

(* Whether the old rows hold a placeholder for the line; a line outside the old tables is
   reported and not chosen (it is copied, never shaped). *)
fun old_line_pending(old_lines: &Buf >> _, old_data: &Buf >> _, old_n: int, line: int): bool =
    case+ visual_lines_pending(old_lines, old_data, old_n, line) of
    | LinePending() => true
    | LineSettled() => false
    | LineOutsideTable() => let
            val () =
                println!("event=visual_pending status=failed reason=line_outside_table line=", line)
        in
            false
        end

(* A chosen line is shaped in place (false: the row table filled up). *)
fun shape_line{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    line: int,
    cur: &int >> _,
    scratch: &Buf >> _
): bool = let
    val p = one(f, r, d, rows, line, cur, scratch, RowsExact())
    (* p.0 counts placeholder rows, which an exact shaping never leaves *)
    val () = seen_int(p.0)
in
    p.1
end

(* The lines nlines - left .. nlines - 1 are left; `count` lines were shaped so far (at most the
   lines visited), the first and the last of them `first` and `last`. full: the row table filled
   up; the lines left are copied, never shaped. *)
fun splice{nD1,tD1:nat}{N,l,c:nat | l <= N; c + l <= N; N <= DOC_LINE_MAX} .<l>. (
    left: int(l),
    nlines: int(N),
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    old_lines: &Buf >> _,
    old_data: &Buf >> _,
    old_slots: !VisualPlans,
    old_n: int,
    range: VisualLineRange,
    budget: WrapBudget,
    cur: &int >> _,
    scratch: &Buf >> _,
    count: int(c),
    first: int,
    last: int,
    full: bool
): VisualWrapped =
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
                andalso old_line_pending(old_lines, old_data, old_n, line)
                andalso within_budget(budget, count)
        val stored: bool =
            if chosen then
                shape_line(f, r, d, rows, line, cur, scratch)
            else let
                val () = copy_line(rows, old_lines, old_data, old_slots, line)
            in
                true
            end
        val () = if stored then () else rows_full()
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
                if count = 0 then line else first,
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
    left: int(n),
    rows: !VisualRows,
    line: int(l)
): bool =
    if left = 0 then
        false
    else (
        case+ visual_rows_line_pending(rows, line) of
        | LinePending() => true
        | LineSettled() => has_pending_in(left - 1, rows, line + 1)
        | LineOutsideTable() => let
                val () = println!(
                    "event=visual_pending status=failed reason=line_outside_table line=",
                    line
                )
            in
                false
            end
    )

(* The lesser of two lines. *)
fun line_min{a,b:int}(a: int(a), b: int(b)): [m:int | m <= a; m <= b] int(m) =
    if a < b then a else b

(* The range's ends are parsed once: a negative first line is rejected, a negative last line
   leaves the range empty. *)
(* The table is rebuilt only when a line of the range is pending (has_pending_in); the first such
   line is then always chosen (full is false and within_budget passes at count 0, even when its
   shaping does not fit the table), so a rebuild returns count > 0 and the caller marks it. *)
implement visual_wrap_lines(f, r, d, rows, range, budget) = let
    val nlines = doc_nlines(d)
    val first = nat_gate(range.first)
    val last = line_min(nlines - 1, nat_gate(range.last))
    val nothing = no_lines()
    val negative = first < 0
    val () =
        if negative then
            println!(
                "event=visual_wrap_lines status=rejected reason=negative_first first=",
                range.first
            )
        else
            ()
in
    if negative then
        nothing
    else if ile(visual_rows_pending(rows), 0) then
        nothing
    else if first > last then
        nothing
    else if not(has_pending_in(last - first + 1, rows, first)) then
        nothing
    else let
        val before = visual_rows_pending(rows)
        val+ ~VisualRows(t, m, old_lines0, old_data0, n, k, plans0) = rows
        var old_lines: Buf = old_lines0
        var old_data: Buf = old_data0
        var plans: VisualPlans = plans0
        val old_slots = visual_plans_detach(plans)
        var fresh_lines = line_table_copy(old_lines)
        var target = VisualRows(
            t,
            m,
            fresh_lines,
            buf_make(imax(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES, buf_cap(old_data))),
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
        val () = buf_free(old_data)
        val () = rows := target
    in
        wrapped
    end
end

(* ---- shaping away from the document (workers) ---- *)
fun segment_key(): VisualKey =
    @{
        version = 0,
        width = 0,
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

fun append_words(out: &Buf >> _, data: !Buf, words: int): void = let
    val at = buf_len(out)
    val bytes = imul(words, WORD32_BYTES)
    val () = buf_ensure(out, iadd(at, bytes))
    val () = buf_copy_range(out, at, data, 0, bytes)
in
    extend_to(out, iadd(at, bytes))
end

implement visual_wrap_segment(f, text, length, target, style, out, complete) = let
    val bad = ilt(length, 0)
    val () =
        if bad then
            println!(
                "event=visual_wrap_segment status=rejected reason=negative_length length=",
                length
            )
        else
            ()
    val n = if bad then 0 else length
    var copy = buf_make(imax(1, n))
    val () = buf_append_at(copy, text, 0, n)
    var lines = buf_make(3 * WORD32_BYTES)
    val () = buf_zero(lines)
    val () = buf_extend(lines, 12)
    var rows = VisualRows(
        copy,
        buf_make(WORD32_BYTES),
        lines,
        buf_make(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES),
        0,
        segment_key(),
        visual_plans_make(0, 1)
    )
    var scratch = buf_make(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES)
    val () = performance_note(PERF_WRAP_LINES, 1)
    val shaped = wrap_projected_line(f, rows, 0, 0, n, target, style, scratch)
    val stored = shaped andalso not(bad)
    val () = buf_free(scratch)
    val+ VisualRows(t, m, l, data, count, key, plans) = rows
    val () = complete := stored
    val () =
        if stored then
            append_words(out, data, imul(count, VISUAL_ROW_WORDS))
        else
            ()
    val paragraph = visual_paragraph_take(plans, 0)
    val () = visual_rows_dispose(rows)
in
    paragraph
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
): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set32(index, SHAPED_LINE_WORDS * line + SHAPED_LINE_COUNT, ~1)
    in
        shaped_clear(left - 1, index, line + 1)
    end

(* Two words per line, at least one word. A document has at most DOC_LINE_MAX lines, so the
   index of 8 * DOC_LINE_MAX bytes fits an int. *)
fun index_bytes{n:nat | n <= DOC_LINE_MAX}(n: int(n)): [b:nat | 8 * n <= b] int(b) =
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

(* Row r owns words 10r .. 10r + 9 (VISUAL_ROW_WORDS = 10, 40 bytes); the caller proved 40 * (r + left) <= c once for the span. *)
fun shift_rows{c,n,r:nat | 40 * (r + n) <= c; c <= SZ_MAX} .<n>. (
    left: int(n),
    out: !BufN(c),
    row: int(r),
    a: int,
    line: int
): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set32(
            out,
            10 * row + VISUAL_ROW_START,
            iadd(a, bufn_get32(out, 10 * row + VISUAL_ROW_START))
        )
        val () = bufn_set32(
            out,
            10 * row + VISUAL_ROW_FINISH,
            iadd(a, bufn_get32(out, 10 * row + VISUAL_ROW_FINISH))
        )
        val () = bufn_set32(out, 10 * row + VISUAL_ROW_LINE, line)
    in
        shift_rows(left - 1, out, row + 1, a, line)
    end

(* The row count of a result has no static bound (visual_shaped_add's face): the end of the span
   is the checked sum and product, and the reserve states it once. *)
fun shift_span{c,r,n:nat}(
    out: &BufN(c) >> BufN(c2),
    r: int(r),
    n: int(n),
    a: int,
    line: int
): #[c2:nat] void = let
    val () = bufn_reserve(out, g1int_mul(40, g1int_add(r, n)))
in
    shift_rows(n, out, r, a, line)
end

fun shift_rows_at{r,n:nat}(out: &Buf >> _, r: int(r), n: int(n), a: int, line: int): void = let
    val () = buf_index_var(out)
    val () = shift_span(out, r, n, a, line)
in
    buf_unindex_var(out)
end

(* Line record (first, count) of line l: words 2l and 2l + 1. The line of the face has no static
   bound, so the record's end is the checked product and sum; the reserve states it once. *)
fun shaped_note_in{c,l:nat}(
    index: &BufN(c) >> BufN(c2),
    line: int(l),
    first: int,
    count: int
): #[c2:nat] void = let
    val () = bufn_reserve(index, g1int_add(g1int_mul(8, line), 8))
    val () = bufn_set32(index, SHAPED_LINE_WORDS * line + SHAPED_LINE_FIRST, first)
in
    bufn_set32(index, SHAPED_LINE_WORDS * line + SHAPED_LINE_COUNT, count)
end

fun shaped_note_at{l:nat}(index: &Buf >> _, line: int(l), first: int, count: int): void = let
    val () = buf_index_var(index)
    val () = shaped_note_in(index, line, first, count)
in
    buf_unindex_var(index)
end

(* A negative line is rejected visibly: nothing is recorded, so the line keeps no result. *)
fun shaped_note(index: &Buf >> _, line: int, first: int, count: int): void = let
    val k = nat_gate(line)
in
    if k >= 0 then
        shaped_note_at(index, k, first, count)
    else
        println!("event=visual_shaped status=rejected reason=negative_line line=", line)
end

(* Line l of a document (l < DOC_LINE_MAX): its record's end 8l + 8 fits. *)
fun shaped_line_in{c,l:nat | l < DOC_LINE_MAX}(
    index: &BufN(c) >> BufN(c2),
    line: int(l)
): #[c2:nat] @(int, int) = let
    val () = bufn_reserve(index, 8 * line + 8)
in
    @(
        bufn_get32(index, SHAPED_LINE_WORDS * line + SHAPED_LINE_FIRST),
        bufn_get32(index, SHAPED_LINE_WORDS * line + SHAPED_LINE_COUNT)
    )
end

fun shaped_line{l:nat | l < DOC_LINE_MAX}(shaped: !VisualShaped, line: int(l)): @(int, int) = let
    val+ @VisualShaped(rows, index, paragraphs, count, order) = shaped
    val () = buf_index_var(index)
    val r = shaped_line_in(index, line)
    val () = buf_unindex_var(index)
    prval () = fold@(shaped)
in
    r
end

fun shaped_paragraph(
    paragraphs: !VisualParagraphs,
    line: int,
    a: int,
    paragraph: Option_vt(VisualParagraph)
): void =
    case+ paragraph of
    | ~None_vt() => ()
    | ~Some_vt(p) => let
            val+ ~VisualParagraph(analysis, base, length, bytes) = p
        in
            visual_paragraphs_put(
                paragraphs,
                line,
                VisualParagraph(analysis, iadd(base, a), length, bytes)
            )
        end

fun paragraph_drop(paragraph: Option_vt(VisualParagraph)): void =
    case+ paragraph of
    | ~None_vt() => ()
    | ~Some_vt(p) => visual_paragraph_dispose(p)

(* The n-th line added with rows is word n of the order. The count of the face has no static
   bound: the order's new length is the checked product and sum, and the reserve that holds it
   states 4 * n + 4 <= SZ_MAX for the caller. *)
fun shaped_order_put{n:nat}(
    order: &Buf >> _,
    n: int(n),
    line: int
): [4 * n + 4 <= SZ_MAX] void = let
    val length = g1int_add(g1int_mul(4, n), 4)
    val () = buf_index_var(order)
    val () = bufn_reserve(order, length)
    val () = bufn_set32(order, n, line)
    val () = bufn_set_len(order, length)
in
    buf_unindex_var(order)
end

(* The row count is a natural number (visual_shaped_add parsed it); the first new row is the
   current row total of the result table, a size over 40. *)
fun shaped_add_rows{n:nat}(
    shaped: &VisualShaped >> _,
    line: int,
    a: int,
    source: !Buf,
    first: int,
    count: int(n),
    paragraph: Option_vt(VisualParagraph)
): void = let
    val+ @VisualShaped(rows, index, paragraphs, lines, order) = shaped
    val start = buf_len(rows) / (VISUAL_ROW_WORDS * WORD32_BYTES)
    val at = buf_len(rows)
    val bytes = imul(imul(count, VISUAL_ROW_WORDS), WORD32_BYTES)
    val () = buf_ensure(rows, iadd(at, bytes))
    val () =
        buf_copy_range(rows, at, source, imul(imul(first, VISUAL_ROW_WORDS), WORD32_BYTES), bytes)
    val () = extend_to(rows, iadd(at, bytes))
    val () = shift_rows_at(rows, start, count, a, line)
    val () = shaped_note(index, line, start, count)
    val () = shaped_paragraph(paragraphs, line, a, paragraph)
    val () = shaped_order_put(order, lines, line)
    val () = lines := lines + 1
in
    fold@(shaped)
end

(* count < 0: the worker's row table filled up, so the line has no result (it stays pending). *)
implement visual_shaped_add(shaped, line, a, source, first, count, paragraph) = let
    val n = nat_gate(count)
in
    if n < 0 then
        paragraph_drop(paragraph)
    else
        shaped_add_rows(shaped, line, a, source, first, n, paragraph)
end

(* A document line (a natural number) has a record when its two words lie inside the index. *)
fun shaped_in_range{l:nat | l < DOC_LINE_MAX}(shaped: !VisualShaped, line: int(l)): bool = let
    val+ VisualShaped(rows, index, paragraphs, count, order) = shaped
in
    SHAPED_LINE_WORDS * line < buf_len(index) / WORD32_BYTES
end

fun shaped_has{l:nat | l < DOC_LINE_MAX}(shaped: !VisualShaped, line: int(l)): bool =
    if shaped_in_range(shaped, line) then let
        val pair = shaped_line(shaped, line)
    in
        ige(pair.1, 0)
    end else
        false

fun take_shaped{l:nat | l < DOC_LINE_MAX}(
    rows: &VisualRows >> VisualRows,
    shaped: !VisualShaped,
    line: int(l)
): void = let
    val line_rec = shaped_line(shaped, line)
    val first = line_rec.0
    val rowcount = line_rec.1
    val () = visual_rows_close_line(rows, line)
    val+ VisualShaped(source, index, paragraphs, count, order) = shaped
    val+ ~VisualRows(t, m, l, data0, n, k, plans) = rows
    var data: Buf = data0
    val row_bytes = VISUAL_ROW_WORDS * WORD32_BYTES
    val () = buf_ensure(data, imul(iadd(n, rowcount), row_bytes))
    val () = buf_copy_range(
        data,
        imul(n, row_bytes),
        source,
        imul(first, row_bytes),
        imul(rowcount, row_bytes)
    )
    val paragraph = visual_paragraphs_take(paragraphs, line)
    val () =
        case+ paragraph of
        | ~None_vt() => ()
        | ~Some_vt(p) => visual_paragraph_put(plans, line, p)
in
    rows := VisualRows(t, m, l, data, iadd(n, rowcount), k, plans)
end

(* The lines nlines - left .. nlines - 1 are left; `count` lines were taken so far (at most the
   lines visited), the first and the last of them `first` and `last`. *)
fun apply_lines{N,l,c:nat | l <= N; c + l <= N; N <= DOC_LINE_MAX} .<l>. (
    left: int(l),
    nlines: int(N),
    rows: &VisualRows >> VisualRows,
    old_lines: &Buf >> _,
    old_data: &Buf >> _,
    old_slots: !VisualPlans,
    old_n: int,
    shaped: !VisualShaped,
    count: int(c),
    first: int,
    last: int
): VisualWrapped =
    if left = 0 then let
        val () = close_lines(rows, nlines)
    in
        @{count = count, first = first, last = last}
    end else let
        val line = nlines - left
        val chosen =
            old_line_pending(old_lines, old_data, old_n, line) andalso shaped_has(shaped, line)
    in
        if chosen then let
            val () = take_shaped(rows, shaped, line)
        in
            apply_lines(
                left - 1,
                nlines,
                rows,
                old_lines,
                old_data,
                old_slots,
                old_n,
                shaped,
                count + 1,
                if count = 0 then line else first,
                line
            )
        end else let
            val () = copy_line(rows, old_lines, old_data, old_slots, line)
        in
            apply_lines(
                left - 1,
                nlines,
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
fun line_taken{nD1,tD1:nat}(d: !DocOf(nD1, tD1), rows: !VisualRows, line: int): bool =
    if ilt(line, 0) orelse ige(line, doc_nlines(d)) then
        false
    else (
        case+ visual_rows_line_pending(rows, line) of
        | LinePending() => true
        | LineSettled() => false
        | LineOutsideTable() => false
    )

(* Words i..n-1 of the order are the result lines not yet looked at. *)
fun takes_from{nD1,tD1:nat}{n,c,i:nat | i <= n; 4 * n <= c; c <= SZ_MAX} .<n-i>. (
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    order: !BufN(c),
    n: int(n),
    i: int(i)
): bool =
    if i >= n then
        false
    else if line_taken(d, rows, bufn_get32(order, i)) then
        true
    else
        takes_from(d, rows, order, n, i + 1)

(* The count of the face has no static bound: the order's length is the checked product. *)
fun order_takes{nD1,tD1:nat}{n:nat}(
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    order: &Buf >> _,
    n: int(n)
): bool = let
    val () = buf_index_var(order)
    val () = bufn_reserve(order, g1int_mul(4, n))
    val taken = takes_from(d, rows, order, n, 0)
in
    buf_unindex_var(order);
    taken
end

(* Whether any result line lands on a pending line: O(result lines), no row is read. *)
fun shaped_takes{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    shaped: !VisualShaped
): bool = let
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
implement visual_wrap_apply(d, rows, shaped) = let
    val nothing = no_lines()
in
    if ile(visual_rows_pending(rows), 0) orelse ile(visual_shaped_count(shaped), 0) then
        nothing
    else if not(shaped_takes(d, rows, shaped)) then
        nothing
    else let
        val before = visual_rows_pending(rows)
        val+ ~VisualRows(t, m, old_lines0, old_data0, n, k, plans0) = rows
        var old_lines: Buf = old_lines0
        var old_data: Buf = old_data0
        var plans: VisualPlans = plans0
        val old_slots = visual_plans_detach(plans)
        var fresh_lines = line_table_copy(old_lines)
        var target = VisualRows(
            t,
            m,
            fresh_lines,
            buf_make(imax(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES, buf_cap(old_data))),
            0,
            k,
            plans
        )
        val nlines = doc_nlines(d)
        val wrapped = apply_lines(
            nlines,
            nlines,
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
        val () = buf_free(old_data)
        val () = rows := target
    in
        wrapped
    end
end
