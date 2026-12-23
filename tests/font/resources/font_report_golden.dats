(* The reports a Font holds until the shell logs them (foundation/work_tally.sats, FontReport): a line
   of each kind and reason, as core_runtime/work_publish.dats prints it; then the reports the
   text and metrics faces leave on a Font, published together in the order they were made. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "flag.sats"
staload "foundation/work_tally.sats"
staload "core_runtime/work_publish.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/text/font_text_metrics.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/text/private/font_text_dispatch.sats"

fun noted(f: !Font, x: FontReport): void = font_report(f, ReportFont(x))

fun outline_lines(f: !Font): void = let
    val () = noted(f, ReportOutlineCff(CffOperationBudget()))
    val () = noted(f, ReportOutlineCff(CffOperand()))
    val () = noted(f, ReportOutlineCff(CffOperator()))
    val () = noted(f, ReportOutlineCff(CffFontMatrix()))
    val () = noted(f, ReportOutlineSimple(SimpleTooManyContours()))
    val () = noted(f, ReportOutlineSimple(SimpleEndPointsCut()))
    val () = noted(f, ReportOutlineSimple(SimpleInstructionLengthCut()))
    val () = noted(f, ReportOutlineSimple(SimpleInstructionsCut()))
    val () = noted(f, ReportOutlineSimple(SimpleTooManyPoints()))
    val () = noted(f, ReportOutlineSimple(SimplePointTableFull()))
    val () = noted(f, ReportOutlineSimple(SimpleCoordinatesCut()))
    val () = noted(f, ReportOutlineCompound(CompoundDepth()))
    val () = noted(f, ReportOutlineCompound(CompoundHeaderCut()))
in
    noted(f, ReportOutlineCompound(CompoundComponent()))
end

fun face_lines(f: !Font): void = let
    val () = noted(f, ReportFaceImageLength())
    val () = noted(f, ReportFaceMetric(~200))
    val () = noted(f, ReportSourceCounter())
    val () = noted(f, ReportRegistryCounter())
    val () = noted(f, ReportEmbeddedCount())
in
    noted(f, ReportEmbeddedSize())
end

fun text_lines(f: !Font): void = let
    val () = noted(f, ReportSpanRaster(3))
    val () = noted(f, ReportTextLayout(9))
    val () = noted(f, ReportTextInactive())
    val () = noted(f, ReportTextNoSession())
    val () = noted(f, ReportTextSource())
    val () = noted(f, ReportMetricMiss(12, 34))
in
    noted(f, ReportNegativeHit(~7))
end

(* A text asked of a Font without a session, one that could not be laid out or drawn, a bad slice. *)
fun text_refusals(f: !Font): void = let
    val b = buf_make(4)
    val width = font_text_result_pixels(f, font_text_width(f, b, 0))
    val () = buf_free(b)
    val none = font_text_inactive(f)
    val slice = font_text_source_rejected(f)
    val drawn = font_text_result_pixels(f, font_text_raster_pixels(f, FontRunOverflow(), 5))
    val laid = font_text_result_pixels(f, font_text_layout_error(SpanParagraph()))
    val whole = font_text_result_pixels(f, font_text_raster_pixels(f, FontRunReady(), 5))
in
    println!("widths=", width + none + slice + drawn + laid, " whole=", whole)
end

(* A width asked of an empty table: a report when its misses are traced, none when they are not. *)
fun metric_miss(f: !Font, trace: Toggle): void = let
    val metrics = font_text_metrics_make_small(trace)
    var b: Buf = buf_make(4)
    val () = buf_push(b, 65)
    val read = font_text_metrics_lookup(metrics, f, b, 1, 16)
    val () = buf_free(b)
    val () = font_text_metrics_dispose(metrics)
in
    println!("found=", read.found)
end

implement main0() = let
    val f = font_open()
    val () = println!("section lines")
    val () = outline_lines(f)
    val () = face_lines(f)
    val () = text_lines(f)
    val () = font_work_publish(f)
    val () = println!("section text")
    val () = text_refusals(f)
    val () = font_work_publish(f)
    val () = println!("section metrics")
    val () = metric_miss(f, On())
    val () = metric_miss(f, Off())
    val () = font_work_publish(f)
in
    font_free(f)
end
