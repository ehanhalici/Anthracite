#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "foundation/work_tally.sats"
staload "data_font/resources/font.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_work.sats"
staload "core_runtime/performance.sats"
staload "os/diag.sats"
staload "core_runtime/work_publish.sats"

implement work_publish(t) = let
    val () = performance_note_total(PERF_WRAP_BUILDS, t.wrap_builds)
    val () = performance_note_total(PERF_WRAP_LINES, t.wrap_lines)
    val () = performance_note_total(PERF_PAINT_ROWS, t.paint_rows)
    val () = performance_note_total(PERF_EMBED_HITS, t.embed_hits)
    val () = performance_note_total(PERF_EMBED_MISSES, t.embed_misses)
    (* each miss loads one embedded note (embed_take); the other loads are counted where they
       are logged (document_log.dats) *)
    val () = performance_note_total(PERF_DOCUMENT_LOADS, t.embed_misses)
    val () = performance_note_total(PERF_SHAPED_BYTES, t.shaped_bytes)
    val () = performance_note_total(PERF_SHAPE_HEAP_ALLOCS, t.shape_heap_allocs)
    val () = performance_note_total(PERF_SHAPE_CALLS, t.shape_calls)
    val () = performance_note_total(PERF_LAYOUT_BUILDS, t.layout_builds)
    val () = performance_note_total(PERF_LAYOUT_UPDATES, t.layout_updates)
    val () = performance_note_total(PERF_AST_PARSES, t.ast_parses)
    val () = performance_note_total(PERF_FOLD_PREPARES, t.fold_prepares)
    val () = performance_note_total(PERF_FOLD_NODE_VISITS, t.fold_node_visits)
    val () = performance_note_total(PERF_VISUAL_INDEX_BUILDS, t.visual_index_builds)
in
    performance_note_total(PERF_MEDIA_INDEX_BUILDS, t.media_index_builds)
end

fn report_print(x: WorkReport):<1> void =
    case+ x of
    | ~ReportWrapKeptOneRow() =>
        log_warn("visual_wrap", "line too long for break tables; kept as one row", "")
    | ~ReportWrapStoredUnwrapped() =>
        log_warn("visual_wrap", "line too long for break tables; stored unwrapped", "")
    | ~ReportRowsFull() => log_error(
            "visual_wrap",
            "row table full or line outside the projection; the remaining lines have no rows",
            ""
        )
    | ~ReportBrokenRecord(word) =>
        println!("event=visual_rows_at status=rejected reason=broken_record word=", word)
    | ~ReportOverSettled(v) =>
        println!("event=visual_rows_set_pending status=rejected reason=negative_count value=", v)
    | ~ReportBrokenRow(v) =>
        println!("event=visual_shaped status=rejected reason=broken_row value=", v)
    | ~ReportShapedRefused(reason, line) =>
        println!("event=visual_shaped status=rejected reason=", reason, " line=", line)
    | ~ReportLineOutsideTable(line) =>
        println!("event=visual_pending status=failed reason=line_outside_table line=", line)
    | ~ReportNegativePosition(what, v) => println!(
            "event=visual_projection status=rejected reason=negative_position what=",
            what,
            " value=",
            v
        )
    | ~ReportSpanShaping(code, detail, start, finish, script) => println!(
            "event=native_span_shaping reason_code=",
            code,
            " detail=",
            detail,
            " source_start=",
            start,
            " source_end=",
            finish,
            " script=",
            script
        )
    | ~ReportSpanCoverage(scalar) => println!("event=native_span_coverage first_scalar=", scalar)
    | ~ReportSpanCoverageNone() => println!("event=native_span_coverage first_scalar=none")
    | ~ReportTableRejected(event, reason, key, value) =>
        println!("event=", event, " status=rejected reason=", reason, " ", key, "=", value)
    | ~ReportParseNodeLimit() => println!("event=parse status=failed reason=node_limit")
    | ~ReportParseTextRange() => println!("event=parse status=failed reason=text_range")
    | ~ReportParseStartOutside(from, text) =>
        println!("event=parse status=failed reason=text_range from=", from, " text=", text)
    | ~ReportLinesOutsideCapacity() =>
        println!("event=lines_length status=failed reason=outside_capacity")
    | ~ReportLayoutBeyond(field) =>
        println!("event=layout_put status=rejected reason=beyond_buffer field=", field)
    | ~ReportLayoutValue(event, reason, value) =>
        println!("event=", event, " status=rejected reason=", reason, " value=", value)
    | ~ReportLayoutBeyondInt(source, value) => println!(
            "event=doc_layout status=rejected reason=beyond_int source=",
            source,
            " value=",
            value
        )
    | ~ReportLayoutDirtyPastEnd(first, lines) => println!(
            "event=doc_layout_update status=rejected reason=dirty_range_past_end first=",
            first,
            " lines=",
            lines
        )
    | ~ReportStoredValue(reason, field, v) => println!(
            "event=stored_value status=rejected reason=",
            reason,
            " field=",
            field,
            " value=",
            v
        )

fun reports_print{n:nat} .<n>. (xs: WorkReportList(n)):<1> void =
    case+ xs of
    | ~WorkReportsNil() => ()
    | ~WorkReportsCons(x, rest) => let
            val () = report_print(x)
        in
            reports_print(rest)
        end

implement work_reports_print(xs) = reports_print(xs)

implement pending_work_publish(work) = let
    val () = work_publish(work.tally)
in
    work_reports_print(work_reports_in_order(work.reports))
end

implement doc_work_publish(d) = pending_work_publish(doc_work_take(d))

implement font_work_publish(f) = let
    val () = work_publish(font_tally_take(f))
in
    work_reports_print(font_reports_take(f))
end

implement font_work_publish_slot(slot) =
    case+ slot of
    | Some_vt(f) => font_work_publish(f)
    | None_vt() => ()
