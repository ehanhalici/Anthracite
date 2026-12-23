staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/work_tally.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "core_render/render.sats"
staload "ui_workspace/common/ui_common.sats"

(* Inclusive source-line range. The first line is a line index or the line count (a range that
   starts after the last line is empty); the last may lie past the last line, and ~1 leaves the
   range empty. *)
typedef VisualLineRange = @{
    first = DocLineCount,
    last = intGte(~1)
}

(* Per-row font size and vertical metrics of one source line. *)
typedef VisualRowStyle = @{
    px = RowFontPx,
    height = PxSumNat,
    ascent = PxSumNat,
    top = PxSumNat
}

(* Shaping inputs of one projected source line [a,b); shaped=false for lines
   that get one trivial row (empty or outside the view range). mapped=false: the line
   start or end lies outside the projection map; no row can be made for it (a,b are not meaningful). *)
typedef VisualLineInput = [a,b:nat | a <= b; b <= SZ_MAX] @{
    line = DocLine,
    a = int(a),
    b = int(b),
    target = Nat,
    style = VisualRowStyle,
    shaped = bool,
    mapped = bool
}

(* Rows shaped away from the document (worker threads), indexed by source
   line: the first u places of a row column (absolute projected offsets), per line
   first row and row count (count ~1 = no result), paragraph analyses, the n
   lines recorded and those lines in the order they were recorded (the first n of the order's m
   places). *)
datavtype VisualShaped =
    {l:addr}{n,m:nat | n <= m; 1 <= m; m <= SZ_MAX}{c,u:nat |
        u <= c;
        c <= VISUAL_ROW_MAX_S
    } VisualShaped of (
        RowColumn(c),
        int(u),
        Buf,
        VisualParagraphs,
        int(n),
        arrayptr(DocLine, l, m),
        int(m)
    )

(* Lines shaped (visual_wrap_lines) or taken (visual_wrap_apply) by one splice; first > last when
   count = 0. A splice rebuilds the row table only when count > 0, and the rebuilt row data does
   not carry the visual node index kept after the rows (doc_visual_index): whenever count > 0 the
   caller marks first..last (doc_layout_mark_rows), so the next layout rebuilds the index. *)
typedef VisualWrappedOf(c:int,f:int,l:int) = @{
    count = int(c),
    first = int(f),
    last = int(l)
}

typedef VisualWrapped =
    [c:nat;
        f,l:int |
        c <= DOC_LINE_MAX;
        c == 0 || (0 <= f && f <= l && l < DOC_LINE_MAX)
    ] VisualWrappedOf(c, f, l)

(* What a splice that shaped or took no line answers. *)
fun visual_wrapped_none():<> VisualWrappedOf(0, 0, ~1)

(* How many lines one splice may shape: its first chosen line always, then while fewer than
   this many were shaped. A frame's background share is a small quota (the shell's frame loop
   carries the rest to the next frame); the document's line count is no limit at all (a splice
   shapes at most one line per line of the document). *)
typedef WrapBudget = [q:nat] int(q)

(* The line a viewport is measured from: a line of the document (or the place past its last), or
   ~1 for the top of the document. *)
typedef AnchorLine = [l:int | ~1 <= l; l <= DOC_LINE_MAX] int(l)

(* Viewport in document coordinates: top = line_y(anchorLine) + offset (anchorLine < 0: top = offset). *)
typedef VisualViewport = @{
    anchorLine = AnchorLine,
    offset = DocYD,
    height = WindowH
}

(* Every line exact (embedded documents, callers without a viewport). *)
fun visual_layout_prepare{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode
):<1> void
(* Rows for a query between an edit and the next frame (the stored rows are
   stale): rebuild them with the stored width and projection, shaping the lines
   around the caret. False only when the document was never laid out. *)
fun visual_layout_refresh{nD1,tD1:nat}(f: !Font, r: !Rend, d: !DocOf(nD1, tD1)):<1> bool
(* Visible-first: on a stale key, rebuild rows with placeholders only (no shaping). *)
fun visual_layout_prepare_deferred{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode
):<1> void
(* Shapes every pending line in range; marks the shaped lines dirty so the next layout is
   incremental. Returns lines shaped. *)
fun visual_layout_wrap_range{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode,
    range: VisualLineRange
):<1> [n:nat] int(n)
(* Deferred rows, then layout + shape the viewport band until it is exact. Returns layout height. *)
fun visual_layout_prepare_band{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode,
    lh: PxSumNat,
    view: VisualViewport
):<1> DocPx
(* One background step: shapes at most quota pending lines (the first one always) below, then
   above the viewport band, and returns how many it shaped; with worker threads it splices what
   they finished and queues more instead (0 shaped here). Lines still pending afterwards
   (visual_layout_pending > 0) are the next step's work: the step reads no clock, the shell
   sizes the quota and decides when it runs again. *)
fn visual_layout_background{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode,
    view: VisualViewport,
    quota: WrapBudget
):<1> [n:nat | n <= DOC_LINE_MAX + DOC_LINE_MAX] int(n)
(* Lines still holding a placeholder row; 0 when no rows are stored. *)
fun visual_layout_pending{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> [n:nat] int(n)
fun visual_layout_key{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode
):<1> VisualKey
(* The rows of d projected under key; notes holds what the projection rejected, in the order met
   (the caller hands it to its Font with font_report, or logs it, core_runtime/work_publish.sats). *)
fun visual_projection_make{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    key: VisualKey,
    notes: &WorkReports? >> WorkReports
):<1> VisualRows
fun visual_wrap_fill{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows
):<1> void

(* How a build fills a shaped line: its rows shaped now (RowsExact), or one placeholder row
   (VISUAL_ROW_PENDING_WIDTH) that a later step shapes (RowsDeferred,
   visual_layout_prepare_deferred). *)
datatype RowsFill =
      RowsExact
    | RowsDeferred

fun visual_wrap_build{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    fill: RowsFill
):<1> void
(* Rows of a new build that reuse a previous build of the same document under the same width,
   faces and projection (visual_layout_prepare_deferred): a shaped line whose wrap target,
   style and projected bytes equal those of the old line at the same index, or
   (old lines - new lines) further, takes the old rows (offsets moved, line renumbered) and
   paragraph analysis and, when it got the same number of rows, its rows' plans (moved to the
   new row indices); any other shaped line gets a placeholder. Shapes nothing; `old` is left
   to dispose. *)
fun visual_wrap_carry{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    old: !VisualRows
):<1> void
fun visual_wrap_lines{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    range: VisualLineRange,
    budget: WrapBudget
):<1> VisualWrapped
fun visual_wrap_line_input{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    line: DocLine,
    cur: &natLte(nD1) >> _
):<1> VisualLineInput
(* Shapes one projected line held alone in `text` (offsets 0..its length) without
   any document: appends its rows to `out` (offsets relative to the line,
   line field 0) and returns its paragraph analysis. Used by workers.
   complete=false: the row table filled up; nothing was appended to `out`. *)
fun visual_wrap_segment(
    f: !Font,
    text: !Buf,
    target: Nat,
    style: VisualRowStyle,
    out: &Buf >> _,
    complete: &bool >> _
):<1> Option_vt(VisualParagraph)
(* The rows of a text of one line held without a document, in a column of this width and in the
   font's size, for visual_rows_find / visual_rows_at and visual_plan_paint / visual_plan_query
   (offsets are the text's). An empty text has no rows, and rows beyond
   VISUAL_ROW_MAX_COUNT are left out; the caller disposes them. *)
fun visual_text_rows(f: !Font, text: !Buf, width: PxPos):<1> VisualRows
(* lines: the document's line count (doc_nlines). *)
fun visual_shaped_make(lines: DocLineCount):<1> VisualShaped
fun visual_shaped_dispose(shaped: VisualShaped):<1> void
fun visual_shaped_count(shaped: !VisualShaped):<> [n:nat] int(n)
(* Records the rows first .. first + count - 1 of `rows` (relative to `a`) and the paragraph of
   `line`. count ~1: the worker's row table filled up, so the line has no result (it stays
   pending). *)
fun visual_shaped_add(
    f: !Font,
    shaped: &VisualShaped >> _,
    line: DocLine,
    a: Sz,
    rows: !Buf,
    first: Nat,
    count: intGte(~1),
    paragraph: Option_vt(VisualParagraph)
):<1> void
(* A result whose words name no line, no position or no rows is rejected visibly: the line keeps no
   result. *)
fun visual_shaped_reject(
    f: !Font,
    reason: string,
    line: int,
    paragraph: Option_vt(VisualParagraph)
):<1> void
(* Splice: pending lines that have shaped rows take them; the rest are copied. The table is
   rebuilt only when a line takes rows (count > 0; the caller marks first..last): when every
   result is for a settled line the rows, with the visual node index after them, stay. *)
fun visual_wrap_apply{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    shaped: &VisualShaped >> _
):<1> VisualWrapped
