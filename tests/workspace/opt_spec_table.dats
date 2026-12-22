(* The settings window's choices (ui_common.sats opt_spec) against the tables they replaced.
   The rows below were recorded from the per-field tables that opt_spec folded into one record
   (options.hats opt_key, opt_kind, opt_default, opt_min and opt_max; settings_window.hats
   opt_label, opt_unit, opt_step_up, opt_step_down, opt_show and opt_limit): for each choice, in
   the order of config.json, its key, log name, label, unit, default, range, step, how it is
   shown and how far it can go. `expect_spec`, `expect_default` and `expect_index` are
   exhaustive `case+` over Opt, so a new choice cannot be added without a row here. The numbers
   are literals (the macros of the text column and the preview are spelled out), so a change of
   a bound shows up too. The default is read from run_prefs_default, the one place it is kept. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "os/cstr.sats"
staload "ui_workspace/common/ui_common.sats"

fun miss(ok: bool): [x:nat | x <= 1] int(x) = if ok then 0 else 1

fun show_code(s: OptShow): int =
    case+ s of
    | ShowSwitch() => 0
    | ShowNumber() => 1
    | ShowCaret() => 2

fun stepping_code(s: OptStepping): int =
    case+ s of
    | SteppingFixed() => 0
    | SteppingGrowing() => 1

fun limit_code(l: OptLimit): int =
    case+ l of
    | LimitMax() => 0
    | LimitCores() => 1

fun expect_index(o: Opt): int =
    case+ o of
    | OptAutosaveOn() => 0
    | OptAutosave() => 1
    | OptWorkers() => 2
    | OptSearch() => 3
    | OptWrap() => 4
    | OptTabCache() => 5
    | OptClosedMax() => 6
    | OptClosedMb() => 7
    | OptTreeRow() => 8
    | OptTreeIndent() => 9
    | OptTipMs() => 10
    | OptMergeScale() => 11
    | OptMergeContext() => 12
    | OptIndent() => 13
    | OptPageLines() => 14
    | OptWheelPx() => 15
    | OptWheelRows() => 16
    | OptDoubleClick() => 17
    | OptTraceFrames() => 18
    | OptTraceMetrics() => 19
    | OptJitter() => 20
    | OptCounters() => 21
    | OptWrapColumns() => 22
    | OptCursorShape() => 23
    | OptPeekLines() => 24
    | OptPeekColumns() => 25

fun expect_default(o: Opt): int =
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
    | OptWrapColumns() => 100
    | OptCursorShape() => 0
    | OptPeekLines() => 40
    | OptPeekColumns() => 50

(* key, kind, label, unit as one string each; the numbers in expect_numbers. *)

fun expect_key(o: Opt): string =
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

fun expect_kind(o: Opt): string =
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

fun expect_label(o: Opt): string =
    case+ o of
    | OptAutosaveOn() => "Otomatik kayıt"
    | OptAutosave() => "Kaydetme öncesi bekleme"
    | OptWorkers() => "Normal çekirdek sayısı"
    | OptSearch() => "Arama çekirdek sayısı"
    | OptWrap() => "Paralel satır sarma"
    | OptTabCache() => "Sekme önbelleği"
    | OptClosedMax() => "Tutulan kapalı sekme"
    | OptClosedMb() => "Kapalı sekme belleği"
    | OptTreeRow() => "Satır yüksekliği"
    | OptTreeIndent() => "Girinti"
    | OptTipMs() => "İpucu gecikmesi"
    | OptMergeScale() => "Yazı ölçeği"
    | OptMergeContext() => "Bağlam satırı"
    | OptIndent() => "Tab girintisi"
    | OptPageLines() => "Sayfa atlama"
    | OptWheelPx() => "Not kaydırma adımı"
    | OptWheelRows() => "Liste kaydırma adımı"
    | OptDoubleClick() => "Çift tıklama süresi"
    | OptTraceFrames() => "Kare izleme"
    | OptTraceMetrics() => "Yazı ölçüsü izleme"
    | OptJitter() => "İş parçacığı sarsıntısı"
    | OptCounters() => "Donanım sayaçları"
    | OptWrapColumns() => "Satır genişliği"
    | OptCursorShape() => "İmleç biçimi"
    | OptPeekLines() => "Önizleme satır sayısı"
    | OptPeekColumns() => "Önizleme satır genişliği"

fun expect_unit(o: Opt): string =
    case+ o of
    | OptAutosaveOn() => ""
    | OptAutosave() => " sn"
    | OptWorkers() => ""
    | OptSearch() => ""
    | OptWrap() => ""
    | OptTabCache() => ""
    | OptClosedMax() => ""
    | OptClosedMb() => " MB"
    | OptTreeRow() => " px"
    | OptTreeIndent() => " px"
    | OptTipMs() => " ms"
    | OptMergeScale() => " %"
    | OptMergeContext() => " satır"
    | OptIndent() => " boşluk"
    | OptPageLines() => " satır"
    | OptWheelPx() => " px"
    | OptWheelRows() => " satır"
    | OptDoubleClick() => " ms"
    | OptTraceFrames() => ""
    | OptTraceMetrics() => ""
    | OptJitter() => ""
    | OptCounters() => ""
    | OptWrapColumns() => " karakter"
    | OptCursorShape() => ""
    | OptPeekLines() => " satır"
    | OptPeekColumns() => " karakter"

(* lo, hi, step, stepping code, show code, limit code, in that order by index 0..5 *)
fun expect_number(o: Opt, i: int): int =
    case+ o of
    | OptAutosaveOn() => (
            case+ i of
            | 0 => 0
            | 1 => 1
            | 2 => 1
            | 3 => 0
            | 4 => 0
            | _ => 0
        )
    | OptAutosave() => (
            case+ i of
            | 0 => 1
            | 1 => 600
            | 2 => 1
            | 3 => 1
            | 4 => 1
            | _ => 0
        )
    | OptWorkers() => (
            case+ i of
            | 0 => 0
            | 1 => 32
            | 2 => 1
            | 3 => 0
            | 4 => 1
            | _ => 1
        )
    | OptSearch() => (
            case+ i of
            | 0 => 1
            | 1 => 32
            | 2 => 1
            | 3 => 0
            | 4 => 1
            | _ => 1
        )
    | OptWrap() => (
            case+ i of
            | 0 => 0
            | 1 => 1
            | 2 => 1
            | 3 => 0
            | 4 => 0
            | _ => 0
        )
    | OptTabCache() => (
            case+ i of
            | 0 => 0
            | 1 => 1
            | 2 => 1
            | 3 => 0
            | 4 => 0
            | _ => 0
        )
    | OptClosedMax() => (
            case+ i of
            | 0 => 1
            | 1 => 32
            | 2 => 1
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptClosedMb() => (
            case+ i of
            | 0 => 16
            | 1 => 256
            | 2 => 16
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptTreeRow() => (
            case+ i of
            | 0 => 20
            | 1 => 64
            | 2 => 2
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptTreeIndent() => (
            case+ i of
            | 0 => 8
            | 1 => 48
            | 2 => 2
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptTipMs() => (
            case+ i of
            | 0 => 0
            | 1 => 3000
            | 2 => 100
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptMergeScale() => (
            case+ i of
            | 0 => 100
            | 1 => 300
            | 2 => 25
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptMergeContext() => (
            case+ i of
            | 0 => 0
            | 1 => 20
            | 2 => 1
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptIndent() => (
            case+ i of
            | 0 => 1
            | 1 => 8
            | 2 => 1
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptPageLines() => (
            case+ i of
            | 0 => 3
            | 1 => 100
            | 2 => 1
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptWheelPx() => (
            case+ i of
            | 0 => 8
            | 1 => 200
            | 2 => 8
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptWheelRows() => (
            case+ i of
            | 0 => 1
            | 1 => 10
            | 2 => 1
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptDoubleClick() => (
            case+ i of
            | 0 => 100
            | 1 => 1500
            | 2 => 50
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptTraceFrames() => (
            case+ i of
            | 0 => 0
            | 1 => 1
            | 2 => 1
            | 3 => 0
            | 4 => 0
            | _ => 0
        )
    | OptTraceMetrics() => (
            case+ i of
            | 0 => 0
            | 1 => 1
            | 2 => 1
            | 3 => 0
            | 4 => 0
            | _ => 0
        )
    | OptJitter() => (
            case+ i of
            | 0 => 0
            | 1 => 1
            | 2 => 1
            | 3 => 0
            | 4 => 0
            | _ => 0
        )
    | OptCounters() => (
            case+ i of
            | 0 => 0
            | 1 => 1
            | 2 => 1
            | 3 => 0
            | 4 => 0
            | _ => 0
        )
    | OptWrapColumns() => (
            case+ i of
            | 0 => 40
            | 1 => 120
            | 2 => 10
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptCursorShape() => (
            case+ i of
            | 0 => 0
            | 1 => 1
            | 2 => 1
            | 3 => 0
            | 4 => 2
            | _ => 0
        )
    | OptPeekLines() => (
            case+ i of
            | 0 => 10
            | 1 => 80
            | 2 => 5
            | 3 => 0
            | 4 => 1
            | _ => 0
        )
    | OptPeekColumns() => (
            case+ i of
            | 0 => 30
            | 1 => 120
            | 2 => 10
            | 3 => 0
            | 4 => 1
            | _ => 0
        )

fun spec_number(sp: OptSpec, i: int): int =
    case+ i of
    | 0 => sp.lo
    | 1 => sp.hi
    | 2 => sp.step
    | 3 => stepping_code(sp.stepping)
    | 4 => show_code(sp.show)
    | _ => limit_code(sp.limit)

fun same_text(a: string, b: string): bool = ieq(c_strcmp(a, b), 0)

fun number_row{p:nat}{a:nat} .<p>. (p: int(p), o: Opt, sp: OptSpec, acc: int(a)): [n:nat] int(n) =
    if p = 0 then
        acc
    else let
        val i = p - 1
        val bad = miss(spec_number(sp, i) = expect_number(o, i))
    in
        number_row(p - 1, o, sp, acc + bad)
    end

(* The order of config.json: the i-th choice is the one with index i, the record is the
   recorded one, and the default of the choice is the default of run_prefs_default. *)
fun opt_table{c:nat | c <= OPT_COUNT}{a:nat} .<c>. (c: int(c), acc: int(a)): [n:nat] int(n) =
    if c = 0 then
        acc
    else let
        val i = c - 1
        val o = opt_at(i)
        val sp = opt_spec(o)
        val bad =
            miss(expect_index(o) = i)
                + miss(same_text(sp.key, expect_key(o)))
                + miss(same_text(sp.kind, expect_kind(o)))
                + miss(same_text(sp.label, expect_label(o)))
                + miss(same_text(sp.unit, expect_unit(o)))
                + miss(opt_default(o) = expect_default(o))
                + miss(opt_get(run_prefs_default(), o) = expect_default(o))
                + miss(opt_min(o) = sp.lo)
                + miss(opt_max(o) = sp.hi)
                + miss(same_text(opt_key(o), sp.key))
                + miss(same_text(opt_kind(o), sp.kind))
    in
        opt_table(c - 1, number_row(6, o, sp, acc + bad))
    end

implement main0() = let
    val errors = opt_table(26, 0)
    val () = println!("event=opt_spec_table errors=", errors)
in
    if errors > 0 then exit(1) else ()
end
