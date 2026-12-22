staload "foundation/pixel.sats"

(* The tab strip of one pane: where its tabs stand and how far it is scrolled.

   A tab is as wide as the strip shared out among its tabs, at most TAB_W_MAX and at least
   TAB_W_MIN. When the tabs at TAB_W_MIN do not fit, the strip overflows: an arrow button
   TAB_ARROW_W wide stands at each end, the tabs between them keep TAB_W_MIN and the strip
   scrolls. Its offset is held as the first tab shown and the pixels of it scrolled past
   (TabScroll): offset = first * TAB_W_MIN + shift. The tab count has no static bound, so the
   offset is never multiplied out; every step on it is a subtraction of naturals, proven
   without a bound on the count. The offset stays in [0, count * TAB_W_MIN - visible width].

   The widths are those of UI_TAB_FIXED_WIDTH, UI_TAB_MIN_WIDTH and UI_TAB_ARROW_WIDTH
   (ui_common.sats). *)

(* A pane of the editor: 0 the left (or only) one, 1 the right one. *)
typedef PaneIx = natLte(1)

(* The pane whose tabs a strip shows, or ~1 for a strip of every tab. *)
typedef PaneFilter = [p:int | ~1 <= p; p <= 1] int(p)

stadef TAB_W_MIN = 88
stadef TAB_W_MAX = 200
stadef TAB_ARROW_W = 20
(* The strip starts right of the sidebar or right of the split divider (mid + 4, where mid is a
   pane's left edge plus its width, two screen coordinates). *)
stadef TAB_STRIP_X_MAX = 2 * PX_MAX + 4
stadef TAB_AVAIL_MAX = 2 * PX_MAX
(* Its right edge: its start plus its width. *)
stadef TAB_RIGHT_MAX = 4 * PX_MAX + 4

typedef TabBoxW = [w:int | TAB_W_MIN <= w; w <= TAB_W_MAX] int(w)
typedef TabShift = [s:nat | s < TAB_W_MIN] int(s)
(* The strip's width: room for the two arrows at least (the callers keep 40 or 60). *)
typedef TabAvail = [a:int | 2 * TAB_ARROW_W <= a; a <= TAB_AVAIL_MAX] int(a)
typedef TabStripX = [x:nat | x <= TAB_STRIP_X_MAX] int(x)
typedef TabLeft = [x:nat | x <= TAB_STRIP_X_MAX + TAB_ARROW_W] int(x)
typedef TabRight = [x:nat | x <= TAB_RIGHT_MAX] int(x)

(* One pane's strip: its left edge, its width and the number of its tabs. *)
typedef TabStrip = @{
    x = TabStripX,
    avail = TabAvail,
    count = intGte(0)
}

(* The scroll offset: the first tab shown and the pixels of it scrolled past. *)
typedef TabScroll = @{
    first = intGte(0),
    shift = TabShift
}

(* What a walk of the strip needs: the pane tabs to skip (they are left of the view), the view
   [left, right) the tabs are drawn in, the pixels of the first walked tab left of the view and
   the tab width. The first walked tab starts at left - shift. *)
typedef TabRun = @{
    skip = intGte(0),
    left = TabLeft,
    shift = TabShift,
    right = TabRight,
    w = TabBoxW
}

(* A point of the view: at, the walked tab under it counted from the first walked one (~1 when
   the point is outside the view); x, that tab's left edge; close, whether the point is on the
   tab's close button (its last 24 pixels). *)
typedef TabHit = @{
    at = [k:int | ~1 <= k] int(k),
    x = PxSum,
    close = bool
}

(* Where a point of the top bar falls: left of / right of the strip, on its back or forward
   arrow (only while it overflows), or on its tabs. *)
datatype TabStripPart =
    | StripOutside
    | StripBack
    | StripForward
    | StripTabs

datatype TabStep =
    | TabStepBack
    | TabStepForward

(* The scroll of a strip with the memory of what it last brought into view: the shown tab's
   place among the strip's tabs, their count and the strip's width. While none of them changes
   the scroll is the user's (the wheel, the arrows); when one does, the shown tab is brought
   into view again (a tab activated, opened or closed, a resize). *)
typedef TabStripMemo = @{
    scroll = TabScroll,
    tab = [k:int | ~1 <= k] int(k),
    count = intGte(0),
    avail = [a:nat | a <= TAB_AVAIL_MAX] int(a)
}

fun tab_scroll_none():<> TabScroll
fun tab_strip_memo_none():<> TabStripMemo
(* The width of each tab of a strip avail wide holding count tabs. *)
fun tab_box_w(avail: TabAvail, count: intGte(0)):<> TabBoxW
(* Whether count tabs at TAB_W_MIN are wider than the strip. *)
fun tab_strip_overflows(st: TabStrip):<> bool
(* The scroll put back in its range [0, count * TAB_W_MIN - visible]; none when the strip fits. *)
fun tab_scroll_clamp(st: TabStrip, sc: TabScroll):<> TabScroll
(* The smallest change of the scroll that shows the whole tab at place k of the strip. *)
fun tab_scroll_follow(st: TabStrip, sc: TabScroll, k: [k:int | k >= ~1] int(k)):<> TabScroll
(* One tab width back or forward (a wheel notch, an arrow), within the range. *)
fun tab_scroll_step(st: TabStrip, sc: TabScroll, dir: TabStep):<> TabScroll
(* Whether a step that way moves the scroll (the arrow is live). *)
fun tab_scroll_can(st: TabStrip, sc: TabScroll, dir: TabStep):<> bool
fun tab_strip_part(st: TabStrip, x: Px):<> TabStripPart
fun tab_strip_run(st: TabStrip, sc: TabScroll):<> TabRun
fun tab_run_hit(run: TabRun, x: Px):<> TabHit
(* The memo after a frame or an event: tab is the shown tab's place in the strip (~1 none). *)
fun tab_strip_settle(st: TabStrip, m: TabStripMemo, tab: [k:int | k >= ~1] int(k)):<> TabStripMemo
