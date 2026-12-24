#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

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
    val () = performance_note_total(PERF_WIDTH_QUERIES, t.width_queries)
    val () = performance_note_total(PERF_FONT_ATLAS_UPLOADS, t.atlas_uploads)
    val () = performance_note_total(PERF_AST_PARSES, t.ast_parses)
    val () = performance_note_total(PERF_FOLD_PREPARES, t.fold_prepares)
    val () = performance_note_total(PERF_FOLD_NODE_VISITS, t.fold_node_visits)
    val () = performance_note_total(PERF_VISUAL_INDEX_BUILDS, t.visual_index_builds)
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

fn table_fault_print(fault: TableFault):<1> void =
    case+ fault of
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

fn face_table_name(table: FaceTable):<> string =
    case+ table of
    | FaceTableGdef() => "GDEF"
    | FaceTableGsub() => "GSUB"
    | FaceTableGpos() => "GPOS"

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
    | ~ReportFont(what) => font_report_print(what)
    | ~ReportTableFault(fault) => table_fault_print(fault)
    | ~ReportFaceTableDropped(table, detail) => println!(
            "event=face_table status=rejected table=",
            face_table_name(table),
            " detail=",
            detail,
            " fallback=face_without_table"
        )
    | ~ReportInertLookups(count) => inert_print(count)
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
