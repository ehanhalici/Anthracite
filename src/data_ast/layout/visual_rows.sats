staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/mem_bytes.sats"
staload "foundation/pixel.sats"
staload "data_ast/document/doc.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"

macdef VISUAL_ROW_WORDS = 10
macdef VISUAL_ROW_START = 0
macdef VISUAL_ROW_FINISH = 1
macdef VISUAL_ROW_WIDTH = 2
macdef VISUAL_ROW_LINE = 3
macdef VISUAL_ROW_ORDINAL = 4
macdef VISUAL_ROW_PX = 5
macdef VISUAL_ROW_HEIGHT = 6
macdef VISUAL_ROW_ASCENT = 7
macdef VISUAL_ROW_TOP = 8
macdef VISUAL_ROW_INDENT = 9
(* 40 bytes per row: 40 * VISUAL_ROW_MAX_COUNT stays below 2^31 (int32 byte offsets). *)
macdef VISUAL_ROW_MAX_COUNT = 53687091

stadef VISUAL_ROW_MAX_S = 53687091

(* The first value past the row indices (the row table never holds VISUAL_ROW_MAX_COUNT + 1 rows). *)
macdef VISUAL_ROW_INDEX_BOUND = 53687092

stadef VISUAL_ROW_INDEX_BOUND_S = 53687092

(* A count of rows, or the index of one: 10 words and 40 bytes a row still fit an int. *)
typedef RowCount = [n:nat | n <= VISUAL_ROW_MAX_S] int(n)
(* The index of a row: every table of rows is smaller than this bound, so 40 * row fits an int. *)
typedef RowIndex = [i:nat | i < VISUAL_ROW_INDEX_BOUND_S] int(i)
(* The rows between two line words of the table. *)
typedef RowGap = [v:int | ~VISUAL_ROW_MAX_S <= v; v <= VISUAL_ROW_MAX_S] int(v)

(* A stored word read flat (no box): found => the word; not found => 0. *)
typedef WordRead = [b:bool][v:int | b || v == 0] @{
    found = bool(b),
    value = int(v)
}

(* Flat table reads (no box; these run per row and per line): a word read as a value below m
   (found => the value; not found => 0) and the rows of a line (found => the gap of its two line
   words; not found => 0). *)
typedef WordBelow(m:int) = [b:bool][v:nat | v < m; b || v == 0] @{
    found = bool(b),
    at = int(v)
}

typedef RowGapRead = [b:bool][v:int | ~VISUAL_ROW_MAX_S <= v; v <= VISUAL_ROW_MAX_S; b || v == 0] @{
    found = bool(b),
    at = int(v)
}

(* Row plans kept per document (row index mod entries, tagged by row): large,
   since RAM is cheap and a kept plan saves reshaping the row on every revisit;
   bounded by VISUAL_ROW_PLAN_BUDGET_BYTES of plan memory. *)
macdef VISUAL_ROW_PLAN_CACHE_ENTRIES = 4096

stadef VISUAL_ROW_PLAN_SLOTS = 4096

macdef VISUAL_ROW_PLAN_BUDGET_BYTES = 67108864LL
(* A line that has not been shaped yet holds one placeholder row covering the
   whole line with this width. Layout estimates its height (doc_visual_line_rows
   reports 0); visual_layout_prepare_band wraps it before it becomes visible. A macdef expands
   with this file's names, so the minus is the proven arith_neg, not the checked unary ~. *)
macdef VISUAL_ROW_PENDING_WIDTH = arith_neg(1)

datatype VisualProjection =
      VisualSource
    | VisualRendered

(* The font size of a row, and the line height of a document in pixels: the greater of the pane's
   line height and the face's (font_pane_document_line_px). A height times a size fits an int, and
   a heading at most doubles it. *)
stadef ROW_PX_MAX = 96
stadef ROW_LINE_PX_MAX = 20000000

typedef RowFontPx = [p:nat | p <= ROW_PX_MAX] int(p)
typedef RowLinePx = [h:nat | h <= ROW_LINE_PX_MAX] int(h)

typedef VisualKey = @{
    version = DocCounter,
    width = PxNat,
    px = RowFontPx,
    height = RowLinePx,
    ascent = PxNat,
    primary = FaceIdRead,
    fallback = FaceIdRead,
    symbol = FaceIdRead,
    emoji = FaceIdRead,
    primaryGeneration = Nat,
    fallbackGeneration = Nat,
    symbolGeneration = Nat,
    emojiGeneration = Nat,
    projection = VisualProjection,
    sourceStart = DocPos,
    sourceFinish = DocPos,
    rawStart = RawFirst,
    rawFinish = RawLast,
    build = int
}

(* The pixels of a run of text, rounded up: a run measures an int of 26.6 units. *)
stadef ROW_WIDTH_MAX = 33554432

typedef RowPixels = [w:nat | w <= ROW_WIDTH_MAX] int(w)
(* The width of a row in pixels, or VISUAL_ROW_PENDING_WIDTH. *)
typedef RowWidth = [w:int | ~1 <= w; w <= ROW_WIDTH_MAX] int(w)

(* `build` identifies one VisualRows construction (not compared by visual_rows_matches):
   results shaped by workers for an older build are discarded. *)
(* indent: pixels between the column's leading edge and the row (the left edge, or the right
   edge of a right-to-left row): the hanging indent of a continuation row of a wrapped line that
   starts with blanks (the width of those blanks), 0 for every first row and for unwrapped lines. *)
typedef VisualRow = @{
    start = Sz,
    finish = Sz,
    width = RowWidth,
    line = DocLine,
    ordinal = Sz,
    px = RowFontPx,
    height = PxSumNat,
    ascent = PxSumNat,
    top = PxSumNat,
    indent = RowPixels
}

datavtype VisualPlanSlot =
      VisualPlanEmpty
    | VisualPlanOwned of (RowIndex, FontSpanLayout, MemBytes)

datavtype VisualParagraph =
    VisualParagraph of (NativeTextAnalysis, Sz, Sz, MemBytes)

vtypedef VisualParagraphSlot = Option_vt(VisualParagraph)

datavtype VisualParagraphs =
    {n:nat | n <= SZ_MAX}{l:addr} VisualParagraphs of (
        array_v(VisualParagraphSlot, l, n), mfree_gc_v(l) | ptr(l),
        int(n),
        MemBytes
    )

datavtype VisualPlans =
    {n:nat | n <= VISUAL_ROW_PLAN_SLOTS}{l:addr} VisualPlans of (
        array_v(VisualPlanSlot, l, n), mfree_gc_v(l) | ptr(l),
        int(n),
        VisualParagraphs,
        MemBytes
    )

(* text, map, line table, row data, row count, key, plans: the row data holds the n records of
   VISUAL_ROW_WORDS words (40 * n bytes) inside its capacity c, so a record read or a copy of a
   range of records is proven (no capacity is tested at run time). *)
datavtype VisualRows =
    {c,n:nat | 40 * n <= c; c <= SZ_MAX} VisualRows of (
        Buf,
        Buf,
        Buf,
        BufN(c),
        int(n),
        VisualKey,
        VisualPlans
    )

(* count slots, at most VISUAL_ROW_PLAN_SLOTS; lines is a line count of a document, so its
   paragraph table is made with a slot per line. *)
fun visual_plans_make{c:nat | c <= VISUAL_ROW_PLAN_SLOTS}(
    count: int(c),
    lines: DocLineCount
):<1> VisualPlans
fun visual_plans_take(plans: !VisualPlans, row: RowIndex):<1> Option_vt(FontSpanLayout)
fun visual_plans_put(plans: !VisualPlans, row: RowIndex, layout: FontSpanLayout):<1> void
(* Hit path without boxes: lend moves the row's VisualPlanOwned box out of its slot
   (VisualPlanEmpty when the slot holds another row or nothing; a stale plan is
   disposed), the caller reads the layout in place, and return puts the same box
   back into the slot of the row it names (disposed when over the byte budget). *)
fun visual_plans_lend(plans: !VisualPlans, row: RowIndex):<1> VisualPlanSlot
fun visual_plans_return(plans: !VisualPlans, slot: VisualPlanSlot):<1> void
fun visual_plan_slot_release(slot: VisualPlanSlot):<1> void
fun visual_plans_dispose(plans: VisualPlans):<1> void
fun visual_plans_bytes(plans: !VisualPlans):<1> MemBytes
(* A slot per line of a document. *)
fun visual_paragraphs_make(count: DocLineCount):<1> VisualParagraphs
fun visual_paragraphs_dispose(paragraphs: VisualParagraphs):<1> void
fun visual_paragraphs_take(
    paragraphs: !VisualParagraphs,
    line: DocLine
):<1> Option_vt(VisualParagraph)
fun visual_paragraphs_put(
    paragraphs: !VisualParagraphs,
    line: DocLine,
    paragraph: VisualParagraph
):<1> void
fun visual_paragraph_take(plans: !VisualPlans, line: DocLine):<1> Option_vt(VisualParagraph)
fun visual_paragraph_put(plans: !VisualPlans, line: DocLine, paragraph: VisualParagraph):<1> void
fun visual_paragraph_dispose(paragraph: VisualParagraph):<1> void
fun visual_paragraph_drop(paragraph: Option_vt(VisualParagraph)):<1> void
fun visual_rows_dispose(rows: VisualRows):<1> void
fun visual_rows_matches(rows: !VisualRows, key: VisualKey):<1> bool
fun visual_key_context_matches(a: VisualKey, b: VisualKey):<1> bool
(* Table reads parse the caller's index once against the table's own size:
   found with the value v, or not found when the index is not in the table (no row, line or
   source position of these rows); the caller handles the miss. A stored word that is not a value
   of its type (no writer stores one) is a miss as well. *)
fun visual_rows_count(rows: !VisualRows, line: DocLineCount):<1> RowGapRead
(* The table is a Buf, so an index it holds is a RowIndex. *)
fun visual_rows_at{i:nat}(
    rows: !VisualRows,
    index: int(i)
):<1> [b:bool | ~b || i < VISUAL_ROW_INDEX_BOUND_S] @(bool(b), VisualRow)
(* source: a position of the document text; ~1 (no position) and one past the text are misses. *)
fun visual_rows_offset(rows: !VisualRows, source: intGte(~1)):<1> WordBelow(SZ_MAX + 1)
(* Line table: word `line` is the first row of that line. close_line stores the current row count there. *)
fun visual_rows_first(rows: !VisualRows, line: DocLineCount):<1> WordBelow(VISUAL_ROW_INDEX_BOUND_S)
fun visual_rows_close_line(rows: !VisualRows, line: DocLineCount):<1> void
(* false: the table has no rows. *)
fun visual_rows_find(rows: !VisualRows, offset: Nat):<1> WordBelow(VISUAL_ROW_INDEX_BOUND_S)
(* False: the table already holds VISUAL_ROW_MAX_COUNT rows and the row was not stored. *)
fun visual_rows_append(rows: &VisualRows >> VisualRows, row: VisualRow):<1> bool

(* LinePending: the line holds a placeholder row; LineSettled: it holds its rows;
   LineOutsideTable: the line (or its row data) is not in the tables, the caller stops. *)
datatype LinePending =
      LinePending
    | LineSettled
    | LineOutsideTable

fun visual_rows_line_pending(rows: !VisualRows, line: DocLineCount):<> LinePending
(* The same test on the detached line table and row data of n rows (a splice source). *)
fun visual_lines_pending{c,n:nat | 40 * n <= c; c <= SZ_MAX}(
    lines: &Buf >> _,
    data: !BufN(c),
    n: int(n),
    line: DocLineCount
):<> LinePending

(* Line table (visual_projection_make): word l (l <= lines) is the first row of line l, word
   lines + 1 + l is the wrap target line l was shaped for (VISUAL_LINE_TARGET_NONE: the line
   is not shaped), the last word is the pending-line count. A rebuild compares the target, the
   style and the projected bytes of a line before it carries the line's rows. *)
macdef VISUAL_LINE_TARGET_NONE = arith_neg(1)

(* The width a line is wrapped to, or VISUAL_LINE_TARGET_NONE. *)
typedef LineTarget = [t:int | t >= ~1] int(t)

(* The lines of the table (0 for a table without target words). *)
fun visual_rows_lines(rows: !VisualRows):<!wrt> DocLineCount
(* Not found for a line outside the table. *)
fun visual_rows_target(rows: !VisualRows, line: DocLine):<1> WordRead
(* A line outside the table is rejected visibly and nothing is stored. *)
fun visual_rows_set_target(rows: !VisualRows, line: DocLine, target: LineTarget):<1> void
(* visual_key_context_matches without the raw (caret) lines and the view range: rows built
   under a and b may share a line's rows when that line's own inputs are equal (the range only
   decides whether a line is shaped, which its stored target records). *)
fun visual_key_carry_matches(a: VisualKey, b: VisualKey):<1> bool
(* Pending-line count lives in the last word of the line table (see visual_projection_make). *)
fun visual_rows_pending(rows: !VisualRows):<1> [n:nat] int(n)
fun visual_rows_set_pending(rows: !VisualRows, count: Nat):<1> void
(* `settled` of the `before` pending lines are settled. More than were pending are rejected
   visibly and the stored count stays. *)
fun visual_rows_settle(rows: !VisualRows, before: Nat, settled: Nat):<1> void
(* The plan slots move into the result (which holds no paragraphs); `plans` keeps its paragraph
   analyses and gets empty slots of the same count. A splice moves the plans of the rows it copies
   from the result to their new row index, so no plan is kept under an index that changed. *)
fun visual_plans_detach(plans: &VisualPlans >> VisualPlans):<1> VisualPlans
