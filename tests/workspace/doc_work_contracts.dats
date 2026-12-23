#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/work_tally.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_work.sats"
staload "core_runtime/performance.sats"
staload "core_runtime/work_publish.sats"
staload "ui_workspace/common/ui_common.sats"

(* The work of a document (data_ast/document/doc_work.sats): the document counts its parses and fold
   builds and keeps its reports; the shell takes both, once, and what is not taken comes out of
   doc_free. The line of each report is checked by run_doc_work.cmake. *)

fun insert_text(d: &Doc >> Doc, s: string): void = let
    var text = buf_make(64)
    val () = buffer_append_string(text, s)
    val () = doc_insert_buf(d, text)
in
    buf_free(text)
end

fun reports_len{n:nat} .<n>. (xs: WorkReportList(n), acc: int): int =
    case+ xs of
    | ~WorkReportsNil() => acc
    | ~WorkReportsCons(x, rest) => let
            val () = work_reports_free(WorkReportsCons(x, WorkReportsNil()))
        in
            reports_len(rest, acc + 1)
        end

(* The parses and fold builds of the work, and its reports. *)
fun measured(work: PendingWork): @(uint, uint, int) =
    @(work.tally.ast_parses, work.tally.fold_prepares, reports_len(work.reports, 0))

fun is_work(m: @(uint, uint, int), parses: uint, folds: uint, reports: int): bool =
    m.0 = parses andalso m.1 = folds andalso ieq(m.2, reports)

(* One edit is one parse and one fold build; the second take finds nothing. *)
fun taken_once(): bool = let
    var d: Doc = doc_open()
    val () = insert_text(d, "# A\ntext\n")
    val first = measured(doc_work_take(d))
    val second = measured(doc_work_take(d))
    val () = doc_report(d, ReportLinesOutsideCapacity())
    val () = doc_count(d, CountVisualIndexBuilds())
    val left = doc_free(d)
    val builds = left.tally.visual_index_builds
    val kept = measured(left)
in
    is_work(first, 1u, 1u, 0)
        andalso is_work(second, 0u, 0u, 0)
        andalso is_work(kept, 0u, 0u, 1)
        andalso builds = 1u
end

(* The counters the shell publishes are the document's. *)
fun counters_published(): bool = let
    val () = performance_enable(1)
    val () = performance_reset()
    var d: Doc = doc_open()
    val () = insert_text(d, "# A\ntext\n# B\n")
    val quiet = performance_value(PERF_AST_PARSES) = 0ULL
    val () = doc_work_publish(d)
    val parsed =
        performance_value(PERF_AST_PARSES) = 1ULL
            andalso performance_value(PERF_FOLD_PREPARES) = 1ULL
            andalso performance_value(PERF_FOLD_NODE_VISITS) > 0ULL
    val () = pending_work_publish(doc_free(d))
    val once = performance_value(PERF_AST_PARSES) = 1ULL
    val () = performance_enable(0)
in
    quiet andalso parsed andalso once
end

(* Every report of a document, in the order it was made. *)
fun reports_printed(): void = let
    var d: Doc = doc_open()
    val () = doc_report(d, ReportTableRejected("fold_table", "beyond_size", "bytes", 7))
    val () = doc_report(d, ReportParseNodeLimit())
    val () = doc_report(d, ReportParseTextRange())
    val () = doc_report(d, ReportParseStartOutside(9, 4))
    val () = doc_report(d, ReportLinesOutsideCapacity())
    val () = doc_report(d, ReportLayoutBeyond("line_index"))
    val () = doc_report(d, ReportLayoutValue("layout_line_y", "beyond_doc_px", 5LL))
    val () = doc_report(d, ReportLayoutBeyondInt("build", 2147483648LL))
    val () = doc_report(d, ReportLayoutDirtyPastEnd(8, 3))
    val () = doc_report(d, ReportBrokenRecord(20))
    val () = doc_report(d, ReportOverSettled(~2))
    val () = doc_report(d, ReportStoredValue("negative", "line_start", ~3))
in
    pending_work_publish(doc_free(d))
end

(* The start of line i of a text of the lines "ab\n": 3 bytes each. *)
fun lines_even{n,t:nat}{k:nat} .<k>. (d: !DocOf(n, t), left: int(k), i: Nat): bool =
    if left = 0 then
        true
    else if ieq(doc_line_start(d, i), 3 * i) then
        lines_even(d, left - 1, i + 1)
    else
        false

fun insert_lines{k:nat} .<k>. (text: &Buf >> _, left: int(k)): void =
    if left = 0 then
        ()
    else let
        val () = buffer_append_string(text, "ab\n")
    in
        insert_lines(text, left - 1)
    end

(* The line table grows past its room, on an edit in the middle too, shrinks and searches. *)
fun lines_followed(): bool = let
    var d: Doc = doc_open()
    var text = buf_make(64)
    val () = insert_lines(text, 1500)
    val () = doc_insert_buf(d, text)
    val whole = ieq(doc_nlines(d), 1501) andalso lines_even(d, 1501, 0)
    val () = doc_set_caret_move(d, 300)
    val () = doc_insert_buf(d, text)
    val grown = ieq(doc_nlines(d), 3001) andalso lines_even(d, 3001, 0)
    val () = doc_delete_range(d, 30, 4530)
    val cut = ieq(doc_nlines(d), 1501) andalso lines_even(d, 1501, 0)
    val found =
        ieq(doc_line_of(d, 0), 0)
            andalso ieq(doc_line_of(d, 5), 1)
            andalso ieq(doc_line_from(d, 1, 3002), 1000)
            andalso ieq(doc_line_from(d, 1200, 3002), 1000)
            andalso ieq(doc_line_start(d, 5000), 0)
    val () = buf_free(text)
    val () = pending_work_publish(doc_free(d))
in
    whole andalso grown andalso cut andalso found
end

implement main0() = let
    val before = mem_live()
    val taken = taken_once()
    val counted = counters_published()
    val () = reports_printed()
    val lines = lines_followed()
    val balanced = ieq(mem_live(), before)
    val ok = taken andalso counted andalso lines andalso balanced
    val () = println!(
        "event=doc_work_contracts taken=",
        taken,
        " counted=",
        counted,
        " lines=",
        lines,
        " balanced=",
        balanced,
        " ok=",
        ok
    )
in
    if ok then () else anth_die_void()
end
