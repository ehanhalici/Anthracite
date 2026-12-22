(* The tab strip of each pane (ui_workspace/tabs/ui_tab_strip.sats) placed in the window: the left
   pane's (or the only one's) starts right of the sidebar, the right pane's right of the divider at
   mid; a strip ends 6 pixels before the mode button, or 4 before the divider. Its scroll and what
   it last brought into view are strip_l and strip_r. *)

(* A pane's left edge plus its width: the divider of split panes. *)
typedef StripMid = [m:nat | m <= 2 * PX_MAX] int(m)

(* The mode button's left edge (topbar_mode_btn_x), a window width less a text width. *)
fun mode_btn_left(w: PxPos, modew: PxSumNat): [x:int | ~PX_SUM_MAX - 10 <= x; x <= PX_MAX] int(x) =
    arith_sub(w, arith_add(modew, 10))

(* A pane's number: 0 the left or only one, 1 the right one. *)
typedef PaneIx = natLte(1)

(* The pane whose tabs a strip shows, or ~1 for a strip of every tab. *)
typedef PaneFilter = [p:int | ~1 <= p; p <= 1] int(p)

(* The number of open tabs. *)
typedef TabCount = natLte(TABS_MAX)

(* The pane a stored pane byte names. *)
fun pane_ix(code: int): PaneIx = if ieq(code, 1) then 1 else 0

fun strip_left(s: &App_record, mid: StripMid, pane: PaneIx): TabStripX =
    if is_on(s.split) andalso ieq(pane, 1) then
        arith_add(mid, 4)
    else
        topbar_tabs_x0(s)

fun strip_avail(s: &App_record, w: PxPos, mid: StripMid, x: TabStripX, pane: PaneIx): TabAvail = let
    val bx = mode_btn_left(w, s.modew)
in
    if is_on(s.split) andalso ieq(pane, 1) then
        max(40, arith_sub(arith_sub(bx, 6), x))
    else if is_on(s.split) then
        max(40, arith_sub(arith_sub(mid, 4), x))
    else
        max(60, arith_sub(arith_sub(bx, 6), x))
end

(* The tabs of pane among the first t tabs, counted from i with acc of them before i, and the place
   among them of tab act (place: ~1 while it is not met). A tab past the pane bytes is the left
   pane's, as the tab bar's walk has it. Positions are counted up as t less what is left, so no
   bound on t is needed. *)
fun pane_place_in{c,l:nat | l <= c}{t,i,a:nat | i <= t; a <= i} .<t-i>. (
    tp: !BufN(c),
    l: int(l),
    t: int(t),
    i: int(i),
    pane: PaneIx,
    act: TabIx,
    acc: int(a),
    place: [p:int | p >= ~1] int(p)
): [k:nat | k <= t] @(int(k), [p:int | p >= ~1] int(p)) =
    if i >= t then
        @(acc, place)
    else let
        val here = (
            if i < l then
                ieq(bufn_get(tp, i), pane)
            else
                ieq(pane, 0)
        ): bool
        val place2 = (if here andalso ieq(i, act) then acc else place): [p:int | p >= ~1] int(p)
        val next = arith_sub(t, arith_sub(arith_sub(t, i), 1))
    in
        if here then
            pane_place_in(
                tp,
                l,
                t,
                next,
                pane,
                act,
                arith_sub(t, arith_sub(arith_sub(t, acc), 1)),
                place2
            )
        else
            pane_place_in(tp, l, t, next, pane, act, acc, place2)
    end

fun pane_place{t:nat}(
    tp: &Buf >> _,
    t: int(t),
    pane: PaneIx,
    act: TabIx
): [k:nat | k <= t] @(int(k), [p:int | p >= ~1] int(p)) = let
    val () = buf_index_var(tp)
    val l = bufn_len(tp)
    val r = pane_place_in(tp, l, t, 0, pane, act, 0, arith_neg(1))
    val () = buf_unindex_var(tp)
in
    r
end

(* The strip of pane (0 the left or only pane, 1 the right one) among total tabs, and the place in
   it of the tab the pane shows (~1 when that tab is not in it). *)
fun pane_strip(
    s: &App_record,
    w: PxPos,
    mid: StripMid,
    pane: PaneIx,
    total: intGte(0)
): @(TabStrip, [p:int | p >= ~1] int(p)) = let
    val x = strip_left(s, mid, pane)
    val avail = strip_avail(s, w, mid, x, pane)
in
    if is_on(s.split) then let
        val act = tab_ix(if ieq(pane, 1) then s.righti else s.active)
        val @(count, place) = pane_place(s.tab_pane, total, pane, act)
    in
        @(@{x = x, avail = avail, count = count}, place)
    end else let
        val act = tab_ix(pane_of(s.focus, s.active, s.righti))
        val place = (if act < total then act else arith_neg(1)): [p:int | p >= ~1] int(p)
    in
        @(@{x = x, avail = avail, count = total}, place)
    end
end

fun strip_memo(s: &App_record, pane: PaneIx): TabStripMemo =
    if is_on(s.split) andalso ieq(pane, 1) then
        s.strip_r
    else
        s.strip_l

fun strip_memo_put(s: &App_record >> _, pane: PaneIx, m: TabStripMemo): void =
    if is_on(s.split) andalso ieq(pane, 1) then
        s.strip_r := m
    else
        s.strip_l := m

(* The strips of a frame, the shown tab of each brought into view when it, the tab count or the
   strip's width changed since the last frame; the right strip only while the panes are split
   (the left one stands for it otherwise). *)
fun tab_strips_settle(
    s: &App_record >> _,
    w: PxPos,
    mid: StripMid,
    total: intGte(0)
): @(TabStrip, TabStrip) = let
    val @(st0, at0) = pane_strip(s, w, mid, 0, total)
    val () = s.strip_l := tab_strip_settle(st0, s.strip_l, at0)
in
    if is_on(s.split) then let
        val @(st1, at1) = pane_strip(s, w, mid, 1, total)
        val () = s.strip_r := tab_strip_settle(st1, s.strip_r, at1)
    in
        @(st0, st1)
    end else
        @(st0, st0)
end

(* The pane whose strip is under x: the right one right of the divider of split panes. *)
fun strip_pane_at(s: &App_record, mid: StripMid, x: Px): PaneIx =
    if is_on(s.split) andalso ige(x, mid) then
        1
    else
        0

fun strip_scroll_step(s: &App_record >> _, pane: PaneIx, st: TabStrip, dir: TabStep): void = let
    var m = strip_memo(s, pane)
    val () = m.scroll := tab_scroll_step(st, m.scroll, dir)
in
    strip_memo_put(s, pane, m)
end

(* A left press on an arrow of a strip that overflows scrolls it one tab that way. *)
fun press_strip_arrows(s: &App_record >> _, w: PxPos, hit: DownHit): void =
    if is_btn(hit.button, BtnLeft) then let
        val mid = pane_mid(side_open_w(s), w)
        val pane = strip_pane_at(s, mid, hit.x)
        val total = tabs_len(s.tabs)
        val @(st, _) = pane_strip(s, w, mid, pane, total)
    in
        case+ tab_strip_part(st, hit.x) of
        | StripBack() => strip_scroll_step(s, pane, st, TabStepBack)
        | StripForward() => strip_scroll_step(s, pane, st, TabStepForward)
        | StripTabs() => ()
        | StripOutside() => ()
    end else
        ()

(* A wheel notch over a strip that overflows scrolls it one tab (dir: back for a notch up);
   false when the notch is not over such a strip, which leaves it to the note as before. *)
fun wheel_strip(s: &App_record >> _, b: Pointer, dir: TabStep): bool =
    if not(b.y >= 0 andalso b.y < s.tb_h) then
        false
    else let
        val w = s.last_w
        val mid = pane_mid(side_open_w(s), w)
        val pane = strip_pane_at(s, mid, b.x)
        val total = tabs_len(s.tabs)
        val @(st, _) = pane_strip(s, w, mid, pane, total)
    in
        if tab_strip_overflows(st) then (
            case+ tab_strip_part(st, b.x) of
            | StripOutside() => false
            | StripBack() => (strip_scroll_step(s, pane, st, dir); true)
            | StripForward() => (strip_scroll_step(s, pane, st, dir); true)
            | StripTabs() => (strip_scroll_step(s, pane, st, dir); true)
        ) else
            false
    end
