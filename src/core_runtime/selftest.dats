#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "airlock.sats"
staload "core_runtime/text_engine_startup.sats"
staload "os/cstr.sats"
staload "os/selftest_fixture.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "core_render/gl.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
staload "data_ast/document/doc.sats"
staload "data_image/image.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/application/ui.sats"
staload "core_runtime/clipboard.sats"
staload "core_runtime/selftest.sats"

macdef SELFTEST_MIN_POLL_MS = 80
macdef SELFTEST_POLL_TIMEOUT_MS = 100
macdef SELFTEST_LIVE_MEMORY_BUDGET_BYTES = 12582912
macdef SELFTEST_TITLE_X = 24
macdef SELFTEST_TITLE_Y = 48
macdef SELFTEST_TITLE = "Anthracite"

fun run_core_fixture_tests(pf: !Ingress | r: !Rend, root: string): int = let
  val font_result = font_selftest(r)
  val doc_result = doc_selftest(root)
  val image_result = img_selftest()
  val app_result = app_selftest(pf | r, root)
  val () = println! ("font_selftest=", font_result)
  val () = println! ("doc_selftest=", doc_result)
  val () = println! ("img_selftest=", image_result)
  val () = println! ("app_selftest=", app_result)
  val ok = if ieq(font_result, 1) andalso ieq(doc_result, 1) andalso ieq(image_result, 1) andalso ieq(app_result, 1) then 1 else 0
in
  ok
end

fun run_core_selftests(pf: !Ingress | r: !Rend): int = let
  var root: Buf = buf_make(1)
  val opened = selftest_fixture_open(root)
  val ok = if opened then run_core_fixture_tests(pf | r, buf_cstr(root)) else 0
  val () = buf_free(root)
in ok end

fun print_start(start: int): void = let
  val () = print("budget start_ms=")
in
  print_int(start)
end

fun print_rss(rss: int): void = let
  val () = print(" rss_kb=")
in
  print_int(rss)
end

fun print_live(live: int): void = let
  val () = print(" live=")
in
  print_int(live)
end

fun print_poll(waited: int): void = let
  val () = print(" poll_ms=")
in
  print_int(waited)
end

fun print_clip(clip_ok: int): void = let
  val () = print(" clip=")
in
  print_int(clip_ok)
end

fun print_health(poll_ok: int, rss_ok: int): void = let
  val () = print(" poll_ok=")
  val () = print_int(poll_ok)
  val () = print(" rss_ok=")
in
  print_int(rss_ok)
end

fun print_budget_metrics(start: int, rss: int, live: int, waited: int, clip_ok: int, poll_ok: int, rss_ok: int): void = let
  val () = print_start(start)
  val () = print_rss(rss)
  val () = print_live(live)
  val () = print_poll(waited)
  val () = print_clip(clip_ok)
  val () = print_health(poll_ok, rss_ok)
in
  print_newline()
end

fun draw_self_frame(p: !Plat, r: !Rend, f: !Font): void = let
  var w: int = 0
  var h: int = 0
  val () = platform_dimensions(p, w, h)
  val () = rend_begin(r, w, h)
  val () = rend_rect(r, 0, 0, w, h, col_bg())
  (* The drawn width carries no meaning for the selftest title. *)
  val () = seen_int(font_draw(f, r, SELFTEST_TITLE_X, SELFTEST_TITLE_Y,
    c_str_ptr(SELFTEST_TITLE), c_strlen(SELFTEST_TITLE), col_text()))
  val () = rend_flush(r)
  val () = plat_swap(p)
in
end

fun drain_self_events {n:nat} .<n>. (pf: !Ingress | left: int(n), p: !Plat): void =
  if left = 0 then ()
  else if plat_pending(p) = 0 then ()
  else let
    val () = ingress_event_free(ingress_next_event(pf | p))
  in
    drain_self_events(pf | left - 1, p)
  end

(* plat_wait: events ready (>= 0) or a failed poll (< 0); a failure is logged
   and the poll budget bounds the retries. *)
fun self_wait_logged(p: !Plat, ms: int): void = let
  val ready = plat_wait(p, ms)
in if ready < 0 then println!("event=plat_wait status=failed result=", ready) else () end

fun wait_self_poll {n:nat} .<n>. (pf: !Ingress | left: int(n), p: !Plat, started: lint): int = let
  val elapsed = anth_ms(started, ingress_now(pf | ))
in
  if left = 0 then elapsed
  else if ige(elapsed, SELFTEST_POLL_TIMEOUT_MS) then elapsed
  else let
    val () = drain_self_events(pf | 64, p)
    val rem = imax(1, isub(SELFTEST_POLL_TIMEOUT_MS, elapsed))
    val () = self_wait_logged(p, rem)
  in
    wait_self_poll(pf | left - 1, p, started)
  end
end

fun self_poll_ms(pf: !Ingress | p: !Plat): int =
  wait_self_poll(pf | 16, p, ingress_now(pf | ))

implement runtime_selftest_memory_check(before) = let
  val after = mem_live()
  val ok: [r:nat | r <= 1] int(r) = if ieq(before, after) then 1 else 0
  val () = print("event=selftest_memory before_bytes=")
  val () = print_int(before)
  val () = print(" after_bytes=")
  val () = print_int(after)
  val () = print(" delta_bytes=")
  val () = print_int(isub(after, before))
  val () = print(" memory_ok=")
  val () = print_int(ok)
  val () = print_newline()
  val () = if ieq(ok, 0) then println!("event=selftest_memory status=failed") else ()
in
  ok
end

implement runtime_selftest(pf | p, r, started_at) = let
  val f = font_open()
  val _ = workspace_font_start(pf | f)
  val () = draw_self_frame(p, r, f)
  val elapsed = anth_ms(started_at, ingress_now(pf | ))
  val core_ok = run_core_selftests(pf | r)
  val clip_result = clipboard_selftest(pf | p)
  val waited = self_poll_ms(pf | p)
  val rss = ingress_rss_kb(pf | )
  val live = mem_live()
  val poll_ok = if waited >= SELFTEST_MIN_POLL_MS then 1 else 0
  val rss_ok = if live > 0 andalso live < SELFTEST_LIVE_MEMORY_BUDGET_BYTES then 1 else 0
  val () = print_budget_metrics(elapsed, rss, live, waited, clip_result, poll_ok, rss_ok)
  val () = font_free(f)
  val () = plat_stop(p)
  val all_ok: [r:nat | r <= 1] int(r) = if ieq(core_ok, 1) andalso ieq(clip_result, 1) andalso ieq(poll_ok, 1) andalso ieq(rss_ok, 1) then 1 else 0
  val () = if ieq(all_ok, 0) then println! ("event=selftest status=failed") else ()
in
  all_ok
end
