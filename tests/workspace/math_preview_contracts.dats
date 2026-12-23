#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"
staload "data_ast/document/doc.sats"
staload "data_text/utf8/utf8.sats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/layout/visual_rows.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "foundation/work_tally.sats"
staload "core_runtime/work_publish.sats"
staload "ui_workspace/render/ui_render.sats"
staload "ui_workspace/common/ui_common.sats"
#include "support/test_text_scan.hats"

fun valid(b: !Buf): bool =
    case+ text_decode(b, buf_len(b)) of
    | ~InvalidTextSpan() => false
    | ~DecodedText(scalars) => let
            val errors = scalar_errors(scalars)
            val () = scalar_dispose(scalars)
        in
            ieq(errors, 0)
        end

fun matches(b: !Buf, expected: string): bool =
    case+ strlen_of(expected) of
    | ~StrlenFits(length) =>
        ieq(buf_len(b), length) andalso test_text_token_is(b, 0, length, expected) andalso valid(b)
    | ~StrlenTooLong() => false

fun check(source: string, expected: string): int = let
    var d: Doc = doc_open()
    var input = buf_make(0)
    var output = buf_make(0)
    val () = buffer_append_string(input, source)
    val n = buf_len(input)
    val () = doc_insert_buf(d, input)
    val () = buffer_append_string(output, "prefix:")
    val () = math_append_preview(d, 0, n, output)
    val ok = matches(output, expected)
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(input)
    val () = buf_free(output)
in
    if ok then 0 else 1
end

fun proj_key(raw_line: RawFirst): VisualKey =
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
        rawStart = raw_line,
        rawFinish = raw_line,
        build = 1
    }

fun check_projection(source: string, raw_line: RawFirst, expected: string): int = let
    var d: Doc = doc_open()
    var input = buf_make(0)
    val () = buffer_append_string(input, source)
    val n = buf_len(input)
    val () = doc_insert_buf(d, input)
    var notes1: WorkReports
    val rows = visual_projection_make(d, proj_key(raw_line), notes1)
    val () = work_reports_print(notes1)
    val+ VisualRows(text, _, _, _, _, _, _) = rows
    val ok = matches(text, expected)
    val () = visual_rows_dispose(rows)
    val () = buf_free(input)
    val () = pending_work_publish(doc_free(d))
in
    if ok then 0 else 1
end

implement main0() = let
    val before = mem_live()
    val errors =
        check("x^{∞}+y_{İ}", "prefix:x^∞+y_İ")
            + check("q^𝛼+r_ب", "prefix:q^𝛼+r_ب")
            + check("x^2+y_1", "prefix:x²+y₁")
            + check("x^{∞", "prefix:x^∞")
            + check("", "prefix:")
            + check("\\sqrt{x^2}+\\alpha+\\frac{a}{b}", "prefix:√(x²)+α+(a) / (b)")
            + check_projection("- madde\n", ~1, "• madde\n")
            + check_projection("* yildiz\n", ~1, "• yildiz\n")
            + check_projection("+ arti\n", ~1, "• arti\n")
            + check_projection("- raw\n", 0, "- raw\n")
            + check_projection("\\- esc\n", ~1, "- esc\n")
            + check_projection("> quote\n", ~1, "quote\n")
            + check_projection("| a | b |\n", ~1, "| a | b |\n")
            + check_projection("1. bir\n", ~1, "1. bir\n")
            + check_projection("12) on iki\n", ~1, "12) on iki\n")
            + check_projection("1. bir\n- madde\n", ~1, "1. bir\n• madde\n")
    val balanced = ieq(before, mem_live())
    val () = println!("event=math_preview errors=", errors, " balanced=", balanced)
in
    if igt(errors, 0) orelse not(balanced) then
        exit(1)
    else
        ()
end
