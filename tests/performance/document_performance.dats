staload "core_runtime/work_publish.sats"
(* Usage: document_performance VAULT FILE [read|edit] [jump|wheel|page|type|caret]
   type / caret (edit view): after the background drain, one inserted character / one caret
   move down per frame in the middle of the document, then the drain and idle frames. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "airlock.sats"
staload "mem.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "core_runtime/performance.sats"
staload "foundation/instant.sats"
staload "core_runtime/text_engine_startup.sats"
staload "core_runtime/workers.sats"
staload "support/test_os_airlock.sats"
staload "gfx/gfx.sats"
#include "support/test_window.hats"
staload "support/frame_pixels.sats"
staload "data_font/resources/font.sats"
staload "data_ast/document/doc.sats"
staload "flag.sats"
#include "support/test_doc_load.hats"
staload "data_ast/document/doc_layout_cache.sats"
#include "support/test_layout_px.hats"
staload "data_ast/layout/layout_engine.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/render/ui_render.sats"
staload "ui_workspace/visual/visual_layout.sats"
#include "support/test_clock.hats"
#include "support/test_frame.hats"
#include "support/test_font_start.hats"

macdef VIEW_WIDTH_PIXELS = 1280
macdef VIEW_HEIGHT_PIXELS = 800
macdef FONT_SIZE_PIXELS = 18
macdef SCROLL_FRAME_SAMPLES = 60
macdef PREWARM_SAMPLE_INDEX = 9999
macdef BACKGROUND_SAMPLE_INDEX = 9998
(* Deferred wrapping finishes in ~cost/6 ms frames; Debug needs ~70 for the fixture. *)
macdef SETTLE_FRAME_LIMIT = 1000

fun counter(name: string, key: PerfCounter): void =
    println!("event=performance_counter name=", name, " value=", performance_value(key))

fun phase_row(name: string, phase: PerfPhase): void = let
    val calls = performance_phase_count(phase)
    val total = performance_phase_total(phase)
    val mx = performance_phase_max(phase)
    val () = print!("event=perf_phase name=", name, " calls=", calls)
in
    println!(" total_ns=", total, " max_ns=", mx)
end

(* The file system call counters. *)
fun report_file_io(): void = let
    val () = counter("read_bytes", PERF_READ_BYTES)
    val () = counter("file_reads", PERF_FILE_READS)
    val () = counter("file_writes", PERF_FILE_WRITES)
    val () = counter("write_bytes", PERF_WRITE_BYTES)
in
    counter("fs_metadata", PERF_FS_METADATA)
end

fun report(): void = let
    val () = counter("document_loads", PERF_DOCUMENT_LOADS)
    val () = counter("ast_parses", PERF_AST_PARSES)
    val () = counter("fold_prepares", PERF_FOLD_PREPARES)
    val () = counter("layout_builds", PERF_LAYOUT_BUILDS)
    val () = counter("layout_updates", PERF_LAYOUT_UPDATES)
    val () = counter("wrap_builds", PERF_WRAP_BUILDS)
    val () = counter("wrap_lines", PERF_WRAP_LINES)
    val () = counter("width_queries", PERF_WIDTH_QUERIES)
    val () = counter("shape_calls", PERF_SHAPE_CALLS)
    val () = counter("shaped_bytes", PERF_SHAPED_BYTES)
    val () = report_file_io()
    val () = counter("paint_rows", PERF_PAINT_ROWS)
    val () = counter("embed_hits", PERF_EMBED_HITS)
    val () = counter("embed_misses", PERF_EMBED_MISSES)
    val () = counter("media_index_builds", PERF_MEDIA_INDEX_BUILDS)
    val () = counter("visual_index_builds", PERF_VISUAL_INDEX_BUILDS)
    val () = counter("gl_flush_calls", PERF_GL_FLUSH_CALLS)
    val () = counter("gl_mode_switches", PERF_GL_MODE_SWITCHES)
    val () = counter("gl_quads", PERF_GL_QUADS)
    val () = counter("font_atlas_uploads", PERF_FONT_ATLAS_UPLOADS)
    val () = counter("alloc_calls", PERF_ALLOC_CALLS)
    val () = counter("heap_allocs", PERF_HEAP_ALLOCS)
    val () = counter("shape_heap_allocs", PERF_SHAPE_HEAP_ALLOCS)
    val () = counter("alloc_bytes", PERF_ALLOC_BYTES)
    val () = phase_row("visual_prepare", PERF_PHASE_VISUAL_PREPARE)
    val () = phase_row("doc_layout", PERF_PHASE_DOC_LAYOUT)
    val () = phase_row("visual_paint", PERF_PHASE_VISUAL_PAINT)
    val () = phase_row("rend_flush", PERF_PHASE_REND_FLUSH)
    val () = phase_row("plat_swap", PERF_PHASE_PLAT_SWAP)
    val () = phase_row("ast_reparse", PERF_PHASE_AST_REPARSE)
in
    phase_row("font_glyph", PERF_PHASE_FONT_GLYPH)
end

(* Scroll scenarios: jump = scrollbar-like leaps (max/29 px), wheel = the app's
   48 px wheel step down then back up from mid-document, page = one viewport. *)
macdef SCENARIO_JUMP = 0
macdef SCENARIO_WHEEL = 1
macdef SCENARIO_PAGE = 2
macdef SCENARIO_TYPE = 3
macdef SCENARIO_CARET = 4
(* Typing scenario: edits, the caret column on the first line of at least TYPE_LINE_MIN_BYTES
   from the middle of the document, and the sample indexes of its frames. *)
macdef TYPE_EDITS = 40
macdef TYPE_LINE_MIN_BYTES = 40
macdef TYPE_CARET_COLUMN = 10
macdef TYPE_EDIT_SAMPLE_INDEX = 9997
macdef TYPE_DRAIN_SAMPLE_INDEX = 9996
macdef TYPE_IDLE_SAMPLE_INDEX = 9995
macdef TYPE_PREPARE_SAMPLE_INDEX = 9994
macdef WHEEL_STEP_PIXELS = 48
macdef WHEEL_FRAME_SAMPLES = 120
(* Profiler sample tags; match tools/performance/map_c_to_ats.py --tag names. *)
macdef TAG_LOAD = 1
macdef TAG_FIRST = 2
macdef TAG_IDLE = 3
macdef TAG_PREWARM = 4
macdef TAG_SCROLL = 5
macdef TAG_BACKGROUND = 6
macdef TAG_TYPE = 7

fun view_height(): int = VIEW_HEIGHT_PIXELS - UI_TOPBAR_HEIGHT

fun scenario_name(s: int): string =
    if ieq(s, SCENARIO_WHEEL) then
        "wheel"
    else if ieq(s, SCENARIO_PAGE) then
        "page"
    else if ieq(s, SCENARIO_TYPE) then
        "type"
    else if ieq(s, SCENARIO_CARET) then
        "caret"
    else
        "jump"

fun scenario_frames(s: int): int =
    if ieq(s, SCENARIO_WHEEL) then
        WHEEL_FRAME_SAMPLES
    else
        SCROLL_FRAME_SAMPLES

fun jump_scroll(step: int, maximum: int): int =
    if ieq(step, (SCROLL_FRAME_SAMPLES / 2) - 1) then
        maximum
    else
        ((maximum / ((SCROLL_FRAME_SAMPLES / 2) - 1)) * step)

(* The document must be taller than the view for the scroll scenarios to mean anything: a shorter one is a broken fixture. *)
fun scroll_range{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int = let
    val range = test_layout_height(d) - view_height()
in
    if ige(range, 0) then
        range
    else let
        val () = println!(
            "event=test_fixture status=rejected reason=document_shorter_than_view range=",
            range
        )
    in
        exit(1)
    end
end

fun scroll_at(s: int, k: int, maximum: int): int =
    if ieq(s, SCENARIO_WHEEL) then let
        val half = WHEEL_FRAME_SAMPLES / 2
        val offset = (
            if ilt(k, half) then
                (k + 1)
            else
                (WHEEL_FRAME_SAMPLES - k)
        ): int
    in
        min(maximum, (maximum / 2) + (WHEEL_STEP_PIXELS * offset))
    end else if ieq(s, SCENARIO_PAGE) then
        min(maximum, (k + 1) * view_height())
    else
        jump_scroll(k % (SCROLL_FRAME_SAMPLES / 2), maximum)

(* Returns CPU submit time (draw + rend_flush), the wait until it is drawn (frame_finish) and swap separately
   so frame totals that are VSync-locked do not hide CPU cost. *)
fun paint{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    p: !Plat,
    d: !DocOf(nD1, tD1),
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode,
    scroll: int
): @(llint, llint, llint) = let
    val t0 = mono_ns()
    val () = cache_work_begin(cache, test_now(), cache_work_quota_default())
    val () = rend_begin(r, VIEW_WIDTH_PIXELS, VIEW_HEIGHT_PIXELS)
    val () = test_draw_doc(
        f,
        r,
        d,
        0,
        UI_TOPBAR_HEIGHT,
        VIEW_WIDTH_PIXELS,
        view_height(),
        scroll,
        FONT_SIZE_PIXELS,
        vault,
        cache,
        scratch,
        mode
    )
    val () = rend_flush(r)
    val t1 = mono_ns()
    val () = font_work_publish(f)
    (* Untag driver waits: NVIDIA spins in glFinish (frame_finish), which would otherwise swamp
     the profile of the tagged phase with [vdso]/libnvidia samples. *)
    val () = performance_set_sample_tag(0)
    val () = frame_finish(r)
    val t2 = mono_ns()
    val () = test_presented(r, p)
    val t3 = mono_ns()
in
    @(t1 - t0, t2 - t1, t3 - t2)
end

fun is_type_index(index: int): bool =
    ige(index, TYPE_PREPARE_SAMPLE_INDEX) andalso ile(index, TYPE_EDIT_SAMPLE_INDEX)

fun sample_tag(index: int): int =
    if is_type_index(index) then
        TAG_TYPE
    else if ieq(index, PREWARM_SAMPLE_INDEX) then
        TAG_PREWARM
    else if ieq(index, BACKGROUND_SAMPLE_INDEX) then
        TAG_BACKGROUND
    else if ieq(index, 0) then
        TAG_FIRST
    else if ilt(index, 3) then
        TAG_IDLE
    else
        TAG_SCROLL

fun type_phase(scenario: int, index: int): string =
    if ieq(index, TYPE_EDIT_SAMPLE_INDEX) then (
        if ieq(scenario, SCENARIO_CARET) then
            "caret_move"
        else
            "type_edit"
    ) else if ieq(index, TYPE_DRAIN_SAMPLE_INDEX) then
        "type_drain"
    else if ieq(index, TYPE_IDLE_SAMPLE_INDEX) then
        "type_idle"
    else
        "type_prepare"

(* The main thread's own share (workers shape too) and the lines still waiting for shaping. *)
fun main_counter(name: string, key: PerfCounter): void =
    println!("event=performance_counter name=", name, " value=", performance_here(key))

fun report_main{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): void = let
    val () = main_counter("main_wrap_lines", PERF_WRAP_LINES)
    val () = main_counter("main_shape_calls", PERF_SHAPE_CALLS)
    val () = main_counter("main_shaped_bytes", PERF_SHAPED_BYTES)
in
    println!("event=performance_counter name=pending_lines value=", visual_layout_pending(d))
end

fun sample{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    p: !Plat,
    d: !DocOf(nD1, tD1),
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode,
    scenario: int,
    index: int,
    scroll: int
): void = let
    val () = doc_work_publish(d)
    val () = font_work_publish(f)
    val () = performance_reset()
    val () = performance_set_sample_tag(sample_tag(index))
    val started = mono_ns()
    val @(cpu, gpu, swap) = paint(f, r, p, d, vault, cache, scratch, mode, scroll)
    val elapsed: llint = mono_ns() - started
    val () = performance_set_sample_tag(0)
    val tag = sample_tag(index)
    val phase: string =
        if ieq(tag, TAG_TYPE) then
            type_phase(scenario, index)
        else if ieq(tag, TAG_PREWARM) then
            "prewarm_scroll"
        else if ieq(tag, TAG_BACKGROUND) then
            "background"
        else if ieq(tag, TAG_FIRST) then
            "first"
        else if ieq(tag, TAG_IDLE) then
            "warm_idle"
        else if ieq(scenario, SCENARIO_WHEEL) then
            "warm_scroll_wheel"
        else if ieq(scenario, SCENARIO_PAGE) then
            "warm_scroll_page"
        else
            "warm_scroll_jump"
    val () = print!("event=document_frame sample=", index, " elapsed_ns=", elapsed)
    val () = print!(" cpu_ns=", cpu, " gpu_wait_ns=", gpu, " swap_ns=", swap)
    val () = print_string(" scroll=")
    val () = print_int(scroll)
    val () = print_string(" phase=")
    val () = print_string(phase)
    val () = print_newline()
    val stats = cache_embed_stats(cache)
    val () = println!(
        "event=document_geometry height=",
        test_layout_height(d),
        " cached_documents=",
        stats.documents,
        " pending=",
        cache_work_pending(cache)
    )
    val () = report_main(d)
in
    report()
end

fun settle{nD1,tD1:nat}{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    p: !Plat,
    d: !DocOf(nD1, tD1),
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode,
    scenario: int,
    index: int,
    scroll: int
): void =
    if not(cache_work_pending(cache)) then
        ()
    else if left = 0 then
        exit(1)
    else let
        val () = sample(f, r, p, d, vault, cache, scratch, mode, scenario, index, scroll)
    in
        settle(left - 1, f, r, p, d, vault, cache, scratch, mode, scenario, index, scroll)
    end

(* Prewarm only for jump: it revisits the same 30 positions so warm_scroll_jump measures
   a warm cache. wheel/page deliberately scroll into unvisited rows like a user does. *)
fun prewarm{nD1,tD1:nat}{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    p: !Plat,
    d: !DocOf(nD1, tD1),
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode,
    index: int
): void =
    if left = 0 then
        ()
    else let
        val maximum = scroll_range(d)
        val scroll = jump_scroll(index, maximum)
        val () = sample(
            f,
            r,
            p,
            d,
            vault,
            cache,
            scratch,
            mode,
            SCENARIO_JUMP,
            PREWARM_SAMPLE_INDEX,
            scroll
        )
        val () = settle(
            SETTLE_FRAME_LIMIT,
            f,
            r,
            p,
            d,
            vault,
            cache,
            scratch,
            mode,
            SCENARIO_JUMP,
            PREWARM_SAMPLE_INDEX,
            scroll
        )
    in
        prewarm(left - 1, f, r, p, d, vault, cache, scratch, mode, index + 1)
    end

fun scrolling{nD1,tD1:nat}{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    p: !Plat,
    d: !DocOf(nD1, tD1),
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode,
    scenario: int,
    index: int,
    maximum: int
): void =
    if left = 0 then
        ()
    else let
        val scroll = scroll_at(scenario, index, maximum)
        val () = sample(f, r, p, d, vault, cache, scratch, mode, scenario, index + 3, scroll)
    in
        scrolling(left - 1, f, r, p, d, vault, cache, scratch, mode, scenario, index + 1, maximum)
    end

fun scrolling_checked{nD1,tD1:nat}(
    count: int,
    f: !Font,
    r: !Rend,
    p: !Plat,
    d: !DocOf(nD1, tD1),
    vault: !Buf,
    cache: &Cache >> Cache,
    scratch: &Buf >> Buf,
    mode: ViewMode,
    scenario: int,
    maximum: int
): void = let
    val n = airlock_int(count)
in
    if n >= 0 then
        scrolling(n, f, r, p, d, vault, cache, scratch, mode, scenario, 0, maximum)
    else let
        val () = println!("event=test_fixture status=rejected reason=negative_count")
    in
        anth_die_void()
    end
end

fun frames{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    p: !Plat,
    d: !DocOf(nD1, tD1),
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode,
    scenario: int
): void = let
    val () = sample(f, r, p, d, vault, cache, scratch, mode, scenario, 0, 0)
    val () = settle(
        SETTLE_FRAME_LIMIT,
        f,
        r,
        p,
        d,
        vault,
        cache,
        scratch,
        mode,
        scenario,
        BACKGROUND_SAMPLE_INDEX,
        0
    )
    val () = sample(f, r, p, d, vault, cache, scratch, mode, scenario, 1, 0)
    val () = sample(f, r, p, d, vault, cache, scratch, mode, scenario, 2, 0)
    val () =
        if ieq(scenario, SCENARIO_JUMP) then
            prewarm(SCROLL_FRAME_SAMPLES / 2, f, r, p, d, vault, cache, scratch, mode, 0)
    val maximum = scroll_range(d)
in
    if ige(scenario, SCENARIO_TYPE) then
        ()
    else
        scrolling_checked(
            scenario_frames(scenario),
            f,
            r,
            p,
            d,
            vault,
            cache,
            scratch,
            mode,
            scenario,
            maximum
        )
end

fun line_end{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int): int =
    if ilt(line + 1, doc_nlines(d)) then
        doc_line_start(d, doc_line_ix(d, line + 1))
    else
        doc_text_len(d)

(* The first line from `line` on longer than TYPE_LINE_MIN_BYTES (a paragraph). *)
fun long_line_from{nD1,tD1:nat}{k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), line: int): int =
    if left = 0 then
        line
    else if igt(line_end(d, line) - doc_line_start(d, doc_line_ix(d, line)), TYPE_LINE_MIN_BYTES)
    then
        line
    else
        long_line_from(left - 1, d, line + 1)

fun edit_once(d: &Doc >> Doc, scenario: int, key: !Buf): void =
    if ieq(scenario, SCENARIO_CARET) then
        doc_down_move(d)
    else
        doc_insert_buf(d, key)

fun edits{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    p: !Plat,
    d: &Doc >> Doc,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    scenario: int,
    scroll: int,
    key: !Buf
): void =
    if left = 0 then
        ()
    else let
        val () = edit_once(d, scenario, key)
        val () = sample(
            f,
            r,
            p,
            d,
            vault,
            cache,
            scratch,
            ViewEdit,
            scenario,
            TYPE_EDIT_SAMPLE_INDEX,
            scroll
        )
    in
        edits(left - 1, f, r, p, d, vault, cache, scratch, scenario, scroll, key)
    end

(* Caret on a mid-document paragraph, the view a third of a page above it, settled. *)
fun type_start{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int = let
    val n = doc_nlines(d)
    val line = long_line_from(n, d, n / 2)
    val () = doc_set_cursor_active(d, On)
    val () = doc_set_caret_move(d, doc_line_start(d, doc_line_ix(d, line)) + TYPE_CARET_COLUMN)
in
    (* clamp: a caret line within a third of a page of the top scrolls to the top (offset 0) *)
    min(scroll_range(d), max(0, test_line_y(d, line) - (view_height() / 3)))
end

fun drained{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    p: !Plat,
    d: !DocOf(nD1, tD1),
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    scenario: int,
    index: int,
    scroll: int
): void = let
    val () = sample(f, r, p, d, vault, cache, scratch, ViewEdit, scenario, index, scroll)
in
    settle(SETTLE_FRAME_LIMIT, f, r, p, d, vault, cache, scratch, ViewEdit, scenario, index, scroll)
end

fun typing(
    f: !Font,
    r: !Rend,
    p: !Plat,
    d: &Doc >> Doc,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    scenario: int
): void = let
    val scroll = type_start(d)
    val () = drained(f, r, p, d, vault, cache, scratch, scenario, TYPE_PREPARE_SAMPLE_INDEX, scroll)
    var key = buf_make(2)
    val () = buffer_append_string(key, "e")
    val () = edits(TYPE_EDITS, f, r, p, d, vault, cache, scratch, scenario, scroll, key)
    val () = buf_free(key)
    val () = drained(f, r, p, d, vault, cache, scratch, scenario, TYPE_DRAIN_SAMPLE_INDEX, scroll)
    val () = sample(
        f,
        r,
        p,
        d,
        vault,
        cache,
        scratch,
        ViewEdit,
        scenario,
        TYPE_IDLE_SAMPLE_INDEX,
        scroll
    )
in
    sample(f, r, p, d, vault, cache, scratch, ViewEdit, scenario, TYPE_IDLE_SAMPLE_INDEX, scroll)
end

fun benchmark(
    f: !Font,
    r: !Rend,
    p: !Plat,
    path: string,
    root: string,
    mode: ViewMode,
    scenario: int
): bool = let
    var d: Doc = doc_open()
    var vault: Buf = buf_make(cstr_len(root))
    val () = buffer_append_string(vault, root)
    var cache: Cache = cache_empty()
    var scratch: Buf = buf_make(4096)
    val () = font_work_publish(f)
    val () = performance_reset()
    val () = performance_set_sample_tag(TAG_LOAD)
    val started = mono_ns()
    val loaded = doc_load(d, path)
    val () = doc_work_publish(d)
    val () = performance_set_sample_tag(0)
    val () = println!("event=document_load ok=", loaded, " elapsed_ns=", mono_ns() - started)
    val () = report()
    val () =
        if loaded then
            frames(f, r, p, d, vault, cache, scratch, mode, scenario)
        else
            ()
    val () =
        if loaded andalso ige(scenario, SCENARIO_TYPE) then
            typing(f, r, p, d, vault, cache, scratch, scenario)
        else
            ()
    val () = pending_work_publish(cache_free(cache))
    val () = buf_free(scratch)
    val () = buf_free(vault)
    val () = pending_work_publish(doc_free(d))
in
    loaded
end

fun run(): void = let
    val () = performance_runtime_init()
in
    case+ test_window_open() of
    | ~TestWindowNone() => exit(1)
    | ~TestWindowOpen(p, r) => let
            (* Optional arguments 5 and 6 (the parallelism audit, kural 10): worker count (< 0 automatic) and
     parallel wrap 0/1. Without them the pool is configured as before (automatic, parallel). *)
            val sized =
                argument_count() <= 6
                    orelse workers_configure_flat(
                        c_atoi(argument_at(5)),
                        0,
                        0,
                        c_atoi(argument_at(6)),
                        1
                    )
            val () =
                if sized then
                    ()
                else
                    println!("event=document_performance status=rejected reason=worker_count")
            val f = font_open()
            val () = font_set_px(f, FONT_SIZE_PIXELS)
            val native = test_font_start(f)
            val () = performance_enable(1)
            val edit = argument_count() > 3 andalso c_strcmp(argument_at(3), "edit") = 0
            val mode = if edit then ViewEdit else ViewRead
            val mode_name: string = if edit then "edit" else "read"
            val scenario =
                if argument_count() <= 4 then
                    SCENARIO_JUMP
                else if c_strcmp(argument_at(4), "wheel") = 0 then
                    SCENARIO_WHEEL
                else if c_strcmp(argument_at(4), "page") = 0 then
                    SCENARIO_PAGE
                else if c_strcmp(argument_at(4), "type") = 0 then
                    SCENARIO_TYPE
                else if c_strcmp(argument_at(4), "caret") = 0 then
                    SCENARIO_CARET
                else
                    SCENARIO_JUMP
            val () = print!(
                "event=benchmark_context width=",
                VIEW_WIDTH_PIXELS,
                " height=",
                VIEW_HEIGHT_PIXELS,
                " font_px=",
                font_get_px(f),
                " native=",
                native
            )
            val () = print_string(" mode=")
            val () = print_string(mode_name)
            val () = print_string(" scenario=")
            val () = print_string(scenario_name(scenario))
            val () = print_newline()
            val loaded =
                if native then
                    benchmark(f, r, p, argument_at(2), argument_at(1), mode, scenario)
                else
                    false
            val () = font_free(f)
            val () = test_window_close(p, r)
        in
            if native andalso loaded then () else exit(1)
        end
end

implement main0() = if argument_count() < 3 then exit(2) else run()
