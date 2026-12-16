#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "foundation/pixel.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tabs/ui_tab_strip.sats"

(* Every + - * / % below is proven (arith_strict): the widths are constants or screen
   coordinates, and the offset is only ever subtracted from the tab count (a natural minus a
   natural fits without a bound on the count). *)
#include "foundation/arith_strict.hats"
#include "foundation/quotient.hats"

(* The quotient of a natural by the narrowest tab width and what is left of it (prelude DIVMOD
   lemmas). *)
prfn by_min_w{v:nat}(): [88 * ndiv(v,88) <= v; v < 88 * ndiv(v,88) + 88] void = let
    prval [q:int,r:int] pdm = divmod_istot{v,TAB_W_MIN}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
    prval () = mul_elim(pq)
in
end

implement tab_scroll_none() = @{first = 0, shift = 0}

implement tab_strip_memo_none() = @{scroll = tab_scroll_none(), tab = ~1, count = 0, avail = 0}

implement tab_box_w(avail, count) =
    if count = 0 then
        UI_TAB_FIXED_WIDTH
    else
        min(UI_TAB_FIXED_WIDTH, max(UI_TAB_MIN_WIDTH, avail / count))

(* count tabs at the narrowest width are wider than avail: avail / 88 < count means
   avail < 88 * count. *)
fn overflows{a,n:nat}(avail: int(a), count: int(n)):<> bool(a < 88 * n) = let
    prval () = by_min_w{a}()
in
    avail / UI_TAB_MIN_WIDTH < count
end

implement tab_strip_overflows(st) = overflows(st.avail, st.count)

(* The pixel offset m * 88 - vis as a first tab and a shift, for vis = 88 * vq + vr below
   m * 88: m - vq tabs when vr is 0, else one tab less and 88 - vr pixels of it. *)
fn offset_before{m,vq,vr:nat | vq < m; vr < 88}(
    m: int(m),
    vq: int(vq),
    vr: int(vr)
):<> [f:nat | f <= m] @(int(f), TabShift) =
    if vr = 0 then
        @(m - vq, 0)
    else
        @(m - vq - 1, UI_TAB_MIN_WIDTH - vr)

(* Whether the offset (f, s) is before (g, t). *)
fn scroll_before{f,s,g,t:int}(
    f: int(f),
    s: int(s),
    g: int(g),
    t: int(t)
):<> bool(f < g || (f == g && s < t)) =
    if f < g then
        true
    else if f = g then
        s < t
    else
        false

(* The visible width of an overflowing strip a wide (between its arrows), as 88 * vq + vr. *)
typedef Visible(a:int) =
    [vq,vr:nat | vr < 88; 88 * vq + vr == a - 2 * TAB_ARROW_W] @(int(vq), int(vr))

fn visible_of{a:int | 2 * TAB_ARROW_W <= a; a <= TAB_AVAIL_MAX}(avail: int(a)):<> Visible(a) = let
    val vis = avail - 2 * UI_TAB_ARROW_WIDTH
    prval () = by_min_w{a - 40}()
    val vq = vis / UI_TAB_MIN_WIDTH
in
    @(vq, vis - UI_TAB_MIN_WIDTH * vq)
end

(* The largest offset of n tabs in an overflowing strip avail wide: the last tab's right edge
   at the view's right edge. *)
fn scroll_max{a,n:nat | 2 * TAB_ARROW_W <= a; a <= TAB_AVAIL_MAX; a < 88 * n}(
    avail: int(a),
    count: int(n)
):<> [f:nat | f <= n] @(int(f), TabShift) = let
    val @(vq, vr) = visible_of(avail)
in
    offset_before(count, vq, vr)
end

(* The offset in [0, max] of a strip that overflows. *)
fn clamp_over{a,n:nat | 2 * TAB_ARROW_W <= a; a <= TAB_AVAIL_MAX; a < 88 * n}(
    avail: int(a),
    count: int(n),
    first: intGte(0),
    shift: TabShift
):<> [f:nat | f <= n] @(int(f), TabShift) = let
    val @(mf, ms) = scroll_max(avail, count)
in
    if scroll_before(mf, ms, first, shift) then
        @(mf, ms)
    else
        @(first, shift)
end

implement tab_scroll_clamp(st, sc) = let
    val avail = st.avail
    val count = st.count
in
    if overflows(avail, count) then let
        val @(f, s) = clamp_over(avail, count, sc.first, sc.shift)
    in
        @{first = f, shift = s}
    end else
        tab_scroll_none()
end

(* Tab k of n shown whole: back to its left edge when it starts before the offset, forward so
   its right edge meets the view's right edge when it ends after the view. *)
fn follow_over{a,n,k:nat | 2 * TAB_ARROW_W <= a; a <= TAB_AVAIL_MAX; a < 88 * n; k < n}(
    avail: int(a),
    count: int(n),
    first: intGte(0),
    shift: TabShift,
    k: int(k)
):<> TabScroll = let
    val @(f, s) = clamp_over(avail, count, first, shift)
    val @(vq, vr) = visible_of(avail)
    (* k + 1, counted down from the count *)
    val m = count - (count - k - 1)
in
    if scroll_before(k, 0, f, s) then
        @{first = k, shift = 0}
    else if vq >= m then
        @{first = f, shift = s}
    else let
        val @(lf, ls) = offset_before(m, vq, vr)
    in
        if scroll_before(f, s, lf, ls) then
            @{first = lf, shift = ls}
        else
            @{first = f, shift = s}
    end
end

implement tab_scroll_follow(st, sc, k) = let
    val avail = st.avail
    val count = st.count
in
    if overflows(avail, count) then (
        if k >= 0 then (
            if k < count then
                follow_over(avail, count, sc.first, sc.shift, k)
            else let
                val @(f, s) = clamp_over(avail, count, sc.first, sc.shift)
            in
                @{first = f, shift = s}
            end
        ) else let
            val @(f, s) = clamp_over(avail, count, sc.first, sc.shift)
        in
            @{first = f, shift = s}
        end
    ) else
        tab_scroll_none()
end

(* One tab width on: the next first tab, the offset still at most the largest. *)
fn step_forward{a,n:nat | 2 * TAB_ARROW_W <= a; a <= TAB_AVAIL_MAX; a < 88 * n}(
    avail: int(a),
    count: int(n),
    first: intGte(0),
    shift: TabShift
):<> TabScroll = let
    val @(f, s) = clamp_over(avail, count, first, shift)
    val @(mf, ms) = scroll_max(avail, count)
in
    if f < mf then let
        (* f + 1, counted down from the count *)
        val g = count - (count - f - 1)
    in
        if scroll_before(mf, ms, g, s) then
            @{first = mf, shift = ms}
        else
            @{first = g, shift = s}
    end else
        @{first = mf, shift = ms}
end

fn step_back(first: intGte(0), shift: TabShift):<> TabScroll =
    if first > 0 then
        @{first = first - 1, shift = shift}
    else
        tab_scroll_none()

implement tab_scroll_step(st, sc, dir) = let
    val avail = st.avail
    val count = st.count
in
    if overflows(avail, count) then (
        case+ dir of
        | TabStepForward() => step_forward(avail, count, sc.first, sc.shift)
        | TabStepBack() => let
                val @(f, s) = clamp_over(avail, count, sc.first, sc.shift)
            in
                step_back(f, s)
            end
    ) else
        tab_scroll_none()
end

implement tab_scroll_can(st, sc, dir) = let
    val now = tab_scroll_clamp(st, sc)
    val next = tab_scroll_step(st, sc, dir)
in
    next.first <> now.first orelse next.shift <> now.shift
end

implement tab_strip_part(st, x) = let
    val left = st.x
    val right = st.x + st.avail
in
    if x < left orelse x >= right then
        StripOutside
    else if not(tab_strip_overflows(st)) then
        StripTabs
    else if x < left + UI_TAB_ARROW_WIDTH then
        StripBack
    else if x >= right - UI_TAB_ARROW_WIDTH then
        StripForward
    else
        StripTabs
end

implement tab_strip_run(st, sc) = let
    val avail = st.avail
    val count = st.count
in
    if overflows(avail, count) then let
        val @(f, s) = clamp_over(avail, count, sc.first, sc.shift)
    in
        @{
            skip = f,
            left = st.x + UI_TAB_ARROW_WIDTH,
            shift = s,
            right = st.x + avail - UI_TAB_ARROW_WIDTH,
            w = UI_TAB_MIN_WIDTH
        }
    end else
        @{skip = 0, left = st.x, shift = 0, right = st.x + avail, w = tab_box_w(avail, count)}
end

fn hit_in{x,d,w:nat | x <= PX_MAX; TAB_W_MIN <= w; w <= TAB_W_MAX}(
    x: int(x),
    d: int(d),
    w: int(w)
):<> TabHit = let
    prval () = quotient_le{d,w}()
    val into = d % w
in
    @{at = d / w, x = x - into, close = into >= w - 24}
end

(* x in the view: d pixels from the first walked tab's left edge, so tab d / w of the walk;
   x is d mod w pixels into it. The close button is a tab's last 24 pixels. *)
implement tab_run_hit(run, x) = let
    val left = run.left
in
    if x < left then
        @{at = ~1, x = 0, close = false}
    else if x >= run.right then
        @{at = ~1, x = 0, close = false}
    else
        hit_in(x, x - left + run.shift, run.w)
end

implement tab_strip_settle(st, m, tab) = let
    val moved = tab <> m.tab orelse st.count <> m.count orelse st.avail <> m.avail
    val sc =
        if moved then
            tab_scroll_follow(st, m.scroll, tab)
        else
            tab_scroll_clamp(st, m.scroll)
in
    @{scroll = sc, tab = tab, count = st.count, avail = st.avail}
end
