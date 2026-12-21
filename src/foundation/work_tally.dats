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
        layout_updates = 0u
    }

implement work_tally_count(t, k) =
    case+ k of
    | CountWrapBuilds() => @{
            wrap_builds = t.wrap_builds + 1u,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds,
            shaped_bytes = t.shaped_bytes,
            shape_heap_allocs = t.shape_heap_allocs,
            shape_calls = t.shape_calls,
            layout_builds = t.layout_builds,
            layout_updates = t.layout_updates
        }
    | CountWrapLines() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines + 1u,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds,
            shaped_bytes = t.shaped_bytes,
            shape_heap_allocs = t.shape_heap_allocs,
            shape_calls = t.shape_calls,
            layout_builds = t.layout_builds,
            layout_updates = t.layout_updates
        }
    | CountPaintRows() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows + 1u,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds,
            shaped_bytes = t.shaped_bytes,
            shape_heap_allocs = t.shape_heap_allocs,
            shape_calls = t.shape_calls,
            layout_builds = t.layout_builds,
            layout_updates = t.layout_updates
        }
    | CountEmbedHits() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits + 1u,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds,
            shaped_bytes = t.shaped_bytes,
            shape_heap_allocs = t.shape_heap_allocs,
            shape_calls = t.shape_calls,
            layout_builds = t.layout_builds,
            layout_updates = t.layout_updates
        }
    | CountEmbedMisses() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses + 1u,
            media_index_builds = t.media_index_builds,
            shaped_bytes = t.shaped_bytes,
            shape_heap_allocs = t.shape_heap_allocs,
            shape_calls = t.shape_calls,
            layout_builds = t.layout_builds,
            layout_updates = t.layout_updates
        }
    | CountMediaIndexBuilds() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds + 1u,
            shaped_bytes = t.shaped_bytes,
            shape_heap_allocs = t.shape_heap_allocs,
            shape_calls = t.shape_calls,
            layout_builds = t.layout_builds,
            layout_updates = t.layout_updates
        }
    | CountShapeCalls() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds,
            shaped_bytes = t.shaped_bytes,
            shape_heap_allocs = t.shape_heap_allocs,
            shape_calls = t.shape_calls + 1u,
            layout_builds = t.layout_builds,
            layout_updates = t.layout_updates
        }
    | CountLayoutBuilds() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds,
            shaped_bytes = t.shaped_bytes,
            shape_heap_allocs = t.shape_heap_allocs,
            shape_calls = t.shape_calls,
            layout_builds = t.layout_builds + 1u,
            layout_updates = t.layout_updates
        }
    | CountLayoutUpdates() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds,
            shaped_bytes = t.shaped_bytes,
            shape_heap_allocs = t.shape_heap_allocs,
            shape_calls = t.shape_calls,
            layout_builds = t.layout_builds,
            layout_updates = t.layout_updates + 1u
        }

(* c with n more, n of 0 or less adding nothing. *)
fn count_more{n:int}(c: uint, n: int(n)):<> uint = if n > 0 then c + g1int2uint_int_uint(n) else c

implement work_tally_add{n}(t, k, n) =
    case+ k of
    | AmountShapedBytes() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds,
            shaped_bytes = count_more(t.shaped_bytes, n),
            shape_heap_allocs = t.shape_heap_allocs,
            shape_calls = t.shape_calls,
            layout_builds = t.layout_builds,
            layout_updates = t.layout_updates
        }
    | AmountShapeHeapAllocs() => @{
            wrap_builds = t.wrap_builds,
            wrap_lines = t.wrap_lines,
            paint_rows = t.paint_rows,
            embed_hits = t.embed_hits,
            embed_misses = t.embed_misses,
            media_index_builds = t.media_index_builds,
            shaped_bytes = t.shaped_bytes,
            shape_heap_allocs = count_more(t.shape_heap_allocs, n),
            shape_calls = t.shape_calls,
            layout_builds = t.layout_builds,
            layout_updates = t.layout_updates
        }

fn report_free(x: WorkReport):<> void =
    case+ x of
    | ~ReportWrapKeptOneRow() => ()
    | ~ReportWrapStoredUnwrapped() => ()
    | ~ReportRowsFull() => ()
    | ~ReportBrokenRow(v) => ()
    | ~ReportShapedRefused(reason, line) => ()
    | ~ReportLineOutsideTable(line) => ()
    | ~ReportWrapStartNegative(v) => ()
    | ~ReportNegativePosition(what, v) => ()
    | ~ReportSpanBaseDirection() => ()
    | ~ReportSpanShaping(code, detail, start, finish, script) => ()
    | ~ReportSpanCoverage(scalar) => ()
    | ~ReportSpanCoverageNone() => ()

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
