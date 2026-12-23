staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/mem_bytes.sats"
staload "foundation/pixel.sats"
staload "data_ast/document/doc.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"

(* The words of a row record (row_words_append): start, finish, width, line, ordinal, px, height,
   ascent, top, indent. *)
macdef VISUAL_ROW_WORDS = 10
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
   (found => the value; not found => 0) and the rows of a line (found => the gap of its two
   places; not found => 0). *)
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
    build = Nat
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

(* The width a line is wrapped to, or VISUAL_LINE_TARGET_NONE. *)
typedef LineTarget = [t:int | t >= ~1] int(t)

(* The place of a line: its first row, the first row it had before the splice being made
   (visual_rows_splice_begin), and the wrap target it was shaped for. *)
typedef LinePlace = @{
    first = RowIndex,
    before = RowIndex,
    target = LineTarget
}

(* A place per line and one after the last line (its first row is the row count), and the count of
   the lines that wait to be shaped. *)
datavtype RowLines =
    {p:pos | p <= DOC_LINE_MAX + 1}{l:addr} ROW_LINES of (arrayptr(LinePlace, l, p), int(p), Nat)

(* The visual node index (doc_visual_index): the bottoms of the first k nodes, in room for b. *)
datavtype NodeBottoms =
    | BottomsNone of ()
    | {k,b:nat | k <= b; b <= DOC_NODE_MAX}{l:addr} BOTTOMS of (arrayptr(Nat, l, b), int(b), int(k))

(* Room for c rows, typed, so a row is read with no check; and the node index made of them. *)
datavtype RowColumn(int) =
    {c:nat | c <= VISUAL_ROW_MAX_S}{l:addr} ROW_COLUMN(c) of (
        arrayptr(VisualRow, l, c),
        int(c),
        NodeBottoms
    )

(* text, map, line table, row data, row count, key, plans: the row data holds the n rows inside its
   room c, so a row read or a copy of a range of rows is proven. *)
datavtype VisualRows =
    {c,n:nat | n <= c; c <= VISUAL_ROW_MAX_S} VisualRows of (
        Buf,
        Buf,
        RowLines,
        RowColumn(c),
        int(n),
        VisualKey,
        VisualPlans
    )

(* The table of n lines, no line opened. *)
fun row_lines_make(n: DocLineCount):<1> RowLines
fun row_lines_free(lines: RowLines):<1> void
fun row_lines_bytes(lines: !RowLines):<> MemBytes

(* The rows a line had before the splice: found when the line is in the table and the rows are a
   range. *)
typedef RowsBefore = [b:bool][f,c:nat | f + c <= VISUAL_ROW_MAX_S] @{
    found = bool(b),
    first = int(f),
    count = int(c)
}

fun node_bottoms_free(bottoms: NodeBottoms):<1> void
fun row_column_make{c:nat | c <= VISUAL_ROW_MAX_S}(room: int(c)):<1> RowColumn(c)
fun row_column_free{c:nat}(rows: RowColumn(c)):<1> void
fun row_column_room{c:nat}(rows: !RowColumn(c)):<> [c <= VISUAL_ROW_MAX_S] int(c)
fun row_column_bytes{c:nat}(rows: !RowColumn(c)):<> MemBytes
fun row_column_get{c,i:nat | i < c}(rows: !RowColumn(c), i: int(i)):<!ntm> VisualRow
(* Row k written, the column grown to hold it. *)
fun row_column_put{c,k:nat | k < VISUAL_ROW_MAX_S}(
    rows: &RowColumn(c) >> RowColumn(c2),
    k: int(k),
    row: VisualRow
):<1> #[c2:nat | c <= c2; k < c2; c2 <= VISUAL_ROW_MAX_S] void
(* The rows first .. first + count - 1 of source, copied behind the n rows of the column, which is
   grown to hold them. *)
fun row_column_append
    {c,n,k:nat | n <= c; c <= VISUAL_ROW_MAX_S; n + k <= VISUAL_ROW_MAX_S}
    {s,f:nat | f + k <= s}
(
    rows: &RowColumn(c) >> RowColumn(c2),
    n: int(n),
    source: !RowColumn(s),
    first: int(f),
    count: int(k)
):<1> #[c2:nat | n + k <= c2; c2 <= VISUAL_ROW_MAX_S] void
(* The room of the node index moves from `from` to `into`, which has no index yet: its nodes are
   indexed anew (doc_visual_index). *)
fun row_column_lend_index{c,s:nat}(from: &RowColumn(s) >> _, into: &RowColumn(c) >> _):<1> void

(* The VISUAL_ROW_WORDS words of a row, as the workers hand rows over. *)
fun row_words_append(out: &Buf >> _, row: VisualRow):<1> void

(* A row read from such words, moved `a` bytes on and given its line; not found when a word is no
   value of its field. *)
fun row_words_read{c,b:nat | c <= SZ_MAX; 4 * b + 40 <= c}(
    words: !BufN(c),
    b: int(b),
    a: Sz,
    line: DocLine
):<1> @(bool, VisualRow)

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
(* The room of the old rows' node index goes to the rows made in their place. *)
fun visual_rows_lend_index(old: !VisualRows, rows: !VisualRows):<1> void
fun visual_rows_matches(rows: !VisualRows, key: VisualKey):<1> bool
fun visual_key_context_matches(a: VisualKey, b: VisualKey):<1> bool
(* Table reads parse the caller's index once against the table's own size:
   found with the value v, or not found when the index is not in the table (no row, line or
   source position of these rows); the caller handles the miss. A stored word that is not a value
   of its type (no writer stores one) is a miss as well. *)
fun visual_rows_count(rows: !VisualRows, line: DocLineCount):<1> RowGapRead
fun visual_rows_at{i:nat}(
    rows: !VisualRows,
    index: int(i)
):<1> [b:bool | ~b || i < VISUAL_ROW_INDEX_BOUND_S] @(bool(b), VisualRow)
(* source: a position of the document text; ~1 (no position) and one past the text are misses. *)
fun visual_rows_offset(rows: !VisualRows, source: intGte(~1)):<1> WordBelow(SZ_MAX + 1)
(* Line table: close_line stores the current row count as the first row of the line, in a table grown
   to hold it. *)
fun visual_rows_first(rows: !VisualRows, line: DocLineCount):<1> WordBelow(VISUAL_ROW_INDEX_BOUND_S)
fun visual_rows_close_line(rows: !VisualRows, line: DocLineCount):<1> void
(* The same for a line about to get its rows, with the wrap target it is shaped for. *)
fun visual_rows_open_line(rows: !VisualRows, line: DocLine, target: LineTarget):<1> void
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

fun visual_rows_line_pending(rows: !VisualRows, line: DocLineCount):<!ntm> LinePending
(* A splice begins: the place of each line keeps its first row as the one before. *)
fun visual_rows_splice_begin(rows: !VisualRows):<1> void
(* The same test on the line's place before the splice, with the n rows the table had then. *)
fun visual_rows_line_was_pending{c,n:nat | n <= c}(
    rows: !VisualRows,
    data: !RowColumn(c),
    n: int(n),
    line: DocLineCount
):<!ntm> LinePending
fun visual_rows_line_before(rows: !VisualRows, line: DocLine):<!ntm> RowsBefore

(* The wrap target of a line that is not shaped. A rebuild compares the target, the style and the
   projected bytes of a line before it carries the line's rows. *)
macdef VISUAL_LINE_TARGET_NONE = arith_neg(1)

(* The lines of the table. *)
fun visual_rows_lines(rows: !VisualRows):<!wrt> DocLineCount
(* Not found for a line outside the table. *)
fun visual_rows_target(rows: !VisualRows, line: DocLine):<1> WordRead
(* visual_key_context_matches without the raw (caret) lines and the view range: rows built
   under a and b may share a line's rows when that line's own inputs are equal (the range only
   decides whether a line is shaped, which its stored target records). *)
fun visual_key_carry_matches(a: VisualKey, b: VisualKey):<1> bool
(* The count of the lines that wait to be shaped. *)
fun visual_rows_pending(rows: !VisualRows):<> [n:nat] int(n)
fun visual_rows_set_pending(rows: !VisualRows, count: Nat):<1> void

(* `settled` of the `before` pending lines are settled. RowsOverSettled: more than were pending, the
   stored count stays and the caller reports it. *)
datatype RowsSettle(bool) =
    | RowsSettled(true)
    | RowsOverSettled(false)

fun visual_rows_settle{b,s:nat}(
    rows: !VisualRows,
    before: int(b),
    settled: int(s)
):<1> RowsSettle(s <= b)
(* The plan slots move into the result (which holds no paragraphs); `plans` keeps its paragraph
   analyses and gets empty slots of the same count. A splice moves the plans of the rows it copies
   from the result to their new row index, so no plan is kept under an index that changed. *)
fun visual_plans_detach(plans: &VisualPlans >> VisualPlans):<1> VisualPlans
