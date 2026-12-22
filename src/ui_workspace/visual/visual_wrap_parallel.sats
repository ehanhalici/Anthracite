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

%{#
#include "core_runtime/kernel/kernel.cats"
%}

(* source: Font source id; workers reopen their font when it changes. *)
typedef WrapStamp = @{
    document = ptr,
    build = Nat,
    px = RowFontPx,
    source = [s:nat] int(s)
}

(* Line records (WRAP_JOB_LINE_WORDS each), the concatenated line text, the
   record count n, and the main Font's primary and fallback face paths. The
   record table holds the n records in 36 * n <= c bytes (WRAP_JOB_LINE_WORDS = 9),
   c <= SZ_MAX (an indexed Buf), so a worker reads every record word proven. *)
datavtype WrapJob =
    {n,c:nat | 36 * n <= c; c <= SZ_MAX} WrapJob of (WrapStamp, BufN(c), Buf, int(n), Buf, Buf)

datavtype WrapParagraphList(n:int) =
      WrapParagraphsNil(0)
    | {n:nat} WrapParagraphsCons(n + 1) of (Option_vt(VisualParagraph), WrapParagraphList(n))

vtypedef WrapParagraphs = [n:nat] WrapParagraphList(n)

(* WrapNoFont: the worker had no Font, no line of the job was shaped. *)
datatype WrapOutcome =
      WrapShapedJob
    | WrapNoFont

(* Rows (relative offsets), per-line records (WRAP_RESULT_LINE_WORDS each),
   paragraphs in reverse record order, record count n, outcome. The record
   table holds the n records in 16 * n <= c <= SZ_MAX bytes (WRAP_RESULT_LINE_WORDS = 4). *)
datavtype WrapResult =
    {n,c:nat | 16 * n <= c; c <= SZ_MAX} WrapResult of (
        WrapStamp,
        Buf,
        BufN(c),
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
