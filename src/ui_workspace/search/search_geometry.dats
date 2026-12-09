#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/pixel.sats"
#include "foundation/quotient.hats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/search/ui_search.sats"

macdef SEARCH_PADDING_PIXELS = 8
macdef SEARCH_GAP_PIXELS = 6
macdef SEARCH_HEADER_INSET_PIXELS = 4
macdef SEARCH_BUTTON_LABEL_EMS = 6
macdef NANOSECONDS_PER_MILLISECOND = 1000000L

(* Half the room beside the buttons, truncated toward 0 as C divides: ~1 when the room is ~2. *)
fun half_room{d:int | ~2 <= d; d <= PX_MAX}(d: int(d)): SearchButtonW =
    if d >= 0 then
        arith_ndiv(d, 2)
    else
        arith_sub(0, arith_ndiv(arith_sub(0, d), 2))

(* The scope buttons side by side, or stacked when the panel is narrower than their labels (six
   line heights): their width, the left and the top of the second button. Side by side the room is
   at least 6, so a half of it is at least ~1. *)
fun scope_buttons
    {a,l,t,g:int |
        1 <= a;
        a <= PX_MAX;
        1 <= l;
        l <= PX_SUM_MAX;
        0 <= t;
        t <= PX_MAX + 18;
        0 <= g;
        g <= PX_SUM_MAX + 14
    }
(
    available: int(a),
    line: int(l),
    top: int(t),
    ctrl_gap: int(g)
): [y:nat | y <= t + g] @(SearchButtonW, SearchPx, int(y)) =
    if available < arith_mul(line, SEARCH_BUTTON_LABEL_EMS) then
        @(available, SEARCH_PADDING_PIXELS, arith_add(top, ctrl_gap))
    else let
        val bw = half_room(arith_sub(available, SEARCH_PADDING_PIXELS))
    in
        @(bw, arith_add(arith_mul(2, SEARCH_PADDING_PIXELS), bw), top)
    end

implement search_geometry_ex(lh0, topbar_h, width, height) = let
    val lh = max(1, lh0)
    val top = arith_add(topbar_h, SEARCH_HEADER_INSET_PIXELS)
    val ctrl_row = arith_add(lh, SEARCH_PADDING_PIXELS)
    val res_row = arith_add(arith_mul(lh, 3), 12)
    val available = max(1, arith_sub(width, arith_mul(2, SEARCH_PADDING_PIXELS)))
    val ctrl_gap = arith_add(ctrl_row, SEARCH_GAP_PIXELS)
    val @(bw, second_x, second_y) = scope_buttons(available, lh, top, ctrl_gap)
    val query = arith_add(second_y, ctrl_gap)
    val status = arith_add(query, ctrl_gap)
    val results = arith_add(status, arith_add(lh, SEARCH_GAP_PIXELS))
in
    @{
        buttonTop = top,
        buttonHeight = ctrl_row,
        buttonWidth = bw,
        secondX = second_x,
        secondY = second_y,
        queryTop = query,
        queryHeight = ctrl_row,
        statusTop = status,
        resultsTop = results,
        rowHeight = res_row,
        (* clamp: no result rows fit when the panel is shorter than the results top *)
        rows = quotient(max(0, arith_sub(height, results)), res_row)
    }
end

implement search_geometry(lh0, width, height) =
    search_geometry_ex(lh0, UI_TOPBAR_HEIGHT, width, height)

fun inside(
    x: int,
    y: int,
    left: SearchPx,
    top: SearchPx,
    width: SearchButtonW,
    height: SearchPx
): bool =
    ige(x, left)
        andalso ilt(x, arith_add(left, width))
        andalso ige(y, top)
        andalso ilt(y, arith_add(top, height))

implement search_scope_hit(g, x, y) =
    if inside(x, y, SEARCH_PADDING_PIXELS, g.buttonTop, g.buttonWidth, g.buttonHeight) then
        SEARCH_SCOPE_VAULT
    else if inside(x, y, g.secondX, g.secondY, g.buttonWidth, g.buttonHeight) then
        SEARCH_SCOPE_DOCUMENT
    else
        ~1

(* Above the results is no row. A scroll below 0 cannot name a row: it is rejected visibly, never
   turned into some row. The row height is at least 15 (SearchRowH), so a row below the results top
   is natural. *)
implement search_visible_hit(g, y, scroll) = let
    val sc = airlock_int(scroll)
    val dy = airlock_int(isub(y, g.resultsTop))
in
    if dy < 0 then
        ~1
    else if sc < 0 then let
        val () = println!(
            "event=search_visible_hit status=rejected reason=negative_scroll scroll=",
            scroll
        )
    in
        ~1
    end else let
        val row = quotient(dy, g.rowHeight)
    in
        if row >= g.rows then ~1 else sc + row
    end
end

implement search_flash_wait(now, deadline) =
    if deadline <= 0L then
        ~1
    else if now >= deadline then
        0
    else let
        val ms = airlock_int(g0int2int_lint_int((min(deadline - now, SEARCH_FLASH_DURATION_NS)
            + NANOSECONDS_PER_MILLISECOND
            - 1L)
            / NANOSECONDS_PER_MILLISECOND))
    in
        if ms >= 0 then
            ms
        else let
            val () =
                println!("event=search_flash_wait status=rejected reason=negative_wait value=", ms)
        in
            0
        end
    end
