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
macdef WRAP_STATUS_OK = 0
macdef WRAP_STATUS_NO_FONT = 1
(* Batching policy: a job is about one worker time slice of text. *)
macdef WRAP_JOB_TEXT_BYTES = 6144
macdef WRAP_JOB_MAX_LINES = 32
macdef WRAP_JOBS_PER_WORKER = 2
macdef WRAP_RESULTS_PER_FRAME = 64
macdef WRAP_INITIAL_BYTES = 256

(* ---- worker side ---- *)

(* Record i of the n the table holds (36 * n <= c): its nine words are proven. *)
fun record_get{c,i,f:nat | 36 * (i + 1) <= c; c <= SZ_MAX; f < 9}(
    records: !BufN(c),
    i: int(i),
    field: int(f)
): I32 = bufn_get32(records, WRAP_JOB_LINE_WORDS * i + field)

(* A stored extent of a row, or ~1 for a word that is none (job_fill stores no such word). *)
fun extent_of(v: I32): [k:int | ~1 <= k; k <= PX_SUM_MAX] int(k) =
    if v < 0 then
        ~1
    else if v <= PX_SUM_MAX_VALUE then
        v
    else
        ~1

fun refused(complete: &bool >> _): Option_vt(VisualParagraph) = let
    val () = complete := false
in
    None_vt()
end

(* The rows of record i, whose text is alone in scratch; complete = false: there are none. *)
fun record_segment{c,i:nat | 36 * (i + 1) <= c; c <= SZ_MAX}(
    f: !Font,
    records: !BufN(c),
    i: int(i),
    scratch: !Buf,
    rows: &Buf >> _,
    complete: &bool >> _
): Option_vt(VisualParagraph) = let
    val height = extent_of(record_get(records, i, WRAP_JOB_HEIGHT))
    val ascent = extent_of(record_get(records, i, WRAP_JOB_ASCENT))
    val top = extent_of(record_get(records, i, WRAP_JOB_TOP))
in
    if height < 0 then
        refused(complete)
    else if ascent < 0 then
        refused(complete)
    else if top < 0 then
        refused(complete)
    else
        visual_wrap_segment(
            f,
            scratch,
            buf_len(scratch),
            record_get(records, i, WRAP_JOB_TARGET),
            @{
                px = record_get(records, i, WRAP_JOB_PX),
                height = height,
                ascent = ascent,
                top = top
            },
            rows,
            complete
        )
end

fun row_total(rows: !Buf): Sz = buf_len(rows) / (VISUAL_ROW_WORDS * WORD32_BYTES)

(* Result record i (4 words): four proven writes. *)
fun info_fill{c,i:nat | 16 * (i + 1) <= c; c <= SZ_MAX}(
    info: !BufN(c),
    i: int(i),
    line: int,
    start: int,
    first: int,
    count: int
): void = let
    val k = WRAP_RESULT_LINE_WORDS * i
    val () = bufn_set32(info, k + WRAP_RESULT_LINE, line)
    val () = bufn_set32(info, k + WRAP_RESULT_START, start)
    val () = bufn_set32(info, k + WRAP_RESULT_FIRST, first)
in
    bufn_set32(info, k + WRAP_RESULT_COUNT, count)
end

(* count ~1: the line's row table filled up, there is no result for it. *)
fun shape_record{c1,c2,i:nat | 36 * (i + 1) <= c1; 16 * (i + 1) <= c2; c1 <= SZ_MAX; c2 <= SZ_MAX}(
    f: !Font,
    records: !BufN(c1),
    text: !Buf,
    i: int(i),
    scratch: &Buf >> _,
    rows: &Buf >> _,
    info: !BufN(c2),
    done: WrapParagraphList(i)
): WrapParagraphList(i + 1) = let
    val length = record_get(records, i, WRAP_JOB_LENGTH)
    val () = buf_clear(scratch)
    val () = buf_append_at(scratch, text, record_get(records, i, WRAP_JOB_TEXT), length)
    val first = row_total(rows)
    var complete: bool = true
    val paragraph = record_segment(f, records, i, scratch, rows, complete)
    val count: int = if complete then row_total(rows) - first else ~1
    val () = info_fill(
        info,
        i,
        record_get(records, i, WRAP_JOB_LINE),
        record_get(records, i, WRAP_JOB_START),
        first,
        count
    )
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
): WrapParagraphList(i + n) =
    if left = 0 then
        done
    else let
        val next = shape_record(f, records, text, i, scratch, rows, info, done)
    in
        shape_records(left - 1, f, records, text, i + 1, scratch, rows, info, next)
    end

fun shaped_job(f: !Font, job: WrapJob): WrapResult = let
    val+ ~WrapJob(stamp, records, text, count, primary, fallback) = job
    val () = buf_free(primary)
    val () = buf_free(fallback)
    val () =
        if ine(font_get_px(f), stamp.px) then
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
    WrapResult(stamp, rows, info, paragraphs, count, WRAP_STATUS_OK)
end

fun failed_job(job: WrapJob): WrapResult = let
    val+ ~WrapJob(stamp, records, text, count, primary, fallback) = job
    val () = bufn_free(records)
    val () = buf_free(text)
    val () = buf_free(primary)
    val () = buf_free(fallback)
in
    WrapResult(stamp, buf_make(1), bufn_make(1), WrapParagraphsNil(), 0, WRAP_STATUS_NO_FONT)
end

implement wrap_job_source(job) = let
    val+ WrapJob(stamp, records, text, count, primary, fallback) = job
in
    stamp.source
end

(* Every byte of src: the length is at most the capacity, so the copy is proven. *)
fun append_all(dst: &Buf >> _, src: !Buf): void = let
    val () = buf_index_borrow(src)
    val () = buf_append_range(dst, src, 0, bufn_len(src))
in
    buf_unindex_borrow(src)
end

implement wrap_job_faces(job, p, b) = let
    val+ WrapJob(stamp, records, text, count, primary, fallback) = job
    val () = buf_clear(p)
    val () = append_all(p, primary)
    val () = buf_terminate(p)
    val () = buf_clear(b)
    val () = append_all(b, fallback)
    val () = buf_terminate(b)
in
    ()
end

implement wrap_job_run(slot, job) =
    case+ slot of
    | Some_vt(f) => shaped_job(f, job)
    | None_vt() => failed_job(job)

(* ---- main side: collect ---- *)
fun paragraphs_dispose{n:nat} .<n>. (list: WrapParagraphList(n)): void =
    case+ list of
    | ~WrapParagraphsNil() => ()
    | ~WrapParagraphsCons(head, rest) => let
            val () =
                case+ head of
                | ~None_vt() => ()
                | ~Some_vt(p) => visual_paragraph_dispose(p)
        in
            paragraphs_dispose(rest)
        end

(* Record i of the n the table holds (16 * n <= c): proven words. *)
fun info_get{c,i,f:nat | 16 * (i + 1) <= c; c <= SZ_MAX; f < 4}(
    info: !BufN(c),
    i: int(i),
    field: int(f)
): I32 = bufn_get32(info, WRAP_RESULT_LINE_WORDS * i + field)

(* Paragraphs are listed newest first: the head of a list of n is record n - 1. *)
fun add_records{c,n:nat | 16 * n <= c; c <= SZ_MAX} .<n>. (
    count: int(n),
    rows: !Buf,
    info: !BufN(c),
    list: WrapParagraphList(n),
    shaped: &VisualShaped >> _
): void =
    case+ list of
    | ~WrapParagraphsNil() => ()
    | ~WrapParagraphsCons(paragraph, rest) => let
            val i = count - 1
            val () = visual_shaped_add(
                shaped,
                info_get(info, i, WRAP_RESULT_LINE),
                info_get(info, i, WRAP_RESULT_START),
                rows,
                info_get(info, i, WRAP_RESULT_FIRST),
                info_get(info, i, WRAP_RESULT_COUNT),
                paragraph
            )
        in
            add_records(i, rows, info, rest, shaped)
        end

fun same_stamp(a: WrapStamp, b: WrapStamp): bool =
    a.document = b.document andalso ieq(a.build, b.build)

fun absorb(result: WrapResult, stamp: WrapStamp, shaped: &VisualShaped >> _): void = let
    val+ ~WrapResult(made, rows, info, paragraphs, count, status) = result
    val () =
        if ine(status, WRAP_STATUS_OK) then
            wrap_disable()
        else
            ()
    val () =
        if same_stamp(made, stamp) then
            add_records(count, rows, info, paragraphs, shaped)
        else
            paragraphs_dispose(paragraphs)
    val () = buf_free(rows)
in
    bufn_free(info)
end

fun drain{n:nat} .<n>. (
    left: int(n),
    worker: int,
    stamp: WrapStamp,
    shaped: &VisualShaped >> _
): void =
    if left = 0 then
        ()
    else if not(workers_has_result(worker, WORKER_JOB_WRAP)) then
        ()
    else let
        val result = wrap_result_take(worker)
        val () = wrap_received(worker)
        val () = absorb(result, stamp, shaped)
    in
        drain(left - 1, worker, stamp, shaped)
    end

(* Workers w - left .. w - 1 are left to drain, in order. *)
fun collect{w,n:nat | n <= w} .<n>. (
    left: int(n),
    workers: int(w),
    stamp: WrapStamp,
    shaped: &VisualShaped >> _
): void =
    if left = 0 then
        ()
    else let
        val () = drain(WRAP_RESULTS_PER_FRAME, workers - left, stamp, shaped)
    in
        collect(left - 1, workers, stamp, shaped)
    end

(* A negative worker count (raw, as the runtime reported it) is rejected visibly: no result is
   collected. *)
fun collect_workers{w:int | w >= ~1}(
    raw: int,
    workers: int(w),
    stamp: WrapStamp,
    shaped: &VisualShaped >> _
): void =
    if workers >= 0 then
        collect(workers, workers, stamp, shaped)
    else
        println!("event=wrap_parallel status=rejected reason=negative_workers workers=", raw)

(* ---- main side: dispatch ---- *)
(* The job record at word k (9 words, 4 * k <= SZ_MAX): its nine writes are proven against the
   reserve. *)
fun job_fill{n,k:nat | 4 * k <= SZ_MAX}(
    records: &BufN(n) >> BufN(n2),
    k: int(k),
    input: VisualLineInput,
    length: int,
    text_at: int
): #[n2:nat] void = let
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

(* The record's end and first word come from the table's length (a size): both are naturals. *)
fun append_record(
    records: &Buf >> _,
    text: &Buf >> _,
    source: !Buf,
    input: VisualLineInput
): void = let
    val at = buf_len(records)
    val bytes = WRAP_JOB_LINE_WORDS * WORD32_BYTES
    val length = input.b - input.a
    val () = buf_extend(records, at + bytes)
    val () = buf_index_var(records)
    val () = job_fill(records, (at / bytes) * WRAP_JOB_LINE_WORDS, input, length, buf_len(text))
    val () = buf_unindex_var(records)
in
    buf_append_at(text, source, input.a, length)
end

fun job_full(records: !Buf, text: !Buf): bool =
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
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    records: &Buf >> _,
    text: &Buf >> _,
    cur: &int >> _,
    previous: &LineSeen(N) >> _
): [v:nat | v <= N] int(v) =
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
                    if input.shaped then
                        append_record(records, text, source, input)
                    else
                        ()
            in
                fill(left - 1, nlines, start, d, rows, records, text, cur, previous)
            end
        | LineSettled() => fill(left - 1, nlines, start, d, rows, records, text, cur, previous)
        | LineOutsideTable() => let
                val () = println!(
                    "event=visual_pending status=failed reason=line_outside_table line=",
                    line
                )
            in
                nlines - left
            end
    end

(* The record count is the number of whole 36-byte records the table holds: a static bound. *)
fun send_job{c:nat | c <= SZ_MAX}(
    f: !Font,
    stamp: WrapStamp,
    worker: int,
    records: BufN(c),
    text: Buf
): void = let
    val n = bufn_len(records) / (WRAP_JOB_LINE_WORDS * WORD32_BYTES)
in
    if n > 0 then let
        var primary = buf_make(0)
        var fallback = buf_make(0)
        val () = font_source_paths(f, primary, fallback)
        val () = wrap_job_submit(worker, WrapJob(stamp, records, text, n, primary, fallback))
        val () = wrap_sent(worker)
    in
        ()
    end else let
        val () = bufn_free(records)
        val () = buf_free(text)
    in
        ()
    end
end

(* The stored start line within the n lines; a rejected one (~1) starts at line 0. *)
fun start_line{k,n:int | ~1 <= k; n > 0}(first: int(k), n: int(n)): [r:nat | r < n] int(r) =
    if first >= 0 then first % n else 0

(* nlines - cursor lines are left to visit. *)
fun send_one{nD1,tD1:nat}{N,c:nat | c < N; N <= DOC_LINE_MAX}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    stamp: WrapStamp,
    worker: int,
    nlines: int(N),
    cursor: int(c)
): [v:nat | v <= N] int(v) = let
    val first_line = wrap_start()
    val first = tab_ix(first_line)
    val () =
        if first < 0 then
            println!(
                "event=wrap_start status=rejected reason=negative value=",
                first_line,
                " start=0"
            )
        else
            ()
    val start = start_line(first, nlines)
    var records = buf_make(WRAP_INITIAL_BYTES)
    var text = buf_make(WRAP_JOB_TEXT_BYTES)
    var cur: int = 0
    var previous: LineSeen(N) = ~1
    val next = fill(nlines - cursor, nlines, start, d, rows, records, text, cur, previous)
    val () = buf_index_var(records)
    val () = send_job(f, stamp, worker, records, text)
in
    next
end

(* Up to WRAP_JOBS_PER_WORKER jobs per worker slot: `slots` slots are left after the current
   one, which has `jobs` jobs left. *)
fun dispatch{nD1,tD1:nat}{w,j,N,c:nat | N <= DOC_LINE_MAX} .<w,j>. (
    slots: int(w),
    jobs: int(j),
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    stamp: WrapStamp,
    nlines: int(N),
    cursor: int(c)
): [v:nat] int(v) =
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

fun stamp_of{nD1,tD1:nat}(f: !Font, d: !DocOf(nD1, tD1), rows: !VisualRows): WrapStamp = let
    val+ VisualRows(t, m, l, data, n, key, plans) = rows
in
    @{document = doc_identity(d), build = key.build, px = key.px, source = font_source_id(f)}
end

(* A negative stored cursor dispatches nothing (the runtime only ever stores 0 or a cursor
   returned here). *)
fun dispatch_from{nD1,tD1:nat}{w:nat}(
    workers: int(w),
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    stamp: WrapStamp,
    cursor: int
): int = let
    val c = tab_ix(cursor)
in
    if c >= 0 then
        dispatch(workers, 0, f, d, rows, stamp, doc_nlines(d), c)
    else
        cursor
end

implement visual_wrap_parallel_available() = wrap_enabled()

implement visual_wrap_parallel_step(f, d, rows, below) = let
    val stamp = stamp_of(f, d, rows)
    var shaped = visual_shaped_make(doc_nlines(d))
    val raw = workers_count()
    val workers = tab_ix(raw)
    val () = collect_workers(raw, workers, stamp, shaped)
    val wrapped = visual_wrap_apply(d, rows, shaped)
    val () = visual_shaped_dispose(shaped)
    val cursor = wrap_plan(stamp.document, stamp.build, below)
    val sent =
        if workers < 0 then
            cursor
        else
            dispatch_from(workers, f, d, rows, stamp, cursor)
    (* Every line visited and nothing in flight, yet lines still pending (their
     results were for an older build): sweep again from the start. *)
    val again =
        ige(sent, doc_nlines(d))
            andalso ieq(wrap_outstanding(), 0)
            andalso igt(visual_rows_pending(rows), 0)
    val () = wrap_set_cursor(if again then 0 else sent)
in
    wrapped
end
