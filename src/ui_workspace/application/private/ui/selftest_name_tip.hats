(* A cut name's box: it waits, appears, is dismissed by a press, and never shows for a name
   that fits or away from the list. *)
macdef NAME_TIP_TEST_LONG =
    "tip-vault/cok-uzun-bir-dosya-adi-ki-sol-panele-hicbir-zaman-sigmayacak.md"

fun selftest_name_tip_state(pf: !Ingress | root: string): App_record = let
    val () = selftest_scroll_dir(pf | root, "tip-vault")
    val () = selftest_scroll_note(pf | root, NAME_TIP_TEST_LONG)
    val () = selftest_scroll_note(pf | root, "tip-vault/kisa.md")
    val vault = selftest_fixture_path(root, "tip-vault")
    var km = keymap_empty()
    val () = config_load_keybindings(pf | km)
in
    app_record_make(
        vault,
        TNil(),
        buf_make(0),
        buf_make(0),
        buf_make(0),
        0,
        buf_make(0),
        buf_make(0),
        buf_make(0),
        0,
        buf_make(0),
        buf_make(0),
        buf_make(0),
        18,
        18,
        ViewEdit(),
        false,
        0,
        0,
        true,
        280,
        0,
        km,
        ClosedNone(),
        ingress_now(pf | )
    )
end

(* The pointer on tree row `row` at time now; true when a box is shown after the frame. *)
fun selftest_tip_frame{row:nat | row <= 1}(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    x: Px,
    row: int(row),
    now: Instant
): bool = let
    val () = s.hoverx := x
    val () =
        s.hovery :=
            arith_add(tree_top_y_of(s), arith_add(arith_mul(row, SCROLL_TEST_ROW_PIXELS), 16))
    val () = s.now := now
    val () = draw_name_tip(f, r, s, 800, 600)
    val key = s.tip_key
    val deadline = s.tip_deadline_ns
in
    ige(key, 0) andalso deadline = 0L
end

(* Row 0 is the long name, row 1 the short one. *)
fun selftest_tip_rows(f: !Font, r: !Rend, s: &App_record >> _): bool = let
    val early = selftest_tip_frame(f, r, s, 60, 0, 1000000000L)
    val armed = not(early) andalso ige(s.tip_key, 0) andalso s.tip_deadline_ns > 0L
    val shown = selftest_tip_frame(f, r, s, 61, 0, 1000000000L + NAME_TIP_DELAY_NS)
    val short = not(selftest_tip_frame(f, r, s, 60, 1, 3000000000L)) andalso ilt(s.tip_key, 0)
    val away = not(selftest_tip_frame(f, r, s, 400, 0, 4000000000L)) andalso ilt(s.tip_key, 0)
    val _ = selftest_tip_frame(f, r, s, 60, 0, 5000000000L)
    val () = name_tip_dismiss(s)
    val dismissed = not(selftest_tip_frame(f, r, s, 60, 0, 7000000000L))
    val () = s.sidew := 2000
    val wide = not(selftest_tip_frame(f, r, s, 60, 0, 8000000000L)) andalso ilt(s.tip_key, 0)
    val () = s.sidew := 280
    val () = println!(
        "event=name_tip armed=",
        armed,
        " shown=",
        shown,
        " short=",
        short,
        " away=",
        away,
        " dismissed=",
        dismissed,
        " wide=",
        wide
    )
in
    armed andalso shown andalso short andalso away andalso dismissed andalso wide
end

(* A name wider than the box is broken into lines that fit it. *)
fun selftest_tip_wrap(f: !Font, r: !Rend): bool = let
    var text: Buf = buf_make(128)
    val () = buffer_append_string(
        text,
        "cok uzun bir ad-ki_tek satira.sigmaz ğüşıöçğüşıöçğüşıöçğüşıöçğüşıöç"
    )
    var seg: Buf = buf_make(64)
    val @(lines, widest) = name_tip_measure(200, f, r, text, 0, 150, seg, 0, 0)
    val () = buf_free(seg)
    val () = buf_free(text)
    val () = println!("event=name_tip_wrap lines=", lines, " widest=", widest)
in
    igt(lines, 2) andalso ile(widest, 150)
end

(* What the loop is told while the box is due `ahead` nanoseconds from now. *)
fun selftest_tip_wait(pf: !Ingress | state: App_record, ahead: lint): @(App_record, bool, int) = let
    var app = APP(state)
    val () =
        case+ app of
        | @APP(s) => let
                val () = s.tip_key := 0
                val () = s.tip_deadline_ns := ingress_now(pf | ) + ahead
            in
                fold@(app)
            end
    val delay = app_idle_wait(pf | app)
    val due = app_work_pending(pf | app)
    val+ ~APP(s) = app
in
    (s, due, delay)
end

(* The loop sleeps until the box is due, then asks for a frame. *)
fun selftest_tip_timer(pf: !Ingress | state: App_record): @(App_record, bool) = let
    val (state1, early, waiting) = selftest_tip_wait(pf | state, NAME_TIP_DELAY_NS)
    val (state2, due, delay) = selftest_tip_wait(pf | state1, 0L - 1L)
    val () = println!("event=name_tip_timer wait=", waiting, " early=", early, " due=", due)
in
    (
        state2,
        not(early)
            andalso igt(waiting, 0)
            andalso ile(waiting, 500)
            andalso due
            andalso ieq(delay, 0)
    )
end

fun selftest_name_tip(pf: !Ingress | r: !Rend, root: string): int = let
    var s: App_record = selftest_name_tip_state(pf | root)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    val () = font_set_px(f, 18)
    val () = rend_begin(r, 800, 600)
    val () = s.last_h := 600
    val () = ensure_tree_fresh(pf | s)
    val rows = selftest_tip_rows(f, r, s)
    val wrapped = selftest_tip_wrap(f, r)
    val () = font_free(f)
    val (s2, timed) = selftest_tip_timer(pf | s)
    val () = selftest_search_release(s2)
in
    if native andalso rows andalso wrapped andalso timed then
        1
    else
        0
end
