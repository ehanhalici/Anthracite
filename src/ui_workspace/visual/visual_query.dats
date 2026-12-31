#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "foundation/quotient.hats"
#include "foundation/doc_pixel_ops.hats"
staload "mem.sats"
staload "foundation/pixel.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/resources/font_hit.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/visual/visual_query.sats"
staload "ui_workspace/visual/visual_plan.sats"

(* The bound before lo: lo - 1, and 0 when lo is the first position (an empty prefix has no position before it). *)
fn bound_before{l:nat}(lo: int(l)):<> [r:nat | r < l || r == 0] int(r) =
    if lo >= 1 then lo - 1 else 0

(* The binary searches below halve [lo, hi) each step: hi - lo is the measure. Their upper ends
   are a text length + 1 or a line count, so every bound stays below SZ_MAX + 1. *)
fun source{lo,hi:nat | lo <= hi; hi <= SZ_MAX + 1} .<hi-lo>. (
    rows: !VisualRows,
    value: Nat,
    lo: int(lo),
    hi: int(hi)
):<1> [r:nat | r < hi || r == 0] int(r) =
    if lo >= hi then
        bound_before(lo)
    else let
        val mid = lo + (hi - lo) / 2
        val @{found = ok, at = at} = visual_rows_offset(rows, mid)
    in
        if not(ok) then
            bound_before(lo)
        else if at <= value then
            source(rows, value, mid + 1, hi)
        else
            source(rows, value, lo, mid)
    end

implement visual_row_top(d, row) =
    doc_line_top(d, row.line) + (llint_of_int(row.top) + docpx_rows(row.ordinal, row.height))

(* The point of the projected position `place` (the top left of the text when it is not found). *)
fn caret{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    place: WordBelow(SZ_MAX + 1),
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    scratch: &Buf >> _
):<1> VisualPoint = let
    val @{found = ok_at, at = at} = place
    val @{found = ok_i, at = i} = visual_rows_find(rows, at)
    val @(ok_row, row) = visual_rows_at(rows, i)
in
    if not(ok_at andalso ok_i andalso ok_row) then
        @{x = colx, y = oy}
    else let
        val () = font_set_px_of(f, row.px)
        (* clamp: a caret before its row stands at the row's start *)
        val into = max(0, at - row.start)
        val hit = visual_plan_query(f, rows, i, colx, QueryCaret(into), scratch)
    in
        @{x = hit.base + hit.value, y = docpx_window(oy, visual_row_top(d, row), scroll)}
    end
end

fn fixed_caret{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    place: WordBelow(SZ_MAX + 1),
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    scratch: &Buf >> _
):<1> VisualPoint = let
    val old = font_get_px(f)
    val point = caret(f, d, rows, place, colx, oy, scroll, scratch)
    val () = font_set_px_of(f, old)
in
    point
end

implement visual_caret_point(f, d, colx, oy, scroll, scratch) = let
    val state = doc_visual_take(d)
    val result =
        case+ state of
        | None_vt() => @{x = colx, y = oy}
        | Some_vt(rows) => let
                val place = visual_rows_offset(rows, doc_caret(d))
            in
                fixed_caret(f, d, rows, place, colx, oy, scroll, scratch)
            end
    val () = doc_visual_put(d, state)
in
    result
end

fn row_span_at{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    offset: Sz
):<1> VisualRowSpan = let
    val @{found = ok_at, at = at} = visual_rows_offset(rows, offset)
    val @{found = ok_i, at = i} = visual_rows_find(rows, at)
    val @(ok_row, row) = visual_rows_at(rows, i)
in
    if not(ok_at andalso ok_i andalso ok_row) then
        @{found = false, line = 0, y = 0LL, height = 0}
    else let
        val y = visual_row_top(d, row)
        val height = row.height
    in
        @{found = true, line = row.line, y = y, height = height}
    end
end

implement visual_offset_row(d, offset) = let
    val state = doc_visual_take(d)
    val result =
        case+ state of
        | None_vt() => @{found = false, line = 0, y = 0LL, height = 0}
        | Some_vt(rows) => row_span_at(d, rows, offset)
    val () = doc_visual_put(d, state)
in
    result
end

implement visual_caret_row(d) = visual_offset_row(d, doc_caret(d))

(* row: a row of the document, the caret's. *)
fn beside{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    row: VisualRow,
    side: RowBeside
):<1> DocYD =
    case+ side of
    | RowAbove() =>
        if row.ordinal > 0 then
            visual_row_top(d, row) - 1LL
        else
            doc_line_top(d, row.line) - 1LL
    | RowBelow() => let
            val @{found = _, at = count} = visual_rows_count(rows, row.line)
        in
            if row.ordinal + 1 < count then
                doc_line_top(d, row.line)
                    + (llint_of_int(row.top) + docpx_rows(row.ordinal + 1, row.height))
            else
                doc_line_top(d, row.line) + doc_line_extent(d, row.line)
        end

implement visual_row_beside(d, side) = let
    val state = doc_visual_take(d)
    val result = (
        case+ state of
        | None_vt() => 0LL
        | Some_vt(rows) => let
                val @{found = _, at = at} = visual_rows_offset(rows, doc_caret(d))
                val @{found = _, at = i} = visual_rows_find(rows, at)
                val @(ok, row) = visual_rows_at(rows, i)
            in
                if ok then beside(d, rows, row, side) else 0LL
            end
    ): DocYD
    val () = doc_visual_put(d, state)
in
    result
end

implement visual_offset_point(f, d, offset, colx, oy, scroll, scratch) = let
    val state = doc_visual_take(d)
    val result =
        case+ state of
        | None_vt() => @{x = colx, y = oy}
        | Some_vt(rows) => let
                val place = visual_rows_offset(rows, offset)
            in
                fixed_caret(f, d, rows, place, colx, oy, scroll, scratch)
            end
    val () = doc_visual_put(d, state)
in
    result
end

fun line{nD1,tD1:nat}{v:int}{lo,hi:nat | lo <= hi; hi <= SZ_MAX + 1} .<hi-lo>. (
    d: !DocOf(nD1, tD1),
    y: llint(v),
    lo: int(lo),
    hi: int(hi)
):<1> [r:nat | r <= hi] int(r) =
    if lo >= hi then
        bound_before(lo)
    else let
        val mid = lo + (hi - lo) / 2
    in
        if doc_line_top(d, mid) <= y then
            line(d, y, mid + 1, hi)
        else
            line(d, y, lo, mid)
    end

(* Which of a line's rows, each step high, lies rel pixels below the top of the first one. *)
fn row_under{v:int}{h:pos}{n:int | ~SZ_MAX <= n; n <= SZ_MAX}(
    rel: llint(v),
    step: int(h),
    rows: int(n)
):<> [o:int | o < n; n - 1 <= o || 0 <= o] int(o) = let
    val last = rows - 1
in
    (* clamp: a click above the first row of its line (y above the document top) lands on the first row *)
    if rel <= 0LL then
        min(last, 0)
    else let
        prval () = quotient_le{v,h}()
        val ordinal = rel / llint_of_int(step)
    in
        if ordinal < llint_of_int(last) then
            int_of_llint(ordinal)
        else
            last
    end
end

(* at: the click's x; yy: its y in the document (a window point less the text's top,
   scrolled). *)
fn click{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    at: VisualQuery,
    yy: DocViewY,
    colx: ColX,
    scratch: &Buf >> _
):<1> DocPos = let
    val li = line(d, yy, 0, doc_nlines(d))
    val @{found = ok_first, at = base_i} = visual_rows_first(rows, li)
    val @(ok_row0, row0) = visual_rows_at(rows, base_i)
    val rel_y = yy - doc_line_top(d, li) - llint_of_int(row0.top)
    val @{found = ok_count, at = line_rows} = visual_rows_count(rows, li)
    val index = base_i + row_under(rel_y, max(1, row0.height), line_rows)
in
    if not(ok_first andalso ok_row0 andalso ok_count) then
        0
    else if index < 0 then
        0
    else let
        val @(ok_row, row) = visual_rows_at(rows, index)
    in
        if ok_row then let
            val () = font_set_px_of(f, row.px)
            val hit = visual_plan_query(f, rows, index, colx, at, scratch)
        in
            source(rows, row.start + hit.value, 0, doc_text_len(d) + 1)
        end else
            0
    end
end

fn fixed_click{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    at: VisualQuery,
    yy: DocViewY,
    colx: ColX,
    scratch: &Buf >> _
):<1> DocPos = let
    val old = font_get_px(f)
    val result = click(f, d, rows, at, yy, colx, scratch)
    val () = font_set_px_of(f, old)
in
    result
end

implement visual_click_source(f, d, x, y, colx, oy, scroll, scratch) = let
    val yy = llint_of_int(y) - llint_of_int(oy) + scroll
    val state = doc_visual_take(d)
    val result =
        case+ state of
        | None_vt() => 0
        | Some_vt(rows) => fixed_click(f, d, rows, QueryClick(x), yy, colx, scratch)
    val () = doc_visual_put(d, state)
in
    result
end
