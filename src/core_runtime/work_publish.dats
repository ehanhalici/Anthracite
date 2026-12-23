#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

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
    val () = performance_note_total(PERF_WIDTH_QUERIES, t.width_queries)
    val () = performance_note_total(PERF_FONT_ATLAS_UPLOADS, t.atlas_uploads)
in
    performance_note_total(PERF_MEDIA_INDEX_BUILDS, t.media_index_builds)
end

fn cff_reason(why: CffRefusal):<> string =
    case+ why of
    | CffOperationBudget() => "operation_budget"
    | CffOperand() => "operand"
    | CffOperator() => "operator"
    | CffFontMatrix() => "font_matrix"

fn simple_reason(why: SimpleRefusal):<> string =
    case+ why of
    | SimpleTooManyContours() => "too_many_contours"
    | SimpleEndPointsCut() => "truncated_end_points"
    | SimpleInstructionLengthCut() => "truncated_instruction_length"
    | SimpleInstructionsCut() => "truncated_instructions"
    | SimpleTooManyPoints() => "too_many_points"
    | SimplePointTableFull() => "point_table_full"
    | SimpleCoordinatesCut() => "truncated_coordinates"

fn compound_print(why: CompoundRefusal):<1> void =
    case+ why of
    | CompoundDepth() => println!(
            "event=font_outline_compound status=rejected reason=component_depth fallback=empty_glyph"
        )
    | CompoundHeaderCut() => println!(
            "event=font_outline_compound status=rejected reason=glyph_header_truncated fallback=empty_glyph"
        )
    | CompoundComponent() => println!(
            "event=font_outline_compound status=rejected reason=invalid_component fallback=remaining_components_dropped"
        )

fn font_report_print(x: FontReport):<1> void =
    case+ x of
    | ~ReportOutlineCff(why) => println!(
            "event=font_outline_cff status=rejected reason=",
            cff_reason(why),
            " fallback=empty_glyph"
        )
    | ~ReportOutlineSimple(why) => println!(
            "event=font_outline_simple status=rejected reason=",
            simple_reason(why),
            " fallback=empty_glyph"
        )
    | ~ReportOutlineCompound(why) => compound_print(why)
    | ~ReportFaceImageLength() =>
        println!("event=font_file_read status=rejected reason=image_length_mismatch fallback=zero")
    | ~ReportFaceMetric(v) => println!(
            "event=font_document_metrics status=rejected reason=negative_face_metric value=",
            v
        )
    | ~ReportSourceCounter() =>
        println!("event=font_source_next status=rejected reason=counter_wrapped")
    | ~ReportRegistryCounter() =>
        println!("event=font_registry_next status=rejected reason=negative_counter")
    | ~ReportEmbeddedCount() =>
        println!("event=embedded_font_count status=rejected reason=negative_count")
    | ~ReportEmbeddedSize() =>
        println!("event=embedded_font_read status=rejected reason=negative_size")
    | ~ReportSpanRaster(code) => println!("event=native_span_raster reason_code=", code)
    | ~ReportTextLayout(detail) =>
        println!("event=native_text_dispatch reason=layout detail=", detail)
    | ~ReportTextInactive() => println!("event=native_text_dispatch reason=inactive")
    | ~ReportTextNoSession() => println!("event=font_text status=failed reason=no_native_session")
    | ~ReportTextSource() => println!("event=font_text status=failed reason=invalid_source")
    | ~ReportMetricMiss(length, bucket) =>
        println!("event=metric_miss length=", length, " bucket=", bucket)
    | ~ReportNegativeHit(v) =>
        println!("event=int_range status=rejected op=font_span_hit value=", v)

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
    | ~ReportFont(what) => font_report_print(what)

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
