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

implement opt_spec(o) =
    case+ o of
    | OptAutosaveOn() => @{
            key = "\"autosave_enabled\"",
            kind = "config.prefs.autosave_enabled",
            label = "Otomatik kayıt",
            unit = "",
            lo = 0,
            hi = 1,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowSwitch(),
            limit = LimitMax()
        }
    | OptAutosave() => @{
            key = "\"autosave_seconds\"",
            kind = "config.prefs.autosave_seconds",
            label = "Kaydetme öncesi bekleme",
            unit = " sn",
            lo = 1,
            hi = 600,
            step = 1,
            stepping = SteppingGrowing(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptWorkers() => @{
            key = "\"worker_threads\"",
            kind = "config.prefs.worker_threads",
            label = "Normal çekirdek sayısı",
            unit = "",
            lo = 0,
            hi = 32,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitCores()
        }
    | OptSearch() => @{
            key = "\"search_threads\"",
            kind = "config.prefs.search_threads",
            label = "Arama çekirdek sayısı",
            unit = "",
            lo = 1,
            hi = 32,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitCores()
        }
    | OptWrap() => @{
            key = "\"parallel_wrap\"",
            kind = "config.prefs.parallel_wrap",
            label = "Paralel satır sarma",
            unit = "",
            lo = 0,
            hi = 1,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowSwitch(),
            limit = LimitMax()
        }
    | OptTabCache() => @{
            key = "\"tab_cache\"",
            kind = "config.prefs.tab_cache",
            label = "Sekme önbelleği",
            unit = "",
            lo = 0,
            hi = 1,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowSwitch(),
            limit = LimitMax()
        }
    | OptClosedMax() => @{
            key = "\"closed_tabs_max\"",
            kind = "config.prefs.closed_tabs_max",
            label = "Tutulan kapalı sekme",
            unit = "",
            lo = 1,
            hi = 32,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptClosedMb() => @{
            key = "\"closed_tabs_mb\"",
            kind = "config.prefs.closed_tabs_mb",
            label = "Kapalı sekme belleği",
            unit = " MB",
            lo = 16,
            hi = 256,
            step = 16,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptTreeRow() => @{
            key = "\"tree_row_px\"",
            kind = "config.prefs.tree_row_px",
            label = "Satır yüksekliği",
            unit = " px",
            lo = 20,
            hi = 64,
            step = 2,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptTreeIndent() => @{
            key = "\"tree_indent_px\"",
            kind = "config.prefs.tree_indent_px",
            label = "Girinti",
            unit = " px",
            lo = 8,
            hi = 48,
            step = 2,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptTipMs() => @{
            key = "\"tooltip_delay_ms\"",
            kind = "config.prefs.tooltip_delay_ms",
            label = "İpucu gecikmesi",
            unit = " ms",
            lo = 0,
            hi = 3000,
            step = 100,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptMergeScale() => @{
            key = "\"merge_scale_percent\"",
            kind = "config.prefs.merge_scale_percent",
            label = "Yazı ölçeği",
            unit = " %",
            lo = 100,
            hi = 300,
            step = 25,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptMergeContext() => @{
            key = "\"merge_context_lines\"",
            kind = "config.prefs.merge_context_lines",
            label = "Bağlam satırı",
            unit = " satır",
            lo = 0,
            hi = 20,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptIndent() => @{
            key = "\"indent_spaces\"",
            kind = "config.prefs.indent_spaces",
            label = "Tab girintisi",
            unit = " boşluk",
            lo = 1,
            hi = 8,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptPageLines() => @{
            key = "\"page_lines\"",
            kind = "config.prefs.page_lines",
            label = "Sayfa atlama",
            unit = " satır",
            lo = 3,
            hi = 100,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptWheelPx() => @{
            key = "\"wheel_scroll_px\"",
            kind = "config.prefs.wheel_scroll_px",
            label = "Not kaydırma adımı",
            unit = " px",
            lo = 8,
            hi = 200,
            step = 8,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptWheelRows() => @{
            key = "\"wheel_scroll_rows\"",
            kind = "config.prefs.wheel_scroll_rows",
            label = "Liste kaydırma adımı",
            unit = " satır",
            lo = 1,
            hi = 10,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptDoubleClick() => @{
            key = "\"double_click_ms\"",
            kind = "config.prefs.double_click_ms",
            label = "Çift tıklama süresi",
            unit = " ms",
            lo = 100,
            hi = 1500,
            step = 50,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptTraceFrames() => @{
            key = "\"trace_frames\"",
            kind = "config.prefs.trace_frames",
            label = "Kare izleme",
            unit = "",
            lo = 0,
            hi = 1,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowSwitch(),
            limit = LimitMax()
        }
    | OptTraceMetrics() => @{
            key = "\"trace_metric_misses\"",
            kind = "config.prefs.trace_metric_misses",
            label = "Yazı ölçüsü izleme",
            unit = "",
            lo = 0,
            hi = 1,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowSwitch(),
            limit = LimitMax()
        }
    | OptJitter() => @{
            key = "\"thread_jitter\"",
            kind = "config.prefs.thread_jitter",
            label = "İş parçacığı sarsıntısı",
            unit = "",
            lo = 0,
            hi = 1,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowSwitch(),
            limit = LimitMax()
        }
    | OptCounters() => @{
            key = "\"worker_counters\"",
            kind = "config.prefs.worker_counters",
            label = "Donanım sayaçları",
            unit = "",
            lo = 0,
            hi = 1,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowSwitch(),
            limit = LimitMax()
        }
    | OptWrapColumns() => @{
            key = "\"wrap_columns\"",
            kind = "config.prefs.wrap_columns",
            label = "Satır genişliği",
            unit = " karakter",
            lo = TEXT_COLUMNS_MIN_VALUE,
            hi = TEXT_COLUMNS_MAX_VALUE,
            step = 10,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptCursorShape() => @{
            key = "\"cursor_shape\"",
            kind = "config.prefs.cursor_shape",
            label = "İmleç biçimi",
            unit = "",
            lo = 0,
            hi = 1,
            step = 1,
            stepping = SteppingFixed(),
            show = ShowCaret(),
            limit = LimitMax()
        }
    | OptPeekLines() => @{
            key = "\"peek_lines\"",
            kind = "config.prefs.peek_lines",
            label = "Önizleme satır sayısı",
            unit = " satır",
            lo = PEEK_LINES_MIN_VALUE,
            hi = PEEK_LINES_MAX_VALUE,
            step = 5,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }
    | OptPeekColumns() => @{
            key = "\"peek_columns\"",
            kind = "config.prefs.peek_columns",
            label = "Önizleme satır genişliği",
            unit = " karakter",
            lo = PEEK_COLUMNS_MIN_VALUE,
            hi = PEEK_COLUMNS_MAX_VALUE,
            step = 10,
            stepping = SteppingFixed(),
            show = ShowNumber(),
            limit = LimitMax()
        }

implement opt_default(o) = opt_get(run_prefs_default(), o)

implement opt_min(o) = let
    val sp = opt_spec(o)
in
    sp.lo
end

implement opt_max(o) = let
    val sp = opt_spec(o)
in
    sp.hi
end

implement opt_key(o) = let
    val sp = opt_spec(o)
in
    sp.key
end

implement opt_kind(o) = let
    val sp = opt_spec(o)
in
    sp.kind
end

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
