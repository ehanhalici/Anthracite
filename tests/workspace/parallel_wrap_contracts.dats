(* Usage: parallel_wrap_contracts FILE REPEAT
   Parallel line shaping must equal the sequential one exactly. FILE is opened
   twice per run: once wrapped on the main thread only (ANTHRACITE_PARALLEL_WRAP=0),
   once with the viewport band on the main thread and every other line shaped by
   workers. Rows, line y/step and node y/height must match. The worker count
   comes from ANTHRACITE_WORKERS; ANTHRACITE_THREAD_JITTER=1 randomizes timing.
   Exit 77 without an X display. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "foundation/pixel.sats"
staload "airlock.sats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "core_runtime/performance.sats"
staload "core_runtime/text_engine_startup.sats"
staload "flag.sats"
staload "core_runtime/workers.sats"
staload "core_runtime/worker_config.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
#include "support/test_doc_load.hats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/document/doc_layout_cache.sats"
#include "support/test_layout_px.hats"
staload "data_ast/layout/layout_engine.sats"
staload "data_ast/layout/visual_rows.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "support/test_os_airlock.sats"
#include "support/test_clock.hats"
#include "support/test_font_start.hats"

macdef WIDTH_PIXELS = 850
macdef VIEW_PIXELS = 776
macdef DRAIN_STEPS = 50000
macdef DRAIN_PAUSE_MICROSECONDS = 100
macdef BACKGROUND_QUOTA = 8

fun same_row(a: VisualRow, b: VisualRow): bool =
    ieq(a.start, b.start)
        andalso ieq(a.finish, b.finish)
        andalso ieq(a.width, b.width)
        andalso ieq(a.line, b.line)
        andalso ieq(a.ordinal, b.ordinal)
        andalso ieq(a.px, b.px)
        andalso ieq(a.height, b.height)
        andalso ieq(a.ascent, b.ascent)
        andalso ieq(a.top, b.top)
        andalso ieq(a.indent, b.indent)

fun same_rows{n:nat} .<n>. (left: int(n), a: !VisualRows, b: !VisualRows, i: Nat, acc: Nat): Nat =
    if left = 0 then
        acc
    else let
        val @(ok_a, ra) = visual_rows_at(a, i)
        val @(ok_b, rb) = visual_rows_at(b, i)
    in
        same_rows(
            left - 1,
            a,
            b,
            (i + 1),
            (acc + test_miss(ok_a andalso ok_b andalso same_row(ra, rb)))
        )
    end

fun same_rows_checked(count: int, a: !VisualRows, b: !VisualRows): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then same_rows(n, a, b, 0, 0) else 1
end

fun compare_rows{x,y:bool}(a: !option_vt(VisualRows, x), b: !option_vt(VisualRows, y)): Nat =
    case+ a of
    | None_vt() => 1
    | Some_vt(ra) => (
            case+ b of
            | None_vt() => 1
            | Some_vt(rb) => let
                    val+ VisualRows(t1, m1, l1, d1, n1, k1, p1) = ra
                    val+ VisualRows(t2, m2, l2, d2, n2, k2, p2) = rb
                in
                    if ine(n1, n2) then
                        1
                    else
                        same_rows_checked(n1, ra, rb)
                end
        )

fun same_lines{nD1,tD1,nD2,tD2:nat}{n:nat} .<n>. (
    left: int(n),
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2),
    i: int,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else
        same_lines(
            left - 1,
            a,
            b,
            (i + 1),
            (acc
                + test_miss(ieq(test_line_y(a, i), test_line_y(b, i))
                    andalso ieq(test_line_step(a, i), test_line_step(b, i))))
        )

fun node_geometry_differs{nD1,tD1,nD2,tD2:nat}(
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2),
    i: int
): Nat =
    case+ node_ix(doc_node_count(a), airlock_int(i)) of
    | @{found = false, at = _} => 1
    | @{found = true, at = ia} => (
            case+ node_ix(doc_node_count(b), airlock_int(i)) of
            | @{found = false, at = _} => 1
            | @{found = true, at = ib} => test_miss(ieq(test_node_y(a, ia), test_node_y(b, ib))
                    andalso ieq(test_node_height(a, ia), test_node_height(b, ib)))
        )

fun same_nodes{nD1,tD1,nD2,tD2:nat}{n:nat} .<n>. (
    left: int(n),
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2),
    i: int,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else
        same_nodes(left - 1, a, b, (i + 1), (acc + node_geometry_differs(a, b, i)))

fun drain{nD1,tD1:nat}{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    view: VisualViewport,
    lh: PxSumNat
): Nat =
    if ile(visual_layout_pending(d), 0) then
        0
    else if left = 0 then
        1
    else let
        val _ = visual_layout_background(f, r, d, WIDTH_PIXELS, ViewRead, view, BACKGROUND_QUOTA)
        val _ = doc_layout_mode(f, d, lh, On, WIDTH_PIXELS)
        val _ = pause_microseconds(DRAIN_PAUSE_MICROSECONDS)
    in
        drain(left - 1, f, r, d, view, lh)
    end

fun shaped(f: !Font, r: !Rend, path: string, lh: PxSumNat, parallel: string): Doc = let
    val () = workers_set_wrap(toggle_of(c_strcmp(parallel, "0") <> 0))
    var d: Doc = doc_open()
    val _ = doc_load(d, path)
    val () = doc_set_caret_move(d, 0)
    val view: VisualViewport = @{anchorLine = ~1, offset = 0LL, height = VIEW_PIXELS}
    val _ = visual_layout_prepare_band(f, r, d, WIDTH_PIXELS, ViewRead, lh, view)
    val _ = drain(DRAIN_STEPS, f, r, d, view, lh)
    val _ = doc_layout_mode(f, d, lh, On, WIDTH_PIXELS)
in
    d
end

fun same_lines_checked{nD1,tD1,nD2,tD2:nat}(
    count: int,
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2)
): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then same_lines(n, a, b, 0, 0) else 1
end

fun same_nodes_checked{nD1,tD1,nD2,tD2:nat}(
    count: int,
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2)
): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then same_nodes(n, a, b, 0, 0) else 1
end

fun compare_docs{nD1,tD1,nD2,tD2:nat}(
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2),
    lh: PxSumNat
): Nat = let
    val ra = doc_visual_take(a)
    val rb = doc_visual_take(b)
    val rows = compare_rows(ra, rb)
    val () = doc_visual_put(a, ra)
    val () = doc_visual_put(b, rb)
    val lines = (
        if ine(doc_nlines(a), doc_nlines(b)) then
            1
        else
            same_lines_checked(doc_nlines(a), a, b)
    ): Nat
    val nodes = (
        if ine(doc_nnodes(a), doc_nnodes(b)) then
            1
        else
            same_nodes_checked(doc_nnodes(a), a, b)
    ): Nat
    val pending = visual_layout_pending(a) + visual_layout_pending(b)
in
    rows + pending + lines + nodes
end

fun runs{nD1,tD1:nat}{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    path: string,
    lh: PxSumNat,
    reference: !DocOf(nD1, tD1),
    i: int,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else let
        val started = mono_ns()
        val d = shaped(f, r, path, lh, "1")
        val elapsed = mono_ns() - started
        val errors: Nat = compare_docs(reference, d, lh)
        val () =
            println!("event=parallel_wrap_run run=", i, " errors=", errors, " elapsed_ns=", elapsed)
        val () = pending_work_publish(doc_free(d))
    in
        runs(left - 1, f, r, path, lh, reference, (i + 1), (acc + errors))
    end

fun runs_checked{nD1,tD1:nat}(
    count: int,
    f: !Font,
    r: !Rend,
    path: string,
    lh: PxSumNat,
    reference: !DocOf(nD1, tD1)
): Nat = let
    val n = airlock_int(count)
in
    if n >= 1 then
        runs(n, f, r, path, lh, reference, 0, 0)
    else let
        val () = println!("event=parallel_wrap status=rejected reason=bad_run_count")
    in
        1
    end
end

fun checked(f: !Font, r: !Rend): Nat = let
    val lh = font_document_line_px(f, font_line_h(f))
    val started = mono_ns()
    val reference = shaped(f, r, c_argv(1), lh, "0")
    val sequential = mono_ns() - started
    val before = mem_live()
    val errors: Nat = runs_checked(c_atoi(c_argv(2)), f, r, c_argv(1), lh, reference)
    val leaked = mem_live() - before
    val () = println!(
        "event=parallel_wrap_contracts workers=",
        workers_count(),
        " errors=",
        errors,
        " live_delta=",
        leaked,
        " sequential_ns=",
        sequential
    )
    val () = println!(
        "event=parallel_wrap_pool jobs=",
        workers_total(WORKER_TOTAL_JOBS),
        " steals=",
        workers_total(WORKER_TOTAL_STEALS),
        " busy_ns=",
        workers_total(WORKER_TOTAL_BUSY_NS),
        " cycles=",
        workers_total(WORKER_TOTAL_CYCLES),
        " instructions=",
        workers_total(WORKER_TOTAL_INSTRUCTIONS),
        " cache_misses=",
        workers_total(WORKER_TOTAL_CACHE_MISSES)
    )
    val () = pending_work_publish(doc_free(reference))
in
    (errors + test_miss(ieq(leaked, 0)))
end

(* The driver's worker variables (ANTHRACITE_WORKERS, _THREAD_JITTER, _WORKER_COUNTERS) are
   read once through the door and handed to the pool before it starts. *)
fun configured_workers(): void = let
    val (pf | ()) = ingress_open()
    val () = workers_configure(worker_config_read(pf | ))
    prval () = ingress_close(pf)
in
    ()
end

implement main0() =
    if ine(c_argc(), 3) then
        exit(2)
    else let
        val p = plat_open()
    in
        if not(plat_ok(p)) then let
            val () = plat_close(p)
        in
            exit(77)
        end else let
            val r = rend_open()
            val f = font_open()
            val () = font_set_px(f, 18)
            val () = configured_workers()
            val native = test_font_start(f)
            val errors = (if native then checked(f, r) else 1): Nat
            val () = font_free(f)
            val () = rend_close(r)
            val () = plat_close(p)
        in
            if igt(errors, 0) then exit(1) else ()
        end
    end
