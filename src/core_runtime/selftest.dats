#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "effect/need.sats"
staload "core_runtime/document_log.sats"
staload "ingress/ingress.sats"
staload "foundation/instant.sats"
#include "foundation/doc_pixel_ops.hats"
staload "airlock.sats"
staload "core_runtime/text_engine_startup.sats"
staload "os/cstr.sats"
staload "os/selftest_fixture.sats"
staload "os/diag.sats"
staload "win/win.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "foundation/palette.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/layout_engine.sats"
staload "data_ast/selftest/ast_test.sats"
staload "data_image/image.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/application/ui.sats"
staload "ui_workspace/application/render_effects.sats"
staload "core_runtime/platform_wait.sats"
staload "core_runtime/clipboard.sats"
staload "foundation/work_tally.sats"
staload "core_runtime/work_publish.sats"
staload "core_runtime/selftest.sats"

macdef SELFTEST_MIN_POLL_MS = 80
macdef SELFTEST_POLL_TIMEOUT_MS = 100
(* Of what is left once the renderer is closed: 12 MiB less the 128 KiB of OpenGL's vertices. *)
macdef SELFTEST_LIVE_MEMORY_BUDGET_BYTES = 12451840
macdef SELFTEST_TITLE_X = 24
macdef SELFTEST_TITLE_Y = 48
macdef SELFTEST_TITLE = "Anthracite"

(* The note save checks of the document self test, through the door: a large file loads
   (when the build left its configure log), a save to the unsaved copy lands there and not
   in the note, and the physical save writes the note and removes the copy. *)
fun selftest_big_load(pf: !Ingress | ):<1> void = let
    var d_big: Doc = doc_open()
    val path = "build/CMakeFiles/CMakeConfigureLog.yaml"
    val big_load =
        doc_load_read(d_big, path, answer_note(ingress_answer(pf | NeedNote(need_path(path)))))
    val big_ok = doc_load_log(path, big_load)
    val () = doc_load_free(big_load)
    val big_lines = doc_nlines(d_big)
    val big_h = doc_layout(d_big, 18)
    val big_len = doc_text_len(d_big)
    (* the last 10 bytes; a shorter text starts at 0 (doc_line_of answers 0 for 0) *)
    val big_tail = (
        if big_len >= 10 then
            arith_sub(big_len, 10)
        else
            0
    ): DocPos
    val big_c_line = doc_line_of(d_big, big_tail)
    val () = pending_work_publish(doc_free(d_big))
    val big_digit = (if big_ok then 1 else 0): int
in
    println!("big_load=", big_digit, " lines=", big_lines, " h=", big_h, " last_line=", big_c_line)
end

(* 1: every check of a part passed; 0: one failed. *)
typedef Passed = [r:nat | r <= 1] int(r)

fun note_state(pf: !Ingress | path: string):<1> NoteState =
    answer_note_state(ingress_answer(pf | NeedNoteState(need_path(path), false)))

fun selftest_note_saves(pf: !Ingress | root: string):<1> Passed = let
    var dvfs: Doc = doc_open()
    val text = "vfs test content\n"
    val () = (
        case+ strlen_of(text) of
        | ~StrlenFits(n) => doc_insert(dvfs, c_str_ptr(text), n)
        | ~StrlenTooLong() => ()
    )
    val disk_path = need_path_in(root, "vfs.txt")
    val p = buf_cstr(disk_path)
    val shadow_ok = ingress_told(
        "selftest",
        doc_saved(ingress_answer(pf | doc_save_need(dvfs, p, WriteNoteShadow())))
    )
    val s1 = note_state(pf | p)
    val vfs_ok1 = (
        if shadow_ok andalso s1.shadow andalso not(s1.exists) then
            1
        else
            0
    ): Passed
    val physical_ok = ingress_told(
        "selftest",
        doc_saved(ingress_answer(pf | doc_save_need(dvfs, p, WriteNotePhysical())))
    )
    val s2 = note_state(pf | p)
    val vfs_ok2 = (
        if physical_ok andalso s2.exists andalso not(s2.shadow) then
            1
        else
            0
    ): Passed
    val () = (
        case+ ingress_unlink(pf | p) of
        | ~EffectDone() => ()
        | ~EffectFailed(_) => report_failure("selftest_unlink", p)
    )
    val () = pending_work_publish(doc_free(dvfs))
    val () = buf_free(disk_path)
    val vfs_ok = (if vfs_ok1 = 1 andalso vfs_ok2 = 1 then 1 else 0): Passed
    val () = println!("vfs_autosave=", vfs_ok, " in_ram=", vfs_ok1, " close_disk=", vfs_ok2)
in
    vfs_ok
end

(* A finding of the AST self test as one line (the golden dump got is freed after it). *)
fun ast_finding_print(f: AstFinding):<1> void =
    case+ f of
    | ~AstGoldenMissed(got, want, v) => let
            val () =
                println!("ast_fail=golden got=[", buf_cstr(got), "] want=[", want, "] verify=", v)
        in
            buf_free(got)
        end
    | ~AstFuzzMissed(seed, step) => println!("ast_fail=fuzz seed=", seed, " step=", step)
    | ~AstFuzzStepsRejected(steps) =>
        println!("event=ast_fuzz status=rejected reason=negative_steps steps=", steps)

(* The findings in the order given, one line each. *)
fun ast_findings_print{n:nat} .<n>. (f: AstFindingsOf(n)):<1> void =
    case+ f of
    | ~AstFindingsNone() => ()
    | ~AstFindingsMore(finding, rest) => let
            val () = ast_finding_print(finding)
        in
            ast_findings_print(rest)
        end

(* The AST self test, right after the document's: its failed checks are printed where the
   document self test printed them. 1 when every check passed. *)
fun ast_selftest_run():<1> Passed = let
    val @{passed = passed, findings = findings, work = work} = ast_selftest()
    val () = pending_work_publish(work)
    val () = ast_findings_print(findings)
in
    passed
end

(* The document self test's lines, in the order its checks ran. *)
fun doc_selftest_print(t: DocSelftest):<1> void = let
    val a = t.kinds_a
    val b = t.kinds_b
    val c = t.kinds_c
    val l = t.layout
    val h = t.history
    val e = t.delete
    val f = t.folding
    val () = println!("gap=", a.gap, " h=", a.h, " li=", a.li, " task=", a.task, " code=", a.code)
    val () = println!(
        "table=",
        b.table,
        " quote=",
        b.quote,
        " wiki=",
        b.wiki,
        " img=",
        b.img,
        " tag=",
        b.tag
    )
    val () = println!(
        "high=",
        c.high,
        " math=",
        c.math,
        " mathb=",
        c.mathb,
        " fn=",
        c.fndef,
        " fm=",
        c.fm
    )
    val () = println!(
        "span=",
        l.span,
        " inc=",
        l.inc,
        " fold=",
        l.folded,
        " y0=",
        l.y0,
        " y=",
        l.y,
        " col=",
        l.col,
        " tl=",
        l.tl
    )
    val () = println!(
        "undo=",
        h.undo,
        " redo=",
        h.redo,
        " wrap=",
        h.wrap,
        " nav=",
        h.nav,
        " ml_undo=",
        h.ml_undo
    )
    val () = println!(
        "del_mid=",
        e.mid,
        " del_tail=",
        e.tail,
        " del_utf=",
        e.utf,
        " del_twice=",
        e.twice
    )
in
    println!(
        "fold_preserve=",
        f.preserve,
        " fold_leaf=",
        f.leaf,
        " fold_delim=",
        f.delim,
        " fold_deep=",
        f.deep,
        " fold_shift=",
        f.shift
    )
end

(* The document self test: its lines printed, 1 when every check passed. *)
fun doc_selftest_run():<1> Passed = let
    var work: PendingWork = pending_work_none()
    val t = doc_selftest(work)
    val () = pending_work_publish(work)
    val () = doc_selftest_print(t)
in
    t.passed
end

fun run_core_fixture_tests(pf: !Ingress | r: !Rend, root: string):<1> Passed = let
    val font_result = font_selftest(r)
    val core_doc = doc_selftest_run()
    val core_ast = ast_selftest_run()
    val () = selftest_big_load(pf | )
    val saves = selftest_note_saves(pf | root)
    val doc_result = (
        if core_doc = 1 andalso core_ast = 1 andalso saves = 1 then
            1
        else
            0
    ): Passed
    val image_check = img_selftest()
    val () = image_selftest_log(image_check)
    val () = println!(
        "png=",
        image_check.png,
        " bmp=",
        image_check.bmp,
        " jpg=",
        image_check.jpg,
        " resize=",
        image_check.resize,
        " r=",
        image_check.red,
        " g=",
        image_check.green,
        " b=",
        image_check.blue
    )
    val image_result = img_selftest_passed(image_check)
    val app_result = app_selftest(pf | r, root)
    val () = println!("font_selftest=", font_result)
    val () = println!("doc_selftest=", doc_result)
    val () = println!("img_selftest=", image_result)
    val () = println!("app_selftest=", app_result)
    val ok: Passed =
        if font_result = 1 andalso doc_result = 1 andalso image_result = 1 andalso app_result = 1
        then
            1
        else
            0
in
    ok
end

fun run_core_selftests(pf: !Ingress | r: !Rend):<1> Passed = let
    var root: Buf = buf_make(1)
    val opened = selftest_fixture_open(root)
    val ok: Passed =
        if opened then
            run_core_fixture_tests(pf | r, buf_cstr(root))
        else
            0
    val () = buf_free(root)
in
    ok
end

fun print_start(start: Nat):<1> void = let
    val () = print("budget start_ms=")
in
    print_int(start)
end

fun print_rss(rss: Nat):<1> void = let
    val () = print(" rss_kb=")
in
    print_int(rss)
end

fun print_live(live: Nat, left: Nat):<1> void = let
    val () = print(" live=")
    val () = print_int(live)
    val () = print(" drawing=")
in
    print_int(arith_sub(live, left))
end

fun print_poll(waited: Nat):<1> void = let
    val () = print(" poll_ms=")
in
    print_int(waited)
end

fun print_clip(clip_ok: Passed):<1> void = let
    val () = print(" clip=")
in
    print_int(clip_ok)
end

fun print_health(poll_ok: Passed, rss_ok: Passed):<1> void = let
    val () = print(" poll_ok=")
    val () = print_int(poll_ok)
    val () = print(" rss_ok=")
in
    print_int(rss_ok)
end

fun print_budget_metrics(
    start: Nat,
    rss: Nat,
    live: Nat,
    left: Nat,
    waited: Nat,
    clip_ok: Passed,
    poll_ok: Passed,
    rss_ok: Passed
):<1> void = let
    val () = print_start(start)
    val () = print_rss(rss)
    val () = print_live(live, left)
    val () = print_poll(waited)
    val () = print_clip(clip_ok)
    val () = print_health(poll_ok, rss_ok)
in
    print_newline()
end

fun draw_self_frame(p: !Plat, r: !Rend, f: !Font):<1> void = let
    val @(w, h) = platform_dimensions(p)
    val () = rend_begin(r, w, h)
    val () = rend_rect(r, 0, 0, w, h, col_bg())
    val () = (
        case+ strlen_of(SELFTEST_TITLE) of
        | ~StrlenFits(n) =>
            (* The drawn width carries no meaning for the selftest title. *)
            seen_int(font_draw(
                f,
                r,
                SELFTEST_TITLE_X,
                SELFTEST_TITLE_Y,
                c_str_ptr(SELFTEST_TITLE),
                n,
                col_text()
            ))
        | ~StrlenTooLong() => ()
    )
    val () = rend_flush(r)
in
    (* one frame, and nothing of it is drawn again *)
    case+ rend_present(r, p) of
    | PresentedWell() => ()
    | PresentedAnew() => ()
end

(* Milliseconds from a to b: 0 when b is before a, saturating at the largest int. *)
fn elapsed_ms(a: Instant, b: Instant):<> [r:nat] int(r) =
    if b > a then let
        val ms = (b - a) / 1000000LL
    in
        if ms > 2147483647LL then
            SIGNED_INT_MAX_VALUE
        else
            int_of_llint(ms)
    end else
        0

fun wait_self_poll{n:nat} .<n>. (
    pf: !Ingress | left: int(n),
    p: !Plat,
    started: Instant
):<1> Nat = let
    val elapsed = elapsed_ms(started, ingress_now(pf | ))
in
    if left = 0 then
        elapsed
    else if elapsed >= SELFTEST_POLL_TIMEOUT_MS then
        elapsed
    else let
        val () = platform_drain(pf | 64, p)
        (* elapsed is below the timeout here, so the remainder is at least 1 *)
        val rem = arith_sub(SELFTEST_POLL_TIMEOUT_MS, elapsed)
        val () = platform_wait_logged(pf | p, rem)
    in
        wait_self_poll(pf | left - 1, p, started)
    end
end

fun self_poll_ms(pf: !Ingress | p: !Plat):<1> Nat = wait_self_poll(pf | 16, p, ingress_now(pf | ))

implement runtime_selftest_memory_check(before) = let
    val after = mem_live()
    val ok = (if before = after then 1 else 0): Passed
    val () = print("event=selftest_memory before_bytes=")
    val () = print_int(before)
    val () = print(" after_bytes=")
    val () = print_int(after)
    val () = print(" delta_bytes=")
    val () = print_int(arith_sub(after, before))
    val () = print(" memory_ok=")
    val () = print_int(ok)
    val () = print_newline()
    val () =
        if ok = 0 then
            println!("event=selftest_memory status=failed")
        else
            ()
in
    ok
end

implement runtime_selftest(pf | p, r, started_at) = let
    val f = font_open()
    (* a failed start is logged by workspace_font_start itself; the frame is drawn without text *)
    val _ = workspace_font_start(pf | f)
    val () = draw_self_frame(p, r, f)
    val elapsed = elapsed_ms(started_at, ingress_now(pf | ))
    val core_ok = run_core_selftests(pf | r)
    val clip_result = clipboard_selftest(pf | p)
    val waited = self_poll_ms(pf | p)
    val rss = ingress_rss_kb(pf | )
    val live = mem_live()
    val () = rend_close(r)
    val held = mem_live()
    val shown = plat_frame_bytes(p)
    (* a frame the window still holds is drawing too *)
    val left = (
        if shown <= held then
            arith_sub(held, shown)
        else
            held
    ): Nat
    val poll_ok = (if waited >= SELFTEST_MIN_POLL_MS then 1 else 0): Passed
    val rss_ok = (
        if left > 0 andalso left < SELFTEST_LIVE_MEMORY_BUDGET_BYTES then
            1
        else
            0
    ): Passed
    val () = print_budget_metrics(elapsed, rss, live, left, waited, clip_result, poll_ok, rss_ok)
    val () = font_free(f)
    val () = plat_stop(p)
    val all_ok = (
        if core_ok = 1 andalso clip_result = 1 andalso poll_ok = 1 andalso rss_ok = 1 then
            1
        else
            0
    ): Passed
    val () =
        if all_ok = 0 then
            println!("event=selftest status=failed")
        else
            ()
in
    all_ok
end
