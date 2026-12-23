(* Background line shaping on worker threads.

   Main thread: picks pending lines of the drawn document (below the viewport
   band first, then above), copies their projected text and shaping inputs into
   jobs, and later splices finished rows in with visual_wrap_apply. Workers own
   a private Font (same faces, same Unicode assets) and never see a Doc.
   Results are stamped with the document identity and VisualRows build; a
   result for any other build is disposed, so edits and rebuilds are safe. *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/visual/visual_layout.sats"

(* source: Font source id; workers reopen their font when it changes. *)
typedef WrapStamp = @{
    document = ptr,
    build = Nat,
    px = RowFontPx,
    source = [s:nat] int(s)
}

(* A line of a job: which line, where it starts in the projected text, its length bytes at text of the
   job's own text, and what it is shaped with. The worker adds the rows it made, count of them from
   row first of the result's table on; count ~1 while there is no result for the line. *)
typedef WrapLine = @{
    line = DocLine,
    start = Sz,
    length = Sz,
    text = Sz,
    target = Nat,
    style = VisualRowStyle,
    first = Sz,
    count = [c:int | ~1 <= c; c <= SZ_MAX] int(c)
}

(* The lines of a job at most (WRAP_JOB_MAX_LINES): its table has the room from the start. *)
stadef WRAP_LINES = 32

(* The table of the n lines, their concatenated text, and the main Font's primary and fallback face
   paths. *)
datavtype WrapJob =
    {l:addr}{n:nat | n <= WRAP_LINES} WrapJob of (
        WrapStamp,
        arrayptr(WrapLine, l, WRAP_LINES),
        Buf,
        int(n),
        Buf,
        Buf
    )

datavtype WrapParagraphList(n:int) =
      WrapParagraphsNil(0)
    | {n:nat} WrapParagraphsCons(n + 1) of (Option_vt(VisualParagraph), WrapParagraphList(n))

vtypedef WrapParagraphs = [n:nat] WrapParagraphList(n)

(* WrapNoFont: the worker had no Font, no line of the job was shaped. *)
datatype WrapOutcome =
      WrapShapedJob
    | WrapNoFont

(* Rows (relative offsets), the job's own table with the rows of its n lines filled in, the
   paragraphs in reverse line order, n, outcome. *)
datavtype WrapResult =
    {l:addr}{n:nat | n <= WRAP_LINES} WrapResult of (
        WrapStamp,
        Buf,
        arrayptr(WrapLine, l, WRAP_LINES),
        WrapParagraphList(n),
        int(n),
        WrapOutcome
    )

(* Worker side (see ui_workspace/workers/worker_context.dats): a worker keeps
   its Font while jobs carry the same source id, and reopens it otherwise. *)
fun wrap_job_source(job: !WrapJob):<> [s:nat] int(s)
(* The face files of the main Font the job was shaped for (the worker shell opens the
   worker's Font from them when the job's source changed). *)
fun wrap_job_faces(job: !WrapJob, primary: &Buf >> _, fallback: &Buf >> _):<1> void
fun wrap_job_run{b:bool}(slot: !option_vt(Font, b), job: WrapJob):<1> WrapResult

(* One frame of background work for `d`: splice finished results, then queue
   more lines, first those from `below` (the line after the viewport band) on. Returns the lines
   spliced in (VisualWrapped.count = 0: none). *)
fun visual_wrap_parallel_step{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    below: DocLineCount
):<1> VisualWrapped
fun visual_wrap_parallel_available():<1> bool
