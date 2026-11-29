#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/search/ui_search.sats"

macdef SEARCH_PADDING_PIXELS = 8
macdef SEARCH_GAP_PIXELS = 6
macdef SEARCH_HEADER_INSET_PIXELS = 4
macdef SEARCH_BUTTON_LABEL_EMS = 6
macdef NANOSECONDS_PER_MILLISECOND = 1000000L

implement search_geometry_ex(lh0, topbar_h, width, height) = let
    val lh = imax(1, lh0)
    val top = iadd(topbar_h, SEARCH_HEADER_INSET_PIXELS)
    val ctrl_row = iadd(lh, SEARCH_PADDING_PIXELS)
    val res_row = iadd(imul(lh, 3), 12)
    val available = imax(1, isub(width, imul(2, SEARCH_PADDING_PIXELS)))
    val stacked = ilt(available, imul(lh, SEARCH_BUTTON_LABEL_EMS))
    val bw =
        if stacked then
            available
        else
            idiv(isub(available, SEARCH_PADDING_PIXELS), 2)
    val second_x =
        if stacked then
            SEARCH_PADDING_PIXELS
        else
            iadd(imul(2, SEARCH_PADDING_PIXELS), bw)
    val second_y =
        if stacked then
            iadd(top, iadd(ctrl_row, SEARCH_GAP_PIXELS))
        else
            top
    val query = iadd(second_y, iadd(ctrl_row, SEARCH_GAP_PIXELS))
    val status = iadd(query, iadd(ctrl_row, SEARCH_GAP_PIXELS))
    val results = iadd(status, iadd(lh, SEARCH_GAP_PIXELS))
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
        rows = idiv(imax(0, isub(height, results)), res_row)
    }
end

implement search_geometry(lh0, width, height) =
    search_geometry_ex(lh0, UI_TOPBAR_HEIGHT, width, height)

fun inside(x: int, y: int, left: int, top: int, width: int, height: int): bool =
    ige(x, left)
        andalso ilt(x, iadd(left, width))
        andalso ige(y, top)
        andalso ilt(y, iadd(top, height))

implement search_scope_hit(g, x, y) =
    if inside(x, y, SEARCH_PADDING_PIXELS, g.buttonTop, g.buttonWidth, g.buttonHeight) then
        SEARCH_SCOPE_VAULT
    else if inside(x, y, g.secondX, g.secondY, g.buttonWidth, g.buttonHeight) then
        SEARCH_SCOPE_DOCUMENT
    else
        ~1

(* Above the results is no row. A scroll below 0 or a row height below 1 cannot name a row: they are
   rejected visibly, never turned into some row. *)
implement search_visible_hit(g, y, scroll) = let
    val sc = airlock_int(scroll)
    val rh = airlock_int(g.rowHeight)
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
    end else if rh <= 0 then let
        val () = println!(
            "event=search_visible_hit status=rejected reason=row_height_not_positive height=",
            g.rowHeight
        )
    in
        ~1
    end else let
        val row = airlock_int(idiv(dy, rh))
    in
        if row < 0 then let
            val () =
                println!("event=search_visible_hit status=rejected reason=negative_row row=", row)
        in
            ~1
        end else if ige(row, g.rows) then
            ~1
        else
            sc + row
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
