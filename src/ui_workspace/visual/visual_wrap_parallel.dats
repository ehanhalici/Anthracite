#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "foundation/pixel.sats"
staload "airlock.sats"
staload "mem.sats"
#include "mem_array.hats"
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

(* Batching policy: a job is about one worker time slice of text. *)
macdef WRAP_JOB_TEXT_BYTES = 6144
macdef WRAP_JOB_MAX_LINES = 32
macdef WRAP_JOBS_PER_WORKER = 2
macdef WRAP_RESULTS_PER_FRAME = 64
macdef WRAP_INITIAL_BYTES = 256

(* ---- worker side ---- *)

fn row_total(rows: !Buf):<> Sz = buf_len(rows) / (VISUAL_ROW_WORDS * WORD32_BYTES)

(* Line i shaped: its rows after the ones in the table, and where they are in its record. A line whose
   text the job does not hold, or whose rows filled the table up, has no result (count ~1). *)
fn shape_line{l:addr}{i:nat | i < WRAP_LINES}(
    f: !Font,
    table: !arrayptr(WrapLine, l, WRAP_LINES),
    text: !Buf,
    i: int(i),
    scratch: &Buf >> _,
    rows: &Buf >> _
):<1> Option_vt(VisualParagraph) = let
    val record = arrayptr_get_at_gint<WrapLine>(table, i)
    val () = buf_clear(scratch)
in
    case+ buffer_append_sized(scratch, text, record.text, record.length) of
    | RangeOutside() => None_vt()
    | RangeCopied() => let
            val first = row_total(rows)
            var complete: bool = true
            val paragraph =
                visual_wrap_segment(f, scratch, record.target, record.style, rows, complete)
            val total = row_total(rows)
            val () =
                if not(complete) then
                    ()
                else if total >= first then
                    arrayptr_set_at_gint<WrapLine>(
                        table,
                        i,
                        @{
                            line = record.line,
                            start = record.start,
                            length = record.length,
                            text = record.text,
                            target = record.target,
                            style = record.style,
                            first = first,
                            count = total - first
                        }
                    )
                else
                    ()
        in
            paragraph
        end
end

fun shape_lines{l:addr}{i,n:nat | i + n <= WRAP_LINES} .<n>. (
    left: int(n),
    f: !Font,
    table: !arrayptr(WrapLine, l, WRAP_LINES),
    text: !Buf,
    i: int(i),
    scratch: &Buf >> _,
    rows: &Buf >> _,
    done: WrapParagraphList(i)
):<1> WrapParagraphList(i + n) =
    if left = 0 then
        done
    else let
        val paragraph = shape_line(f, table, text, i, scratch, rows)
    in
        shape_lines(
            left - 1,
            f,
            table,
            text,
            i + 1,
            scratch,
            rows,
            WrapParagraphsCons(paragraph, done)
        )
    end

fn shaped_job(f: !Font, job: WrapJob):<1> WrapResult = let
    val+ ~WrapJob(stamp, table, text, count, primary, fallback) = job
    val () = buf_free(primary)
    val () = buf_free(fallback)
    val () =
        if font_get_px(f) <> stamp.px then
            font_set_px(f, stamp.px)
        else
            ()
    var rows = buf_make(WRAP_INITIAL_BYTES)
    var scratch = buf_make(WRAP_INITIAL_BYTES)
    val paragraphs = shape_lines(count, f, table, text, 0, scratch, rows, WrapParagraphsNil())
    val () = buf_free(scratch)
    val () = buf_free(text)
in
    WrapResult(stamp, rows, table, paragraphs, count, WrapShapedJob())
end

fn job_dispose(job: WrapJob):<1> void = let
    val+ ~WrapJob(stamp, table, text, count, primary, fallback) = job
    val () = mem_array_free<WrapLine>(table, i2sz(WRAP_JOB_MAX_LINES))
    val () = buf_free(text)
    val () = buf_free(primary)
in
    buf_free(fallback)
end

fn failed_job(job: WrapJob):<1> WrapResult = let
    val+ ~WrapJob(stamp, table, text, count, primary, fallback) = job
    val () = buf_free(text)
    val () = buf_free(primary)
    val () = buf_free(fallback)
in
    WrapResult(stamp, buf_make(1), table, WrapParagraphsNil(), 0, WrapNoFont())
end

implement wrap_job_source(job) = let
    val+ WrapJob(stamp, table, text, count, primary, fallback) = job
in
    stamp.source
end

implement wrap_job_faces(job, p, b) = let
    val+ WrapJob(stamp, table, text, count, primary, fallback) = job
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

(* The rows of line i, when the worker made a result for it. *)
fn add_line{l:addr}{i:nat | i < WRAP_LINES}(
    f: !Font,
    shaped: &VisualShaped >> _,
    rows: !Buf,
    table: !arrayptr(WrapLine, l, WRAP_LINES),
    i: int(i),
    paragraph: Option_vt(VisualParagraph)
):<1> void = let
    val record = arrayptr_get_at_gint<WrapLine>(table, i)
in
    visual_shaped_add(
        f,
        shaped,
        record.line,
        record.start,
        rows,
        record.first,
        record.count,
        paragraph
    )
end

(* Paragraphs are listed newest first: the head of a list of n is line n - 1. *)
fun add_lines{l:addr}{n:nat | n <= WRAP_LINES} .<n>. (
    f: !Font,
    count: int(n),
    rows: !Buf,
    table: !arrayptr(WrapLine, l, WRAP_LINES),
    list: WrapParagraphList(n),
    shaped: &VisualShaped >> _
):<1> void =
    case+ list of
    | ~WrapParagraphsNil() => ()
    | ~WrapParagraphsCons(paragraph, rest) => let
            val i = count - 1
            val () = add_line(f, shaped, rows, table, i, paragraph)
        in
            add_lines(f, i, rows, table, rest, shaped)
        end

fn same_stamp(a: WrapStamp, b: WrapStamp):<1> bool =
    a.document = b.document andalso a.build = b.build

fn absorb(f: !Font, result: WrapResult, stamp: WrapStamp, shaped: &VisualShaped >> _):<1> void = let
    val+ ~WrapResult(made, rows, table, paragraphs, count, status) = result
    val () =
        case+ status of
        | WrapShapedJob() => ()
        | WrapNoFont() => wrap_disable()
    val () =
        if same_stamp(made, stamp) then
            add_lines(f, count, rows, table, paragraphs, shaped)
        else
            paragraphs_dispose(paragraphs)
    val () = buf_free(rows)
in
    mem_array_free<WrapLine>(table, i2sz(WRAP_JOB_MAX_LINES))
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
(* The lines of the job so far. *)
typedef JobCount = natLte(WRAP_LINES)

(* Line n of the job, written once its text is: false, and no line, when it is no range of the
   source. *)
fn append_line{l:addr}{n:nat | n < WRAP_LINES}(
    table: !arrayptr(WrapLine, l, WRAP_LINES),
    n: int(n),
    text: &Buf >> _,
    source: !Buf,
    input: VisualLineInput
):<1> bool = let
    val length = input.b - input.a
    val text_at = buf_len(text)
in
    case+ buffer_append_sized(text, source, input.a, length) of
    | RangeCopied() => let
            val record: WrapLine = @{
                line = input.line,
                start = input.a,
                length = length,
                text = text_at,
                target = input.target,
                style = input.style,
                first = 0,
                count = ~1
            }
            val () = arrayptr_set_at_gint<WrapLine>(table, n, record)
        in
            true
        end
    | RangeOutside() => false
end

(* A line of the n, or ~1 before the first visit. *)
typedef LineSeen(n:int) = [k:int | ~1 <= k; k < n] int(k)

(* Visits the positions nlines - left .. nlines - 1 in dispatch order (from `start`, wrapping
   around); the block-kind cursor restarts when the order wraps to the top of the document.
   Returns the first position not visited. *)
fun fill{la:addr}{nD1,tD1:nat}{N,l,s:nat | l <= N; s < N; N <= DOC_LINE_MAX} .<l>. (
    left: int(l),
    nlines: int(N),
    start: int(s),
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    table: !arrayptr(WrapLine, la, WRAP_LINES),
    count: &JobCount >> _,
    text: &Buf >> _,
    cur: &natLte(nD1) >> _,
    previous: &LineSeen(N) >> _
):<1> [v:nat | v <= N] int(v) =
    if left = 0 then
        nlines
    else if count >= WRAP_JOB_MAX_LINES then
        nlines - left
    else if buf_len(text) >= WRAP_JOB_TEXT_BYTES then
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
                val held = count
                val () =
                    if not(input.shaped) then
                        ()
                    else if append_line(table, held, text, source, input) then
                        count := held + 1
                    else
                        font_report(f, ReportLineOutsideTable(line))
            in
                fill(left - 1, nlines, start, f, d, rows, table, count, text, cur, previous)
            end
        | LineSettled() =>
            fill(left - 1, nlines, start, f, d, rows, table, count, text, cur, previous)
        | LineOutsideTable() => let
                val () = font_report(f, ReportLineOutsideTable(line))
            in
                nlines - left
            end
    end

(* The value of a place of the table no line has taken yet. *)
fn no_line():<> WrapLine =
    @{
        line = 0,
        start = 0,
        length = 0,
        text = 0,
        target = 0,
        style = @{px = 0, height = 0, ascent = 0, top = 0},
        first = 0,
        count = ~1
    }

(* What became of the lines a job was made of: sent, or none of them needed shaping; or left where
   they are, because the worker had no room after all. *)
datatype LinesSent =
    | LinesSent
    | LinesKept

fn send_job{l:addr}(
    f: !Font,
    stamp: WrapStamp,
    worker: WorkerIx,
    table: arrayptr(WrapLine, l, WRAP_LINES),
    count: JobCount,
    text: Buf
):<1> LinesSent =
    if count > 0 then let
        var primary = buf_make(0)
        var fallback = buf_make(0)
        val () = font_source_paths(f, primary, fallback)
    in
        case+ wrap_job_submit(worker, WrapJob(stamp, table, text, count, primary, fallback)) of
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
        val () = mem_array_free<WrapLine>(table, i2sz(WRAP_JOB_MAX_LINES))
        val () = buf_free(text)
    in
        LinesSent()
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
    val table = mem_array_make_elt<WrapLine>(i2sz(WRAP_JOB_MAX_LINES), no_line())
    var count: JobCount = 0
    var text = buf_make(WRAP_JOB_TEXT_BYTES)
    var cur: natLte(nD1) = 0
    var previous: LineSeen(N) = ~1
    val next = fill(nlines - cursor, nlines, start, f, d, rows, table, count, text, cur, previous)
in
    case+ send_job(f, stamp, worker, table, count, text) of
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
