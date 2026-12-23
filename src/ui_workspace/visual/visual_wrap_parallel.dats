#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "foundation/pixel.sats"
staload "airlock.sats"
staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/visual_rows.sats"
staload "foundation/work_tally.sats"
staload "data_font/resources/font.sats"
staload "core_runtime/workers.sats"
staload "ui_workspace/workers/worker_jobs.sats"
staload "core_runtime/text_engine_startup.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "ui_workspace/visual/visual_wrap_parallel.sats"

(* Job line record. *)
macdef WRAP_JOB_LINE_WORDS = 9
macdef WRAP_JOB_LINE = 0
macdef WRAP_JOB_START = 1
macdef WRAP_JOB_LENGTH = 2
macdef WRAP_JOB_TEXT = 3
macdef WRAP_JOB_TARGET = 4
macdef WRAP_JOB_PX = 5
macdef WRAP_JOB_HEIGHT = 6
macdef WRAP_JOB_ASCENT = 7
macdef WRAP_JOB_TOP = 8
(* Result line record. *)
macdef WRAP_RESULT_LINE_WORDS = 4
macdef WRAP_RESULT_LINE = 0
macdef WRAP_RESULT_START = 1
macdef WRAP_RESULT_FIRST = 2
macdef WRAP_RESULT_COUNT = 3
(* Batching policy: a job is about one worker time slice of text. *)
macdef WRAP_JOB_TEXT_BYTES = 6144
macdef WRAP_JOB_MAX_LINES = 32
macdef WRAP_JOBS_PER_WORKER = 2
macdef WRAP_RESULTS_PER_FRAME = 64
macdef WRAP_INITIAL_BYTES = 256
(* ROW_PX_MAX. *)
macdef ROW_PX_LARGEST = 96

(* ---- worker side ---- *)

(* A stored word of 0 .. m, or ~1 for a word that is none (job_fill stores no such word). *)
fn word_upto{v:int}{m:nat}(v: int(v), m: int(m)):<> [k:int | ~1 <= k; k <= m] int(k) =
    if v < 0 then ~1 else if v <= m then v else ~1

fn refused(complete: &bool >> _):<!wrt> Option_vt(VisualParagraph) = let
    val () = complete := false
in
    None_vt()
end

(* A word of record i of the n the table holds (36 * n <= c; its nine words are proven): ~1 for a
   negative one (job_fill stores none). *)
fn record_get{c,i,f:nat | 36 * (i + 1) <= c; c <= SZ_MAX; f < 9}(
    records: !BufN(c),
    i: int(i),
    field: int(f)
):<> [k:int | ~1 <= k; k <= I32_MAX] int(k) =
    max(~1, bufn_get32(records, WRAP_JOB_LINE_WORDS * i + field))

(* The rows of record i, whose text is alone in scratch; complete = false: there are none. *)
fn record_segment{c,i:nat | 36 * (i + 1) <= c; c <= SZ_MAX}(
    f: !Font,
    records: !BufN(c),
    i: int(i),
    scratch: !Buf,
    rows: &Buf >> _,
    complete: &bool >> _
):<1> Option_vt(VisualParagraph) = let
    val height = word_upto(record_get(records, i, WRAP_JOB_HEIGHT), PX_SUM_MAX_VALUE)
    val ascent = word_upto(record_get(records, i, WRAP_JOB_ASCENT), PX_SUM_MAX_VALUE)
    val top = word_upto(record_get(records, i, WRAP_JOB_TOP), PX_SUM_MAX_VALUE)
    val px = word_upto(record_get(records, i, WRAP_JOB_PX), ROW_PX_LARGEST)
    val target = record_get(records, i, WRAP_JOB_TARGET)
in
    if height < 0 then
        refused(complete)
    else if ascent < 0 then
        refused(complete)
    else if top < 0 then
        refused(complete)
    else if px < 0 then
        refused(complete)
    else if target < 0 then
        refused(complete)
    else
        visual_wrap_segment(
            f,
            scratch,
            target,
            @{px = px, height = height, ascent = ascent, top = top},
            rows,
            complete
        )
end

fn row_total(rows: !Buf):<> Sz = buf_len(rows) / (VISUAL_ROW_WORDS * WORD32_BYTES)

(* The rows a line added: the table's total less the total before it; a negative count is no
   result (add_record parses it). *)
typedef LineRowCount = [c:int | ~SZ_MAX <= c; c <= SZ_MAX] int(c)

(* Result record i (4 words): four proven writes. Its line and start are job record i's. *)
fn info_fill{c1,c2,i:nat | 36 * (i + 1) <= c1; 16 * (i + 1) <= c2; c1 <= SZ_MAX; c2 <= SZ_MAX}(
    info: !BufN(c2),
    records: !BufN(c1),
    i: int(i),
    first: Sz,
    count: LineRowCount
):<!wrt> void = let
    val k = WRAP_RESULT_LINE_WORDS * i
    val () = bufn_set32(info, k + WRAP_RESULT_LINE, record_get(records, i, WRAP_JOB_LINE))
    val () = bufn_set32(info, k + WRAP_RESULT_START, record_get(records, i, WRAP_JOB_START))
    val () = bufn_set32(info, k + WRAP_RESULT_FIRST, first)
in
    bufn_set32(info, k + WRAP_RESULT_COUNT, count)
end

fn shape_record{c1,c2,i:nat | 36 * (i + 1) <= c1; 16 * (i + 1) <= c2; c1 <= SZ_MAX; c2 <= SZ_MAX}(
    f: !Font,
    records: !BufN(c1),
    text: !Buf,
    i: int(i),
    scratch: &Buf >> _,
    rows: &Buf >> _,
    info: !BufN(c2),
    done: WrapParagraphList(i)
):<1> WrapParagraphList(i + 1) = let
    val length = record_get(records, i, WRAP_JOB_LENGTH)
    val () = buf_clear(scratch)
    val held = buffer_append_sized(scratch, text, record_get(records, i, WRAP_JOB_TEXT), length)
    val first = row_total(rows)
    var complete: bool = true
    val paragraph = (
        case+ held of
        | RangeCopied() => record_segment(f, records, i, scratch, rows, complete)
        | RangeOutside() => refused(complete)
    ): Option_vt(VisualParagraph)
    val total = row_total(rows)
    (* ~1: the line's row table filled up or its record is broken, there is no result for it *)
    val count: LineRowCount = if complete then total - first else ~1
    val () = info_fill(info, records, i, first, count)
in
    WrapParagraphsCons(paragraph, done)
end

fun shape_records
    {c1,c2,i,n:nat | 36 * (i + n) <= c1; 16 * (i + n) <= c2; c1 <= SZ_MAX; c2 <= SZ_MAX}
    .<n>.
(
    left: int(n),
    f: !Font,
    records: !BufN(c1),
    text: !Buf,
    i: int(i),
    scratch: &Buf >> _,
    rows: &Buf >> _,
    info: !BufN(c2),
    done: WrapParagraphList(i)
):<1> WrapParagraphList(i + n) =
    if left = 0 then
        done
    else let
        val next = shape_record(f, records, text, i, scratch, rows, info, done)
    in
        shape_records(left - 1, f, records, text, i + 1, scratch, rows, info, next)
    end

fn shaped_job(f: !Font, job: WrapJob):<1> WrapResult = let
    val+ ~WrapJob(stamp, records, text, count, primary, fallback) = job
    val () = buf_free(primary)
    val () = buf_free(fallback)
    val () =
        if font_get_px(f) <> stamp.px then
            font_set_px(f, stamp.px)
        else
            ()
    var rows = buf_make(WRAP_INITIAL_BYTES)
    var scratch = buf_make(WRAP_INITIAL_BYTES)
    val info = bufn_make(WRAP_RESULT_LINE_WORDS * WORD32_BYTES * count + WORD32_BYTES)
    val paragraphs =
        shape_records(count, f, records, text, 0, scratch, rows, info, WrapParagraphsNil())
    val () = buf_free(scratch)
    val () = bufn_free(records)
    val () = buf_free(text)
in
    WrapResult(stamp, rows, info, paragraphs, count, WrapShapedJob())
end

fn job_dispose(job: WrapJob):<1> void = let
    val+ ~WrapJob(stamp, records, text, count, primary, fallback) = job
    val () = bufn_free(records)
    val () = buf_free(text)
    val () = buf_free(primary)
in
    buf_free(fallback)
end

fn failed_job(job: WrapJob):<1> WrapResult = let
    val+ WrapJob(stamp, records, text, count, primary, fallback) = job
    val () = job_dispose(job)
in
    WrapResult(stamp, buf_make(1), bufn_make(1), WrapParagraphsNil(), 0, WrapNoFont())
end

implement wrap_job_source(job) = let
    val+ WrapJob(stamp, records, text, count, primary, fallback) = job
in
    stamp.source
end

implement wrap_job_faces(job, p, b) = let
    val+ WrapJob(stamp, records, text, count, primary, fallback) = job
    val () = buf_clear(p)
    val () = buffer_append_all(p, primary)
    val () = buf_terminate(p)
    val () = buf_clear(b)
    val () = buffer_append_all(b, fallback)
    val () = buf_terminate(b)
in
    ()
end

implement wrap_job_run(slot, job) =
    case+ slot of
    | Some_vt(f) => shaped_job(f, job)
    | None_vt() => failed_job(job)

(* ---- main side: collect ---- *)
fun paragraphs_dispose{n:nat} .<n>. (list: WrapParagraphList(n)):<1> void =
    case+ list of
    | ~WrapParagraphsNil() => ()
    | ~WrapParagraphsCons(head, rest) => let
            val () = visual_paragraph_drop(head)
        in
            paragraphs_dispose(rest)
        end

(* Record i of the n the table holds (16 * n <= c): its four words are parsed here, once. A
   negative count: the worker's row table filled up, so the line has no result. *)
fn add_record{c,i:nat | 16 * (i + 1) <= c; c <= SZ_MAX}(
    f: !Font,
    shaped: &VisualShaped >> _,
    rows: !Buf,
    info: !BufN(c),
    i: int(i),
    paragraph: Option_vt(VisualParagraph)
):<1> void = let
    val line = bufn_get32(info, WRAP_RESULT_LINE_WORDS * i + WRAP_RESULT_LINE)
    val a = bufn_get32(info, WRAP_RESULT_LINE_WORDS * i + WRAP_RESULT_START)
    val first = bufn_get32(info, WRAP_RESULT_LINE_WORDS * i + WRAP_RESULT_FIRST)
    val count = bufn_get32(info, WRAP_RESULT_LINE_WORDS * i + WRAP_RESULT_COUNT)
in
    if count < 0 then
        visual_paragraph_drop(paragraph)
    else if line < 0 then
        visual_shaped_reject(f, "negative_line", line, paragraph)
    else if line >= DOC_LINE_LIMIT then
        visual_shaped_reject(f, "beyond_lines", line, paragraph)
    else if a < 0 then
        visual_shaped_reject(f, "negative_position", line, paragraph)
    else if a > SZ_MAX_VALUE then
        visual_shaped_reject(f, "beyond_text", line, paragraph)
    else if first < 0 then
        visual_shaped_reject(f, "no_row_range", line, paragraph)
    else
        visual_shaped_add(f, shaped, line, a, rows, first, count, paragraph)
end

(* Paragraphs are listed newest first: the head of a list of n is record n - 1. *)
fun add_records{c,n:nat | 16 * n <= c; c <= SZ_MAX} .<n>. (
    f: !Font,
    count: int(n),
    rows: !Buf,
    info: !BufN(c),
    list: WrapParagraphList(n),
    shaped: &VisualShaped >> _
):<1> void =
    case+ list of
    | ~WrapParagraphsNil() => ()
    | ~WrapParagraphsCons(paragraph, rest) => let
            val i = count - 1
            val () = add_record(f, shaped, rows, info, i, paragraph)
        in
            add_records(f, i, rows, info, rest, shaped)
        end

fn same_stamp(a: WrapStamp, b: WrapStamp):<1> bool =
    a.document = b.document andalso a.build = b.build

fn absorb(f: !Font, result: WrapResult, stamp: WrapStamp, shaped: &VisualShaped >> _):<1> void = let
    val+ ~WrapResult(made, rows, info, paragraphs, count, status) = result
    val () =
        case+ status of
        | WrapShapedJob() => ()
        | WrapNoFont() => wrap_disable()
    val () =
        if same_stamp(made, stamp) then
            add_records(f, count, rows, info, paragraphs, shaped)
        else
            paragraphs_dispose(paragraphs)
    val () = buf_free(rows)
in
    bufn_free(info)
end

fun drain{n:nat} .<n>. (
    f: !Font,
    left: int(n),
    worker: WorkerIx,
    stamp: WrapStamp,
    shaped: &VisualShaped >> _
):<1> void =
    if left = 0 then
        ()
    else
        case+ wrap_result_take(worker) of
        | ~None_vt() => ()
        | ~Some_vt(result) => let
                val () = wrap_received(worker)
                val () = absorb(f, result, stamp, shaped)
            in
                drain(f, left - 1, worker, stamp, shaped)
            end

(* Workers w - left .. w - 1 are left to drain, in order. *)
fun collect{w,n:nat | n <= w; w <= 32} .<n>. (
    f: !Font,
    left: int(n),
    workers: int(w),
    stamp: WrapStamp,
    shaped: &VisualShaped >> _
):<1> void =
    if left = 0 then
        ()
    else let
        val () = drain(f, WRAP_RESULTS_PER_FRAME, workers - left, stamp, shaped)
    in
        collect(f, left - 1, workers, stamp, shaped)
    end

(* Whether one of the workers w - left .. w - 1 has a wrap result waiting. *)
fun any_result{w,n:nat | n <= w; w <= 32} .<n>. (left: int(n), workers: int(w)):<1> bool =
    if left = 0 then
        false
    else if workers_has_result(workers - left, WORKER_JOB_WRAP) then
        true
    else
        any_result(left - 1, workers)

(* The results waiting, spliced into the rows. The tables that hold them have an entry for every
   line of the document, so a step that finds no result makes none; a result that arrives after the
   look is the next step's. *)
fn splice_results{nD1,tD1:nat}{w:nat | w <= 32}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    stamp: WrapStamp,
    workers: int(w)
):<1> VisualWrapped =
    if any_result(workers, workers) then let
        var shaped = visual_shaped_make(doc_nlines(d))
        val () = collect(f, workers, workers, stamp, shaped)
        val wrapped = visual_wrap_apply(f, d, rows, shaped)
        val () = visual_shaped_dispose(shaped)
    in
        wrapped
    end else
        visual_wrapped_none()

(* ---- main side: dispatch ---- *)
(* The job record at word k (9 words, 4 * k <= SZ_MAX): its nine writes are proven against the
   reserve. *)
fn job_fill{n,k:nat | 4 * k <= SZ_MAX}(
    records: &BufN(n) >> BufN(n2),
    k: int(k),
    input: VisualLineInput,
    length: Sz,
    text_at: Sz
):<1> #[n2:nat] void = let
    val () = bufn_reserve(records, 4 * k + 36)
    val () = bufn_set32(records, k + WRAP_JOB_LINE, input.line)
    val () = bufn_set32(records, k + WRAP_JOB_START, input.a)
    val () = bufn_set32(records, k + WRAP_JOB_LENGTH, length)
    val () = bufn_set32(records, k + WRAP_JOB_TEXT, text_at)
    val () = bufn_set32(records, k + WRAP_JOB_TARGET, input.target)
    val () = bufn_set32(records, k + WRAP_JOB_PX, input.style.px)
    val () = bufn_set32(records, k + WRAP_JOB_HEIGHT, input.style.height)
    val () = bufn_set32(records, k + WRAP_JOB_ASCENT, input.style.ascent)
in
    bufn_set32(records, k + WRAP_JOB_TOP, input.style.top)
end

(* The record is written once its text is: false, and no record, when the line is no range of the
   source. The record's end and first word come from the table's length (a size): both are naturals. *)
fn append_record(
    records: &Buf >> _,
    text: &Buf >> _,
    source: !Buf,
    input: VisualLineInput
):<1> bool = let
    val at = buf_len(records)
    val bytes = WRAP_JOB_LINE_WORDS * WORD32_BYTES
    val length = input.b - input.a
    val text_at = buf_len(text)
in
    case+ buffer_append_sized(text, source, input.a, length) of
    | RangeCopied() => let
            val () = buf_extend(records, at + bytes)
            val () = buf_index_var(records)
            val () = job_fill(records, (at / bytes) * WRAP_JOB_LINE_WORDS, input, length, text_at)
            val () = buf_unindex_var(records)
        in
            true
        end
    | RangeOutside() => false
end

fn job_full(records: !Buf, text: !Buf):<> bool =
    buf_len(text) >= WRAP_JOB_TEXT_BYTES
        orelse buf_len(records) / (WRAP_JOB_LINE_WORDS * WORD32_BYTES) >= WRAP_JOB_MAX_LINES

(* A line of the n, or ~1 before the first visit. *)
typedef LineSeen(n:int) = [k:int | ~1 <= k; k < n] int(k)

(* Visits the positions nlines - left .. nlines - 1 in dispatch order (from `start`, wrapping
   around); the block-kind cursor restarts when the order wraps to the top of the document.
   Returns the first position not visited. *)
fun fill{nD1,tD1:nat}{N,l,s:nat | l <= N; s < N; N <= DOC_LINE_MAX} .<l>. (
    left: int(l),
    nlines: int(N),
    start: int(s),
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    records: &Buf >> _,
    text: &Buf >> _,
    cur: &natLte(nD1) >> _,
    previous: &LineSeen(N) >> _
):<1> [v:nat | v <= N] int(v) =
    if left = 0 then
        nlines
    else if job_full(records, text) then
        nlines - left
    else let
        val line = (start + (nlines - left)) % nlines
        val () = if line < previous then cur := 0 else ()
        val () = previous := line
    in
        case+ visual_rows_line_pending(rows, line) of
        | LinePending() => let
                val input = visual_wrap_line_input(d, rows, line, cur)
                val+ VisualRows(source, m, ls, data, n, k, plans) = rows
                val () =
                    if not(input.shaped) then
                        ()
                    else if append_record(records, text, source, input) then
                        ()
                    else
                        font_report(f, ReportLineOutsideTable(line))
            in
                fill(left - 1, nlines, start, f, d, rows, records, text, cur, previous)
            end
        | LineSettled() => fill(left - 1, nlines, start, f, d, rows, records, text, cur, previous)
        | LineOutsideTable() => let
                val () = font_report(f, ReportLineOutsideTable(line))
            in
                nlines - left
            end
    end

(* What became of the lines a job was made of: sent, or none of them needed shaping; or left where
   they are, because the worker had no room after all. *)
datatype LinesSent =
    | LinesSent
    | LinesKept

(* The record count is the number of whole 36-byte records the table holds: a static bound. *)
fn send_job{c:nat | c <= SZ_MAX}(
    f: !Font,
    stamp: WrapStamp,
    worker: WorkerIx,
    records: BufN(c),
    text: Buf
):<1> LinesSent = let
    val n = bufn_len(records) / (WRAP_JOB_LINE_WORDS * WORD32_BYTES)
in
    if n > 0 then let
        var primary = buf_make(0)
        var fallback = buf_make(0)
        val () = font_source_paths(f, primary, fallback)
    in
        case+ wrap_job_submit(worker, WrapJob(stamp, records, text, n, primary, fallback)) of
        | ~None_vt() => let
                val () = wrap_sent(worker)
            in
                LinesSent()
            end
        | ~Some_vt(back) => let
                val () = job_dispose(back)
            in
                LinesKept()
            end
    end else let
        val () = bufn_free(records)
        val () = buf_free(text)
    in
        LinesSent()
    end
end

(* nlines - cursor lines are left to visit. The cursor after the lines of one job; where it was when
   the job was not sent. *)
fn send_one{nD1,tD1:nat}{N,c:nat | c < N; N <= DOC_LINE_MAX}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    stamp: WrapStamp,
    worker: WorkerIx,
    nlines: int(N),
    cursor: int(c)
):<1> [v:nat | v <= N] int(v) = let
    (* the stored start line, within the lines the document has now *)
    val start = wrap_start() % nlines
    var records = buf_make(WRAP_INITIAL_BYTES)
    var text = buf_make(WRAP_JOB_TEXT_BYTES)
    var cur: natLte(nD1) = 0
    var previous: LineSeen(N) = ~1
    val next = fill(nlines - cursor, nlines, start, f, d, rows, records, text, cur, previous)
    val () = buf_index_var(records)
in
    case+ send_job(f, stamp, worker, records, text) of
    | LinesSent() => next
    | LinesKept() => cursor
end

(* Up to WRAP_JOBS_PER_WORKER jobs per worker slot: `slots` slots are left after the current
   one, which has `jobs` jobs left. *)
fun dispatch{nD1,tD1:nat}{w,j,N,c:nat | N <= DOC_LINE_MAX; c <= SZ_MAX} .<w,j>. (
    slots: int(w),
    jobs: int(j),
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    stamp: WrapStamp,
    nlines: int(N),
    cursor: int(c)
):<1> Sz =
    if jobs = 0 then (
        if slots = 0 then
            cursor
        else
            dispatch(slots - 1, WRAP_JOBS_PER_WORKER, f, d, rows, stamp, nlines, cursor)
    ) else if cursor >= nlines then
        cursor
    else let
        val worker = wrap_pick_worker(WRAP_JOBS_PER_WORKER)
    in
        if worker < 0 then
            cursor
        else let
            val next = send_one(f, d, rows, stamp, worker, nlines, cursor)
        in
            dispatch(slots, jobs - 1, f, d, rows, stamp, nlines, next)
        end
    end

fn stamp_of{nD1,tD1:nat}(f: !Font, d: !DocOf(nD1, tD1), rows: !VisualRows):<1> WrapStamp = let
    val+ VisualRows(t, m, l, data, n, key, plans) = rows
in
    @{document = doc_identity(d), build = key.build, px = key.px, source = font_source_id(f)}
end

implement visual_wrap_parallel_available() = wrap_enabled()

implement visual_wrap_parallel_step(f, d, rows, below) = let
    val stamp = stamp_of(f, d, rows)
    val workers = workers_count()
    val wrapped = splice_results(f, d, rows, stamp, workers)
    val cursor = wrap_plan(stamp.document, stamp.build, below)
    val sent = dispatch(workers, 0, f, d, rows, stamp, doc_nlines(d), cursor)
    (* Every line visited and nothing in flight, yet lines still pending (their
     results were for an older build): sweep again from the start. *)
    val again =
        sent >= doc_nlines(d) andalso wrap_outstanding() = 0 andalso visual_rows_pending(rows) > 0
    val () = wrap_set_cursor(if again then 0 else sent)
in
    wrapped
end
