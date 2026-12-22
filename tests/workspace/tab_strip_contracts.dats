(* The tab strip of a pane (ui_workspace/tabs/ui_tab_strip.sats) without a display: the tab width
   between its bounds, the strip overflowing at the narrowest width, its scroll kept in range by a
   wheel notch or an arrow, the shown tab brought into view (when it is activated, opened or
   closed, or the window is resized) and the hit test of a scrolled strip.

   The strip is the one of a 1280 pixel window beside the default sidebar: it starts at x 280 and
   is 888 pixels wide, room for ten tabs at the narrowest width (88). While it overflows its arrows
   take 20 pixels at each end, so 848 pixels show tabs: 9 whole tabs and 56 pixels. An offset is
   written (first tab, pixels of it scrolled past); the largest of 20 tabs is
   20 * 88 - 848 = 912 = (10, 32). A failed case prints its name and the values found. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "foundation/pixel.sats"
staload "ui_workspace/tabs/ui_tab_strip.sats"

fun expect(name: string, ok: bool): int =
    if ok then
        0
    else let
        val () = println!("event=tab_strip case=", name, " status=failed")
    in
        1
    end

fun strip(avail: TabAvail, count: intGte(0)): TabStrip = @{x = 280, avail = avail, count = count}

fun scroll_at(first: intGte(0), shift: TabShift): TabScroll = @{first = first, shift = shift}

(* 1 when the scroll is not (first, shift); the scroll found is printed with the case. *)
fun scroll_is(sc: TabScroll, first: int, shift: int, name: string): int = let
    val same = sc.first = first andalso sc.shift = shift
    val () =
        if same then
            ()
        else
            println!("event=tab_strip case=", name, " first=", sc.first, " shift=", sc.shift)
in
    expect(name, same)
end

fun int_is(got: int, want: int, name: string): int = let
    val same = got = want
    val () =
        if same then
            ()
        else
            println!("event=tab_strip case=", name, " value=", got)
in
    expect(name, same)
end

(* ---- Width and overflow ------------------------------------------------------------- *)

fun widths(): int = let
    val one = int_is(tab_box_w(888, 1), 200, "one_tab_full_width")
    val none = int_is(tab_box_w(888, 0), 200, "no_tab_full_width")
    val five = int_is(tab_box_w(888, 5), 177, "five_tabs_share")
    val ten = int_is(tab_box_w(888, 10), 88, "ten_tabs_narrowest")
    val many = int_is(tab_box_w(888, 30), 88, "thirty_tabs_stop_at_narrowest")
    val tiny = int_is(tab_box_w(40, 1), 88, "tiny_strip_narrowest")
    val fits = expect("ten_tabs_fit", not(tab_strip_overflows(strip(888, 10))))
    val over = expect("eleven_tabs_overflow", tab_strip_overflows(strip(888, 11)))
in
    one + none + five + ten + many + tiny + fits + over
end

(* ---- The scroll in its range ------------------------------------------------------------ *)

fun clamps(): int = let
    val st = strip(888, 20)
    val big = scroll_is(tab_scroll_clamp(st, scroll_at(50, 0)), 10, 32, "clamp_past_end_to_max")
    val mid = scroll_is(tab_scroll_clamp(st, scroll_at(3, 7)), 3, 7, "clamp_keeps_inside")
    val edge = scroll_is(tab_scroll_clamp(st, scroll_at(10, 40)), 10, 32, "clamp_shift_past_max")
    val fits =
        scroll_is(tab_scroll_clamp(strip(888, 5), scroll_at(3, 5)), 0, 0, "clamp_fitting_strip")
in
    big + mid + edge + fits
end

(* A wheel notch or an arrow: one tab width, never past either end. *)
fun steps(): int = let
    val st = strip(888, 20)
    val fwd = scroll_is(tab_scroll_step(st, scroll_at(0, 0), TabStepForward), 1, 0, "step_forward")
    val back = scroll_is(tab_scroll_step(st, scroll_at(4, 10), TabStepBack), 3, 10, "step_back")
    val first =
        scroll_is(tab_scroll_step(st, scroll_at(0, 0), TabStepBack), 0, 0, "step_back_at_start")
    val near =
        scroll_is(tab_scroll_step(st, scroll_at(10, 0), TabStepForward), 10, 32, "step_to_end")
    val last =
        scroll_is(tab_scroll_step(st, scroll_at(10, 32), TabStepForward), 10, 32, "step_at_end")
    val shift =
        scroll_is(tab_scroll_step(st, scroll_at(0, 30), TabStepBack), 0, 0, "step_back_partial")
    val fits = scroll_is(
        tab_scroll_step(strip(888, 5), scroll_at(0, 0), TabStepForward),
        0,
        0,
        "step_fitting_strip"
    )
    val live_end =
        expect("forward_dead_at_end", not(tab_scroll_can(st, scroll_at(10, 32), TabStepForward)))
    val live_start =
        expect("back_dead_at_start", not(tab_scroll_can(st, scroll_at(0, 0), TabStepBack)))
    val live_mid = expect("back_live_at_end", tab_scroll_can(st, scroll_at(10, 32), TabStepBack))
in
    fwd + back + first + near + last + shift + fits + live_end + live_start + live_mid
end

(* ---- The shown tab in view -------------------------------------------------------------- *)

fun follows(): int = let
    val st = strip(888, 20)
    (* tab 15 ends at 16 * 88 = 1408: the view starts at 1408 - 848 = 560 = (6, 32) *)
    val right = scroll_is(tab_scroll_follow(st, scroll_at(0, 0), 15), 6, 32, "follow_right_of_view")
    val left = scroll_is(tab_scroll_follow(st, scroll_at(6, 32), 3), 3, 0, "follow_left_of_view")
    val inside = scroll_is(tab_scroll_follow(st, scroll_at(3, 0), 8), 3, 0, "follow_in_view_keeps")
    (* tab 12 ends at 1144 = 296 + 848 *)
    val partial =
        scroll_is(tab_scroll_follow(st, scroll_at(3, 0), 12), 3, 32, "follow_partly_shown")
    val none =
        scroll_is(tab_scroll_follow(st, scroll_at(50, 0), ~1), 10, 32, "follow_no_tab_clamps")
    val past =
        scroll_is(tab_scroll_follow(st, scroll_at(3, 0), 25), 3, 0, "follow_past_count_clamps")
in
    right + left + inside + partial + none + past
end

fun memo(
    sc: TabScroll,
    tab: [k:int | ~1 <= k] int(k),
    count: intGte(0),
    avail: TabAvail
): TabStripMemo = @{scroll = sc, tab = tab, count = count, avail = avail}

(* The memo brings the shown tab into view when it, the count or the width changes, and leaves a
   wheel's scroll alone while none does. *)
fun settles(): int = let
    val st = strip(888, 20)
    val opened = tab_strip_settle(st, tab_strip_memo_none(), 15)
    val open_ok = scroll_is(opened.scroll, 6, 32, "settle_first_frame_shows_tab")
    val wheeled = memo(tab_scroll_step(st, opened.scroll, TabStepForward), 15, 20, 888)
    val kept = tab_strip_settle(st, wheeled, 15)
    val kept_ok = scroll_is(kept.scroll, 7, 32, "settle_keeps_wheel_scroll")
    val switched = tab_strip_settle(st, kept, 2)
    val switch_ok = scroll_is(switched.scroll, 2, 0, "settle_tab_switch")
    (* scrolled away from tab 2 by the wheel, then the window narrows: tab 2 comes back *)
    val away = memo(scroll_at(12, 0), 2, 20, 888)
    val resized = tab_strip_settle(strip(600, 20), away, 2)
    val resize_ok = scroll_is(resized.scroll, 2, 0, "settle_resize")
    (* 8 of 20 tabs closed, tab 11 shown: the largest offset of 12 is 12 * 88 - 848 = (2, 32) *)
    val closed = tab_strip_settle(strip(888, 12), memo(scroll_at(10, 32), 11, 20, 888), 11)
    val close_ok = scroll_is(closed.scroll, 2, 32, "settle_close")
    (* every tab fits again: no scroll *)
    val few = tab_strip_settle(strip(888, 4), memo(scroll_at(10, 32), 3, 20, 888), 3)
    val few_ok = scroll_is(few.scroll, 0, 0, "settle_fits_again")
in
    open_ok + kept_ok + switch_ok + resize_ok + close_ok + few_ok
end

(* ---- Parts of the strip and the hit test after a scroll -------------------------------------- *)

fun part_code(p: TabStripPart): int =
    case+ p of
    | StripOutside() => 0
    | StripBack() => 1
    | StripForward() => 2
    | StripTabs() => 3

fun parts(): int = let
    val st = strip(888, 20)
    val before = int_is(part_code(tab_strip_part(st, 279)), 0, "part_left_of_strip")
    val back = int_is(part_code(tab_strip_part(st, 285)), 1, "part_back_arrow")
    val tabs = int_is(part_code(tab_strip_part(st, 300)), 3, "part_tabs")
    val fwd = int_is(part_code(tab_strip_part(st, 1150)), 2, "part_forward_arrow")
    val after = int_is(part_code(tab_strip_part(st, 1168)), 0, "part_right_of_strip")
    val fits = int_is(part_code(tab_strip_part(strip(888, 5), 285)), 3, "part_no_arrows_when_fits")
in
    before + back + tabs + fwd + after + fits
end

fun runs(): int = let
    val run = tab_strip_run(strip(888, 20), scroll_at(3, 32))
    val skip = int_is(run.skip, 3, "run_skips_tabs_left_of_view")
    val left = int_is(run.left, 300, "run_view_after_back_arrow")
    val shift = int_is(run.shift, 32, "run_shift")
    val right = int_is(run.right, 1148, "run_view_before_forward_arrow")
    val w = int_is(run.w, 88, "run_narrowest_width")
    val plain = tab_strip_run(strip(888, 5), scroll_at(3, 32))
    val plain_ok =
        int_is(plain.skip, 0, "run_fits_no_skip")
            + int_is(plain.left, 280, "run_fits_left")
            + int_is(plain.right, 1168, "run_fits_right")
            + int_is(plain.w, 177, "run_fits_width")
in
    skip + left + shift + right + w + plain_ok
end

(* Strip of 20 tabs scrolled to (3, 32): tab 3 starts at 300 - 32 = 268, so x 300 is 32 pixels
   into it; tab 4 starts at 356. The close button is a tab's last 24 pixels. *)
fun hits(): int = let
    val run = tab_strip_run(strip(888, 20), scroll_at(3, 32))
    val h0 = tab_run_hit(run, 300)
    val first =
        int_is(h0.at, 0, "hit_first_in_view")
            + int_is(h0.x, 268, "hit_first_left_edge")
            + expect("hit_first_not_close", not(h0.close))
    val h1 = tab_run_hit(run, 355)
    val close = int_is(h1.at, 0, "hit_close_same_tab") + expect("hit_close_button", h1.close)
    val h2 = tab_run_hit(run, 356)
    val next =
        int_is(h2.at, 1, "hit_next_tab")
            + int_is(h2.x, 356, "hit_next_left_edge")
            + expect("hit_next_not_close", not(h2.close))
    val arrow = int_is((tab_run_hit(run, 299)).at, ~1, "hit_back_arrow_no_tab")
    val fwd = int_is((tab_run_hit(run, 1148)).at, ~1, "hit_forward_arrow_no_tab")
    val plain = tab_strip_run(strip(888, 5), scroll_at(0, 0))
    val h3 = tab_run_hit(plain, 644)
    val fit = int_is(h3.at, 2, "hit_fitting_strip") + int_is(h3.x, 634, "hit_fitting_left_edge")
in
    first + close + next + arrow + fwd + fit
end

implement main0() = let
    val errors = widths() + clamps() + steps() + follows() + settles() + parts() + runs() + hits()
    val () = println!("event=tab_strip_contracts errors=", errors)
in
    if errors > 0 then exit(1) else ()
end
