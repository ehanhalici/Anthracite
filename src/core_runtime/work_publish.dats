#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "foundation/work_tally.sats"
staload "data_font/resources/font.sats"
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
in
    performance_note_total(PERF_MEDIA_INDEX_BUILDS, t.media_index_builds)
end

fn table_fault_print(fault: TableFault):<1> void =
    case+ fault of
    | FaultNone() => ()
    | FaultShapeImage() =>
        println!("event=native_shape status=rejected reason=image_shorter_than_cache")
    | FaultDevice() => println!("event=device status=rejected reason=descriptor_outside_image")
    | FaultContextSet() =>
        println!("event=context_set_match status=rejected reason=set_outside_image")
    | FaultContextRule() =>
        println!("event=context_rule status=rejected reason=pattern_outside_span")
    | FaultContextAction() =>
        println!("event=context_action status=rejected reason=record_outside_span")
    | FaultSequence() =>
        println!("event=sequence_query status=rejected reason=sequence_outside_image")
    | FaultLigatureTable() =>
        println!("event=gsub_ligature status=rejected reason=table_outside_image")
    | FaultLigatureOffset() =>
        println!("event=gsub_ligature status=rejected reason=offset_outside_image")
    | FaultLigatureRule() =>
        println!("event=ligature_match status=rejected reason=rule_outside_set")

fun inert_print{n:nat} .<n>. (count: int(n)):<1> void =
    if count = 0 then
        ()
    else let
        val () = println!(
            "event=gsub_multiple status=inert reason=deleting_sequence fallback=lookup_without_subtables"
        )
    in
        inert_print(count - 1)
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
    | ~ReportTableFault(fault) => table_fault_print(fault)
    | ~ReportInertLookups(count) => inert_print(count)

fun reports_print{n:nat} .<n>. (xs: WorkReportList(n)):<1> void =
    case+ xs of
    | ~WorkReportsNil() => ()
    | ~WorkReportsCons(x, rest) => let
            val () = report_print(x)
        in
            reports_print(rest)
        end

implement work_reports_print(xs) = reports_print(xs)

implement font_work_publish(f) = let
    val () = work_publish(font_tally_take(f))
in
    work_reports_print(font_reports_take(f))
end

implement font_work_publish_slot(slot) =
    case+ slot of
    | Some_vt(f) => font_work_publish(f)
    | None_vt() => ()
