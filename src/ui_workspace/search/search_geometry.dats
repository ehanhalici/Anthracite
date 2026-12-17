#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
#include "foundation/quotient.hats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/search/ui_search.sats"

macdef SEARCH_PADDING_PIXELS = 8
macdef SEARCH_GAP_PIXELS = 6
macdef SEARCH_HEADER_INSET_PIXELS = 4
macdef SEARCH_BUTTON_LABEL_EMS = 6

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

(* How many more rows, up to left, fit the room, and their height; rows and height are those
   counted so far. *)
fun more_rows{n,k:nat | n + k <= 4}{r,h:nat | r + h <= PX_MAX}{l:pos | l <= PX_SUM_MAX} .<n>. (
    left: int(n),
    room: int(r),
    line: int(l),
    rows: int(k),
    height: int(h)
): @(natLte(4), PxNat) =
    if left = 0 then
        @(rows, height)
    else if room < line then
        @(rows, height)
    else
        more_rows(
            arith_sub(left, 1),
            arith_sub(room, line),
            line,
            arith_add(rows, 1),
            arith_add(height, line)
        )

(* The rows asked for beyond the first one. *)
fun rows_asked(rows: Nat): natLte(4) = arith_sub(max(1, min(rows, QUERY_ROWS_MAX)), 1)

implement search_geometry_ex(lh0, topbar_h, width, height, query_rows) = let
    val lh = max(1, lh0)
    val top = arith_add(topbar_h, SEARCH_HEADER_INSET_PIXELS)
    val ctrl_row = arith_add(lh, SEARCH_PADDING_PIXELS)
    val res_row = arith_add(arith_mul(lh, 3), 12)
    val available = max(1, arith_sub(width, arith_mul(2, SEARCH_PADDING_PIXELS)))
    val ctrl_gap = arith_add(ctrl_row, SEARCH_GAP_PIXELS)
    val @(bw, second_x, second_y) = scope_buttons(available, lh, top, ctrl_gap)
    val query = arith_add(second_y, ctrl_gap)
    val below = arith_add(ctrl_gap, arith_add(lh, SEARCH_GAP_PIXELS))
    (* clamp: a panel too short for a result row has no room for the box to grow *)
    val room = max(0, arith_sub(arith_sub(height, arith_add(query, below)), res_row))
    val @(more, grown) = more_rows(rows_asked(query_rows), room, lh, 0, 0)
    val status = arith_add(arith_add(query, ctrl_gap), grown)
    val results = arith_add(arith_add(query, below), grown)
in
    @{
        buttonTop = top,
        buttonHeight = ctrl_row,
        buttonWidth = bw,
        secondX = second_x,
        secondY = second_y,
        queryTop = query,
        queryHeight = arith_add(ctrl_row, grown),
        queryRows = arith_add(more, 1),
        queryLine = lh,
        statusTop = status,
        resultsTop = results,
        rowHeight = res_row,
        (* clamp: no result rows fit when the panel is shorter than the results top *)
        rows = quotient(max(0, arith_sub(height, results)), res_row)
    }
end

implement search_geometry(lh0, width, height) =
    search_geometry_ex(lh0, UI_TOPBAR_HEIGHT, width, height, 1)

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

fun scroll_rejected(reason: string, scroll: int): int(~1) = let
    val () =
        println!("event=search_visible_hit status=rejected reason=", reason, " scroll=", scroll)
in
    ~1
end

(* Above the results is no row. A scroll below 0 or above SZ_MAX cannot name a row: it is rejected
   visibly, never turned into some row. This is the one gate of the scroll, which the scroll bar
   hands over as a plain int. The row height is at least 15 (SearchRowH), and a row below the
   results top is natural. *)
implement search_visible_hit(g, y, scroll) = let
    val top = g.resultsTop
in
    if y < top then
        ~1
    else let
        val sc = airlock_int(scroll)
        val row = quotient(y - top, g.rowHeight)
        val rows = g.rows
    in
        if sc < 0 then
            scroll_rejected("negative_scroll", scroll)
        else if sc > SZ_MAX_VALUE then
            scroll_rejected("scroll_above_limit", scroll)
        else if row < rows then
            sc + row
        else
            ~1
    end
end

implement search_row_top(g, y) = let
    val top = g.resultsTop
in
    if y <= top then
        top
    else
        top + step_start(y - top, g.rowHeight)
end

(* The whole milliseconds that cover n nanoseconds, n at most a second. *)
fun ms_covering{n:nat | n <= 1000000000}(n: llint(n)): [m:nat | m <= 1000] int(m) = let
    prval [q:int,r:int] pdm = divmod_istot{n + 999999,1000000}()
    prval () = divmod_mul_elim(pdm)
in
    int_of_llint(llint_ndiv(llint_add(n, 999999LL), 1000000LL))
end

(* A flash lasts SEARCH_FLASH_DURATION_NS, so a deadline further away than that waits as long as a
   whole flash. The far case is tested first, against the deadline: the difference taken after it
   is below a flash and fits. The subtraction of the test stays checked: the type of a Deadline
   does not say that a lint is 64 bits. *)
implement search_flash_wait(now, deadline) =
    if deadline <= 0L then
        ~1
    else if now >= deadline then
        0
    else if now <= deadline - SEARCH_FLASH_DURATION_NS then
        1000
    else
        ms_covering(llint_sub(g1int2int_lint_llint(deadline), g1int2int_lint_llint(now)))
