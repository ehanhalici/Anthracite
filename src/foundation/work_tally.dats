#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "foundation/work_tally.sats"

implement work_tally_zero() =
    @{
        wrap_builds = 0u,
        wrap_lines = 0u,
        paint_rows = 0u,
        embed_hits = 0u,
        embed_misses = 0u,
        media_index_builds = 0u,
        shaped_bytes = 0u,
        shape_heap_allocs = 0u,
        shape_calls = 0u,
        layout_builds = 0u,
        layout_updates = 0u,
        width_queries = 0u,
        atlas_uploads = 0u,
        ast_parses = 0u,
        fold_prepares = 0u,
        visual_index_builds = 0u,
        fold_node_visits = 0u
    }

(* c with n more, n of 0 or less adding nothing. *)
fn count_more{n:int}(c: uint, n: int(n)):<> uint = if n > 0 then c + g1int2uint_int_uint(n) else c

(* The place of the field each kind counts, the fields numbered in the order of WorkTally. *)
fn count_place(k: WorkCount):<> natLt(17) =
    case+ k of
    | CountWrapBuilds() => 0
    | CountWrapLines() => 1
    | CountPaintRows() => 2
    | CountEmbedHits() => 3
    | CountEmbedMisses() => 4
    | CountMediaIndexBuilds() => 5
    | CountShapeCalls() => 8
    | CountLayoutBuilds() => 9
    | CountLayoutUpdates() => 10
    | CountWidthQueries() => 11
    | CountAtlasUploads() => 12
    | CountAstParses() => 13
    | CountFoldPrepares() => 14
    | CountVisualIndexBuilds() => 15

fn amount_place(k: WorkAmount):<> natLt(17) =
    case+ k of
    | AmountShapedBytes() => 6
    | AmountShapeHeapAllocs() => 7
    | AmountFoldNodeVisits() => 16

(* c, the field at place at, with d more when at is the counted place p. *)
fn place_more(c: uint, p: natLt(17), at: natLt(17), d: uint):<> uint = if p = at then c + d else c

(* The tally with n more in the field at place p, the others copied. *)
fn tally_more{n:int}(t: WorkTally, p: natLt(17), n: int(n)):<> WorkTally = let
    val d = count_more(0u, n)
in
    @{
        wrap_builds = place_more(t.wrap_builds, p, 0, d),
        wrap_lines = place_more(t.wrap_lines, p, 1, d),
        paint_rows = place_more(t.paint_rows, p, 2, d),
        embed_hits = place_more(t.embed_hits, p, 3, d),
        embed_misses = place_more(t.embed_misses, p, 4, d),
        media_index_builds = place_more(t.media_index_builds, p, 5, d),
        shaped_bytes = place_more(t.shaped_bytes, p, 6, d),
        shape_heap_allocs = place_more(t.shape_heap_allocs, p, 7, d),
        shape_calls = place_more(t.shape_calls, p, 8, d),
        layout_builds = place_more(t.layout_builds, p, 9, d),
        layout_updates = place_more(t.layout_updates, p, 10, d),
        width_queries = place_more(t.width_queries, p, 11, d),
        atlas_uploads = place_more(t.atlas_uploads, p, 12, d),
        ast_parses = place_more(t.ast_parses, p, 13, d),
        fold_prepares = place_more(t.fold_prepares, p, 14, d),
        visual_index_builds = place_more(t.visual_index_builds, p, 15, d),
        fold_node_visits = place_more(t.fold_node_visits, p, 16, d)
    }
end

implement work_tally_count(t, k) = tally_more(t, count_place(k), 1)

implement work_tally_add{n}(t, k, n) = tally_more(t, amount_place(k), n)

implement work_font_report_free(x) =
    case+ x of
    | ~ReportOutlineCff(why) => ()
    | ~ReportOutlineSimple(why) => ()
    | ~ReportOutlineCompound(why) => ()
    | ~ReportFaceImageLength() => ()
    | ~ReportFaceMetric(v) => ()
    | ~ReportSourceCounter() => ()
    | ~ReportRegistryCounter() => ()
    | ~ReportEmbeddedCount() => ()
    | ~ReportEmbeddedSize() => ()
    | ~ReportSpanRaster(code) => ()
    | ~ReportTextLayout(detail) => ()
    | ~ReportTextInactive() => ()
    | ~ReportTextNoSession() => ()
    | ~ReportTextSource() => ()
    | ~ReportMetricMiss(length, bucket) => ()

implement work_tally_join(a, b) =
    @{
        wrap_builds = a.wrap_builds + b.wrap_builds,
        wrap_lines = a.wrap_lines + b.wrap_lines,
        paint_rows = a.paint_rows + b.paint_rows,
        embed_hits = a.embed_hits + b.embed_hits,
        embed_misses = a.embed_misses + b.embed_misses,
        media_index_builds = a.media_index_builds + b.media_index_builds,
        shaped_bytes = a.shaped_bytes + b.shaped_bytes,
        shape_heap_allocs = a.shape_heap_allocs + b.shape_heap_allocs,
        shape_calls = a.shape_calls + b.shape_calls,
        layout_builds = a.layout_builds + b.layout_builds,
        layout_updates = a.layout_updates + b.layout_updates,
        width_queries = a.width_queries + b.width_queries,
        atlas_uploads = a.atlas_uploads + b.atlas_uploads,
        ast_parses = a.ast_parses + b.ast_parses,
        fold_prepares = a.fold_prepares + b.fold_prepares,
        visual_index_builds = a.visual_index_builds + b.visual_index_builds,
        fold_node_visits = a.fold_node_visits + b.fold_node_visits
    }

fn report_free(x: WorkReport):<> void =
    case+ x of
    | ~ReportWrapKeptOneRow() => ()
    | ~ReportWrapStoredUnwrapped() => ()
    | ~ReportRowsFull() => ()
    | ~ReportBrokenRow(v) => ()
    | ~ReportBrokenRecord(_) => ()
    | ~ReportOverSettled(_) => ()
    | ~ReportShapedRefused(reason, line) => ()
    | ~ReportLineOutsideTable(line) => ()
    | ~ReportNegativePosition(what, v) => ()
    | ~ReportSpanShaping(code, detail, start, finish, script) => ()
    | ~ReportSpanCoverage(scalar) => ()
    | ~ReportSpanCoverageNone() => ()
    | ~ReportFont(what) => work_font_report_free(what)
    | ~ReportTableFault(fault) => ()
    | ~ReportFaceTableDropped(_, _) => ()
    | ~ReportInertLookups(count) => ()
    | ~ReportTableRejected(event, reason, key, value) => ()
    | ~ReportParseNodeLimit() => ()
    | ~ReportParseTextRange() => ()
    | ~ReportParseStartOutside(from, text) => ()
    | ~ReportLinesOutsideCapacity() => ()
    | ~ReportLayoutBeyond(_) => ()
    | ~ReportLayoutValue(_, _, _) => ()
    | ~ReportLayoutBeyondInt(_, _) => ()
    | ~ReportLayoutDirtyPastEnd(_, _) => ()
    | ~ReportStoredValue(reason, field, v) => ()

fun reports_free{n:nat} .<n>. (xs: WorkReportList(n)):<> void =
    case+ xs of
    | ~WorkReportsNil() => ()
    | ~WorkReportsCons(x, rest) => let
            val () = report_free(x)
        in
            reports_free(rest)
        end

implement work_reports_free{n}(xs) = reports_free(xs)

implement work_reports_add(xs, x) = xs := WorkReportsCons(x, xs)

fun reports_reverse{n,m:nat} .<n>. (
    rest: WorkReportList(n),
    done: WorkReportList(m)
):<> WorkReportList(n + m) =
    case+ rest of
    | ~WorkReportsNil() => done
    | ~WorkReportsCons(x, more) => reports_reverse(more, WorkReportsCons(x, done))

implement work_reports_in_order{n}(xs) = reports_reverse(xs, WorkReportsNil())

(* Field by field: a whole record with a linear field moved out has another C type than the record
   stored back. *)
implement pending_work_take(w) = let
    val tally = w.tally
    val reports = w.reports
    val () = w.tally := work_tally_zero()
    val () = w.reports := WorkReportsNil()
in
    @{tally = tally, reports = reports}
end

implement pending_work_none() = @{tally = work_tally_zero(), reports = WorkReportsNil()}

(* The reports of xs with those of older behind them. *)
fun reports_before{n,m:nat} .<n>. (
    xs: &WorkReportList(n) >> WorkReportList(n + m),
    older: WorkReportList(m)
):<!wrt> void =
    case+ xs of
    | ~WorkReportsNil() => xs := older
    | @WorkReportsCons(_, rest) => let
            val () = reports_before(rest, older)
        in
            fold@(xs)
        end

implement pending_work_join(into, later) = let
    val () = into.tally := work_tally_join(into.tally, later.tally)
    var reports = later.reports
    val () = reports_before(reports, into.reports)
in
    into.reports := reports
end
