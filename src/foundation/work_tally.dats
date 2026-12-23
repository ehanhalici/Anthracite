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
        atlas_uploads = 0u
    }

(* c with n more, n of 0 or less adding nothing. *)
fn count_more{n:int}(c: uint, n: int(n)):<> uint = if n > 0 then c + g1int2uint_int_uint(n) else c

(* The place of the field each kind counts, the fields numbered in the order of WorkTally. *)
fn count_place(k: WorkCount):<> natLt(13) =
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

fn amount_place(k: WorkAmount):<> natLt(13) =
    case+ k of
    | AmountShapedBytes() => 6
    | AmountShapeHeapAllocs() => 7

(* c, the field at place at, with d more when at is the counted place p. *)
fn place_more(c: uint, p: natLt(13), at: natLt(13), d: uint):<> uint = if p = at then c + d else c

(* The tally with n more in the field at place p, the others copied. *)
fn tally_more{n:int}(t: WorkTally, p: natLt(13), n: int(n)):<> WorkTally = let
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
        atlas_uploads = place_more(t.atlas_uploads, p, 12, d)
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

fn report_free(x: WorkReport):<> void =
    case+ x of
    | ~ReportWrapKeptOneRow() => ()
    | ~ReportWrapStoredUnwrapped() => ()
    | ~ReportRowsFull() => ()
    | ~ReportBrokenRow(v) => ()
    | ~ReportShapedRefused(reason, line) => ()
    | ~ReportLineOutsideTable(line) => ()
    | ~ReportNegativePosition(what, v) => ()
    | ~ReportSpanShaping(code, detail, start, finish, script) => ()
    | ~ReportSpanCoverage(scalar) => ()
    | ~ReportSpanCoverageNone() => ()
    | ~ReportFont(what) => work_font_report_free(what)
    | ~ReportTableFault(fault) => ()
    | ~ReportInertLookups(count) => ()

fun reports_free{n:nat} .<n>. (xs: WorkReportList(n)):<> void =
    case+ xs of
    | ~WorkReportsNil() => ()
    | ~WorkReportsCons(x, rest) => let
            val () = report_free(x)
        in
            reports_free(rest)
        end

implement work_reports_free{n}(xs) = reports_free(xs)

fun reports_reverse{n,m:nat} .<n>. (
    rest: WorkReportList(n),
    done: WorkReportList(m)
):<> WorkReportList(n + m) =
    case+ rest of
    | ~WorkReportsNil() => done
    | ~WorkReportsCons(x, more) => reports_reverse(more, WorkReportsCons(x, done))

implement work_reports_in_order{n}(xs) = reports_reverse(xs, WorkReportsNil())
