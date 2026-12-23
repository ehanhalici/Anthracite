(* The size limits of the document and its tables, at the size where each one starts:

   - no argument: a Markdown table of 70 columns. The projection keeps a width for every column of
     the table (an array made for the table's own column count, no fixed column limit), so all 70
     columns are padded to the widest cell of their column and none is cut.
   - one argument: an insertion of 2^30 bytes (one past the text limit SZ_MAX = 2^30 - 1) ends the
     process before a byte is copied (mem capacity_refused, requested=1073741825);
   - two arguments: an insertion of I32_MAX bytes, the same (requested=2147483647).
   The two insertions read no byte from their source: the refusal comes first. "not_stopped"
   is printed only if one of them returns (expect_size_limit_abort.cmake). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "data_text/source/text_source.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/visual_rows.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "foundation/work_tally.sats"
staload "core_runtime/work_publish.sats"
staload "ui_workspace/common/ui_common.sats"
#include "support/test_text_scan.hats"

macdef TABLE_COLUMN_COUNT = 70

fun proj_key(): VisualKey =
    @{
        version = 1,
        width = 600,
        px = 18,
        height = 22,
        ascent = 16,
        primary = 1,
        fallback = 1,
        symbol = 1,
        emoji = 1,
        primaryGeneration = 0,
        fallbackGeneration = 0,
        symbolGeneration = 0,
        emojiGeneration = 0,
        projection = VisualRendered(),
        sourceStart = 0,
        sourceFinish = 0,
        rawStart = ~1,
        rawFinish = ~1,
        build = 1
    }

(* One row of cells: "| c | c | ... |\n", cell c for every column. *)
fun row_cells{k:nat} .<k>. (b: &Buf >> _, k: int(k), cell: string): void =
    if k > 0 then let
        val () = buffer_append_string(b, " ")
        val () = buffer_append_string(b, cell)
        val () = buffer_append_string(b, " |")
    in
        row_cells(b, k - 1, cell)
    end else
        ()

fun row(b: &Buf >> _, cell: string): void = let
    val () = buffer_append_string(b, "|")
    val () = row_cells(b, TABLE_COLUMN_COUNT, cell)
in
    buffer_append_string(b, "\n")
end

fun table_source(): Buf = let
    var b = buf_make(0)
    val () = row(b, "h")
    val () = row(b, "---")
    val () = row(b, "wide")
in
    b
end

(* k copies of piece after the bytes of b. *)
fun repeat{k:nat} .<k>. (b: &Buf >> _, k: int(k), piece: string): void =
    if k > 0 then let
        val () = buffer_append_string(b, piece)
    in
        repeat(b, k - 1, piece)
    end else
        ()

(* The projection: every column padded to "wide" (and its delimiter cell drawn as six rules). *)
fun table_expected(): Buf = let
    var b = buf_make(0)
    val () = buffer_append_string(b, "│")
    val () = repeat(b, TABLE_COLUMN_COUNT, " h    │")
    val () = buffer_append_string(b, "\n│")
    val () = repeat(b, TABLE_COLUMN_COUNT, "──────│")
    val () = buffer_append_string(b, "\n│")
    val () = repeat(b, TABLE_COLUMN_COUNT, " wide │")
    val () = buffer_append_string(b, "\n")
in
    b
end

fun table_case(): int = let
    var d: Doc = doc_open()
    var input = table_source()
    val n = buf_len(input)
    val () = doc_insert_buf(d, input)
    var notes1: WorkReports
    val rows = visual_projection_make(d, proj_key(), notes1)
    val () = work_reports_print(notes1)
    val+ VisualRows(text, _, _, _, _, _, _) = rows
    val expected = table_expected()
    val same = buffer_equal_from(text, expected, 0)
    val () = println!("event=size_limit_contracts case=table_70_columns same=", same)
    val () = buf_free(expected)
    val () = visual_rows_dispose(rows)
    val () = buf_free(input)
    val () = pending_work_publish(doc_free(d))
in
    if same then 0 else 1
end

fun insert_past_limit(n: Nat): void = let
    var d: Doc = doc_open()
    val () = doc_insert(d, the_null_ptr, n)
    val () = println!("event=size_limit_contracts not_stopped length=", n)
in
    pending_work_publish(doc_free(d))
end

implement main0(argc, argv) =
    if argc = 2 then
        insert_past_limit(1073741824)
    else if argc = 3 then
        insert_past_limit(2147483647)
    else let
        val errors = table_case()
        val () = println!("event=size_limit_contracts errors=", errors)
    in
        if errors > 0 then exit(1) else ()
    end
