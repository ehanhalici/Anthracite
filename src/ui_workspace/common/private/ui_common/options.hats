(* ---- The settings window's choices (ui_common.sats) ------------------------------ *)

implement run_prefs_default() =
    @{
        autosave_on = 1,
        autosave_s = 10,
        workers = 0,
        search_threads = 1,
        parallel_wrap = 1,
        tab_cache = 1,
        closed_max = 32,
        closed_mb = 256,
        tree_row = 32,
        tree_indent = 22,
        tip_ms = 500,
        merge_scale = 150,
        merge_context = 3,
        indent = 2,
        page_lines = 15,
        wheel_px = 48,
        wheel_rows = 3,
        double_click_ms = 500,
        trace_frames = 0,
        trace_metrics = 0,
        jitter = 0,
        counters = 0
    }

implement opt_at(i) =
    if ieq(i, 0) then
        OptAutosaveOn
    else if ieq(i, 1) then
        OptAutosave
    else if ieq(i, 2) then
        OptWorkers
    else if ieq(i, 3) then
        OptSearch
    else if ieq(i, 4) then
        OptWrap
    else if ieq(i, 5) then
        OptTabCache
    else if ieq(i, 6) then
        OptClosedMax
    else if ieq(i, 7) then
        OptClosedMb
    else if ieq(i, 8) then
        OptTreeRow
    else if ieq(i, 9) then
        OptTreeIndent
    else if ieq(i, 10) then
        OptTipMs
    else if ieq(i, 11) then
        OptMergeScale
    else if ieq(i, 12) then
        OptMergeContext
    else if ieq(i, 13) then
        OptIndent
    else if ieq(i, 14) then
        OptPageLines
    else if ieq(i, 15) then
        OptWheelPx
    else if ieq(i, 16) then
        OptWheelRows
    else if ieq(i, 17) then
        OptDoubleClick
    else if ieq(i, 18) then
        OptTraceFrames
    else if ieq(i, 19) then
        OptTraceMetrics
    else if ieq(i, 20) then
        OptJitter
    else
        OptCounters

implement opt_get(run, o) =
    case+ o of
    | OptAutosaveOn() => run.autosave_on
    | OptAutosave() => run.autosave_s
    | OptWorkers() => run.workers
    | OptSearch() => run.search_threads
    | OptWrap() => run.parallel_wrap
    | OptTabCache() => run.tab_cache
    | OptClosedMax() => run.closed_max
    | OptClosedMb() => run.closed_mb
    | OptTreeRow() => run.tree_row
    | OptTreeIndent() => run.tree_indent
    | OptTipMs() => run.tip_ms
    | OptMergeScale() => run.merge_scale
    | OptMergeContext() => run.merge_context
    | OptIndent() => run.indent
    | OptPageLines() => run.page_lines
    | OptWheelPx() => run.wheel_px
    | OptWheelRows() => run.wheel_rows
    | OptDoubleClick() => run.double_click_ms
    | OptTraceFrames() => run.trace_frames
    | OptTraceMetrics() => run.trace_metrics
    | OptJitter() => run.jitter
    | OptCounters() => run.counters

implement opt_default(o) =
    case+ o of
    | OptAutosaveOn() => 1
    | OptAutosave() => 10
    | OptWorkers() => 0
    | OptSearch() => 1
    | OptWrap() => 1
    | OptTabCache() => 1
    | OptClosedMax() => 32
    | OptClosedMb() => 256
    | OptTreeRow() => 32
    | OptTreeIndent() => 22
    | OptTipMs() => 500
    | OptMergeScale() => 150
    | OptMergeContext() => 3
    | OptIndent() => 2
    | OptPageLines() => 15
    | OptWheelPx() => 48
    | OptWheelRows() => 3
    | OptDoubleClick() => 500
    | OptTraceFrames() => 0
    | OptTraceMetrics() => 0
    | OptJitter() => 0
    | OptCounters() => 0

implement opt_min(o) =
    case+ o of
    | OptAutosaveOn() => 0
    | OptAutosave() => 1
    | OptWorkers() => 0
    | OptSearch() => 1
    | OptWrap() => 0
    | OptTabCache() => 0
    | OptClosedMax() => 1
    | OptClosedMb() => 16
    | OptTreeRow() => 20
    | OptTreeIndent() => 8
    | OptTipMs() => 0
    | OptMergeScale() => 100
    | OptMergeContext() => 0
    | OptIndent() => 1
    | OptPageLines() => 3
    | OptWheelPx() => 8
    | OptWheelRows() => 1
    | OptDoubleClick() => 100
    | OptTraceFrames() => 0
    | OptTraceMetrics() => 0
    | OptJitter() => 0
    | OptCounters() => 0

implement opt_max(o) =
    case+ o of
    | OptAutosaveOn() => 1
    | OptAutosave() => 600
    | OptWorkers() => 32
    | OptSearch() => 32
    | OptWrap() => 1
    | OptTabCache() => 1
    | OptClosedMax() => 32
    | OptClosedMb() => 256
    | OptTreeRow() => 64
    | OptTreeIndent() => 48
    | OptTipMs() => 3000
    | OptMergeScale() => 300
    | OptMergeContext() => 20
    | OptIndent() => 8
    | OptPageLines() => 100
    | OptWheelPx() => 200
    | OptWheelRows() => 10
    | OptDoubleClick() => 1500
    | OptTraceFrames() => 1
    | OptTraceMetrics() => 1
    | OptJitter() => 1
    | OptCounters() => 1

implement opt_key(o) =
    case+ o of
    | OptAutosaveOn() => "\"autosave_enabled\""
    | OptAutosave() => "\"autosave_seconds\""
    | OptWorkers() => "\"worker_threads\""
    | OptSearch() => "\"search_threads\""
    | OptWrap() => "\"parallel_wrap\""
    | OptTabCache() => "\"tab_cache\""
    | OptClosedMax() => "\"closed_tabs_max\""
    | OptClosedMb() => "\"closed_tabs_mb\""
    | OptTreeRow() => "\"tree_row_px\""
    | OptTreeIndent() => "\"tree_indent_px\""
    | OptTipMs() => "\"tooltip_delay_ms\""
    | OptMergeScale() => "\"merge_scale_percent\""
    | OptMergeContext() => "\"merge_context_lines\""
    | OptIndent() => "\"indent_spaces\""
    | OptPageLines() => "\"page_lines\""
    | OptWheelPx() => "\"wheel_scroll_px\""
    | OptWheelRows() => "\"wheel_scroll_rows\""
    | OptDoubleClick() => "\"double_click_ms\""
    | OptTraceFrames() => "\"trace_frames\""
    | OptTraceMetrics() => "\"trace_metric_misses\""
    | OptJitter() => "\"thread_jitter\""
    | OptCounters() => "\"worker_counters\""

implement opt_kind(o) =
    case+ o of
    | OptAutosaveOn() => "config.prefs.autosave_enabled"
    | OptAutosave() => "config.prefs.autosave_seconds"
    | OptWorkers() => "config.prefs.worker_threads"
    | OptSearch() => "config.prefs.search_threads"
    | OptWrap() => "config.prefs.parallel_wrap"
    | OptTabCache() => "config.prefs.tab_cache"
    | OptClosedMax() => "config.prefs.closed_tabs_max"
    | OptClosedMb() => "config.prefs.closed_tabs_mb"
    | OptTreeRow() => "config.prefs.tree_row_px"
    | OptTreeIndent() => "config.prefs.tree_indent_px"
    | OptTipMs() => "config.prefs.tooltip_delay_ms"
    | OptMergeScale() => "config.prefs.merge_scale_percent"
    | OptMergeContext() => "config.prefs.merge_context_lines"
    | OptIndent() => "config.prefs.indent_spaces"
    | OptPageLines() => "config.prefs.page_lines"
    | OptWheelPx() => "config.prefs.wheel_scroll_px"
    | OptWheelRows() => "config.prefs.wheel_scroll_rows"
    | OptDoubleClick() => "config.prefs.double_click_ms"
    | OptTraceFrames() => "config.prefs.trace_frames"
    | OptTraceMetrics() => "config.prefs.trace_metric_misses"
    | OptJitter() => "config.prefs.thread_jitter"
    | OptCounters() => "config.prefs.worker_counters"

(* The record with one field replaced by a value already in range. *)
fun opt_store(run: RunPrefs, o: Opt, v: OptValue): RunPrefs = let
    var r: RunPrefs = run
    val () = (
        case+ o of
        | OptAutosaveOn() => r.autosave_on := v
        | OptAutosave() => r.autosave_s := v
        | OptWorkers() => r.workers := v
        | OptSearch() => r.search_threads := v
        | OptWrap() => r.parallel_wrap := v
        | OptTabCache() => r.tab_cache := v
        | OptClosedMax() => r.closed_max := v
        | OptClosedMb() => r.closed_mb := v
        | OptTreeRow() => r.tree_row := v
        | OptTreeIndent() => r.tree_indent := v
        | OptTipMs() => r.tip_ms := v
        | OptMergeScale() => r.merge_scale := v
        | OptMergeContext() => r.merge_context := v
        | OptIndent() => r.indent := v
        | OptPageLines() => r.page_lines := v
        | OptWheelPx() => r.wheel_px := v
        | OptWheelRows() => r.wheel_rows := v
        | OptDoubleClick() => r.double_click_ms := v
        | OptTraceFrames() => r.trace_frames := v
        | OptTraceMetrics() => r.trace_metrics := v
        | OptJitter() => r.jitter := v
        | OptCounters() => r.counters := v
    )
in
    r
end

fun opt_value(o: Opt, v: int): OptValue = let
    val x = airlock_int(v)
    val lo = opt_min(o)
    val hi = opt_max(o)
in
    if x < lo then
        lo
    else if x > hi then
        hi
    else
        (if x >= 0 then x else lo)
end

implement opt_set(run, o, v) = opt_store(run, o, opt_value(o, v))

implement opt_on(run, o) = opt_get(run, o) <> 0
