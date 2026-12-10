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
        counters = 0,
        wrap_columns = TEXT_COLUMNS_DEFAULT,
        cursor_shape = 0,
        peek_lines = PEEK_LINES_DEFAULT,
        peek_columns = PEEK_COLUMNS_DEFAULT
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
    else if ieq(i, 21) then
        OptCounters
    else if ieq(i, 22) then
        OptWrapColumns
    else if ieq(i, 23) then
        OptCursorShape
    else if ieq(i, 24) then
        OptPeekLines
    else
        OptPeekColumns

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
    | OptWrapColumns() => run.wrap_columns
    | OptCursorShape() => run.cursor_shape
    | OptPeekLines() => run.peek_lines
    | OptPeekColumns() => run.peek_columns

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
    | OptWrapColumns() => TEXT_COLUMNS_DEFAULT
    | OptCursorShape() => 0
    | OptPeekLines() => PEEK_LINES_DEFAULT
    | OptPeekColumns() => PEEK_COLUMNS_DEFAULT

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
    | OptWrapColumns() => TEXT_COLUMNS_MIN_VALUE
    | OptCursorShape() => 0
    | OptPeekLines() => PEEK_LINES_MIN_VALUE
    | OptPeekColumns() => PEEK_COLUMNS_MIN_VALUE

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
    | OptWrapColumns() => TEXT_COLUMNS_MAX_VALUE
    | OptCursorShape() => 1
    | OptPeekLines() => PEEK_LINES_MAX_VALUE
    | OptPeekColumns() => PEEK_COLUMNS_MAX_VALUE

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
    | OptWrapColumns() => "\"wrap_columns\""
    | OptCursorShape() => "\"cursor_shape\""
    | OptPeekLines() => "\"peek_lines\""
    | OptPeekColumns() => "\"peek_columns\""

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
    | OptWrapColumns() => "config.prefs.wrap_columns"
    | OptCursorShape() => "config.prefs.cursor_shape"
    | OptPeekLines() => "config.prefs.peek_lines"
    | OptPeekColumns() => "config.prefs.peek_columns"

(* v brought into the range of o: the one bound check of a stored choice. *)
fun opt_clamp{i:int}(o: Opt, x: int(i)): OptValue = let
    val lo = opt_min(o)
    val hi = opt_max(o)
in
    if x < lo then lo else if x > hi then hi else x
end

(* The text column's choice in its own range (the one of opt_min and opt_max, in the type). *)
fun text_columns_clamp{i:int}(x: int(i)): TextColumns =
    if x < TEXT_COLUMNS_MIN_VALUE then
        TEXT_COLUMNS_MIN_VALUE
    else if x > TEXT_COLUMNS_MAX_VALUE then
        TEXT_COLUMNS_MAX_VALUE
    else
        x

(* The preview's rows in their own range (the one of opt_min and opt_max, in the type). *)
fun peek_lines_clamp{i:int}(x: int(i)): PeekLines =
    if x < PEEK_LINES_MIN_VALUE then
        PEEK_LINES_MIN_VALUE
    else if x > PEEK_LINES_MAX_VALUE then
        PEEK_LINES_MAX_VALUE
    else
        x

(* The preview's width in its own range (the one of opt_min and opt_max, in the type). *)
fun peek_columns_clamp{i:int}(x: int(i)): PeekColumns =
    if x < PEEK_COLUMNS_MIN_VALUE then
        PEEK_COLUMNS_MIN_VALUE
    else if x > PEEK_COLUMNS_MAX_VALUE then
        PEEK_COLUMNS_MAX_VALUE
    else
        x

(* The indent's choice in its own range (the one of opt_min and opt_max, in the type). *)
fun indent_spaces_clamp{i:int}(x: int(i)): IndentSpaces =
    if x < 1 then 1 else if x > 8 then 8 else x

(* The record with the field of o replaced by x brought into its range. *)
fun opt_store{i:int}(run: RunPrefs, o: Opt, x: int(i)): RunPrefs = let
    var r: RunPrefs = run
    val () = (
        case+ o of
        | OptAutosaveOn() => r.autosave_on := opt_clamp(o, x)
        | OptAutosave() => r.autosave_s := opt_clamp(o, x)
        | OptWorkers() => r.workers := opt_clamp(o, x)
        | OptSearch() => r.search_threads := opt_clamp(o, x)
        | OptWrap() => r.parallel_wrap := opt_clamp(o, x)
        | OptTabCache() => r.tab_cache := opt_clamp(o, x)
        | OptClosedMax() => r.closed_max := opt_clamp(o, x)
        | OptClosedMb() => r.closed_mb := opt_clamp(o, x)
        | OptTreeRow() => r.tree_row := opt_clamp(o, x)
        | OptTreeIndent() => r.tree_indent := opt_clamp(o, x)
        | OptTipMs() => r.tip_ms := opt_clamp(o, x)
        | OptMergeScale() => r.merge_scale := opt_clamp(o, x)
        | OptMergeContext() => r.merge_context := opt_clamp(o, x)
        | OptIndent() => r.indent := indent_spaces_clamp(x)
        | OptPageLines() => r.page_lines := opt_clamp(o, x)
        | OptWheelPx() => r.wheel_px := opt_clamp(o, x)
        | OptWheelRows() => r.wheel_rows := opt_clamp(o, x)
        | OptDoubleClick() => r.double_click_ms := opt_clamp(o, x)
        | OptTraceFrames() => r.trace_frames := opt_clamp(o, x)
        | OptTraceMetrics() => r.trace_metrics := opt_clamp(o, x)
        | OptJitter() => r.jitter := opt_clamp(o, x)
        | OptCounters() => r.counters := opt_clamp(o, x)
        | OptWrapColumns() => r.wrap_columns := text_columns_clamp(x)
        | OptCursorShape() => r.cursor_shape := opt_clamp(o, x)
        | OptPeekLines() => r.peek_lines := peek_lines_clamp(x)
        | OptPeekColumns() => r.peek_columns := peek_columns_clamp(x)
    )
in
    r
end

implement opt_set(run, o, v) = opt_store(run, o, airlock_int(v))

implement opt_on(run, o) = opt_get(run, o) <> 0

(* 0 is the bar, 1 the block (the range of OptCursorShape). *)
fun caret_shape_of(v: OptValue): CaretShape = if v > 0 then CaretBlock() else CaretBar()

implement editor_look(run) =
    @{columns = run.wrap_columns, caret = caret_shape_of(run.cursor_shape), indent = run.indent}

implement editor_look_default() = editor_look(run_prefs_default())
