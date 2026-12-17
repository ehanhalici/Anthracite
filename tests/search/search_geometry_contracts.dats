#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "foundation/pixel.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/search/ui_search.sats"

fun geometry(lh: PxSumNat, width: PxPos, height: PxNat): int = let
    val g = search_geometry(lh, width, height)
    val controls =
        ige(g.queryTop, iadd(g.buttonTop, g.buttonHeight))
            andalso ige(g.statusTop, iadd(g.queryTop, g.queryHeight))
            andalso ige(g.resultsTop, iadd(g.statusTop, lh))
    val first = ieq(search_scope_hit(g, 8, g.buttonTop), SEARCH_SCOPE_VAULT)
    val second = ieq(search_scope_hit(g, g.secondX, g.buttonTop), SEARCH_SCOPE_DOCUMENT)
    (* the halves meet: no column of the bar is dead, and the bar ends before the panel's edge *)
    val meet = ieq(search_scope_hit(g, isub(g.secondX, 1), g.buttonTop), SEARCH_SCOPE_VAULT)
    val last = ieq(search_scope_hit(g, isub(width, 9), g.buttonTop), SEARCH_SCOPE_DOCUMENT)
    val past = ieq(search_scope_hit(g, isub(width, 8), g.buttonTop), ~1)
    val halves = ile(iabs(isub(isub(g.secondX, 8), isub(g.buttonsEnd, g.secondX))), 1)
    val bar = meet andalso last andalso past andalso halves
    val gap = ieq(search_scope_hit(g, 8, isub(g.queryTop, 1)), ~1)
    val outside = ieq(search_visible_hit(g, arith_sub(g.resultsTop, 1), 5), ~1)
    val after = ieq(
        search_visible_hit(g, airlock_int(iadd(g.resultsTop, imul(g.rows, g.rowHeight))), 5),
        ~1
    )
    val hit =
        if igt(g.rows, 0) then
            ieq(search_visible_hit(g, g.resultsTop, 5), 5)
        else
            true
in
    if controls
        andalso bar
        andalso first
        andalso second
        andalso gap
        andalso outside
        andalso after
        andalso hit
    then
        0
    else
        1
end

(* The line heights 12..61: lh + left stays 61. *)
fun sizes{n:nat | n <= 49} .<n>. (left: int(n), lh: int(61 - n), acc: int): int =
    if left = 0 then
        acc
    else
        sizes(
            left - 1,
            arith_add(lh, 1),
            iadd(
                acc,
                geometry(lh, 160, 0)
                    + geometry(lh, 160, 800)
                    + geometry(lh, 280, 480)
                    + geometry(lh, 800, 800)
            )
        )

(* A query of several rows: the box grows by whole rows and moves the rest down by as much, up to
   five rows and never over the last result row that fits. *)
fun grown(lh: PxSumNat, height: PxNat, asked: Nat, shown: int): bool = let
    val one = search_geometry_ex(lh, UI_TOPBAR_HEIGHT, 280, height, 1)
    val g = search_geometry_ex(lh, UI_TOPBAR_HEIGHT, 280, height, asked)
    val more = imul(isub(shown, 1), lh)
in
    ieq(g.queryRows, shown)
        andalso ieq(g.queryTop, one.queryTop)
        andalso ieq(g.queryHeight, iadd(one.queryHeight, more))
        andalso ieq(g.statusTop, iadd(one.statusTop, more))
        andalso ieq(g.resultsTop, iadd(one.resultsTop, more))
end

fun growth_cases(): int = let
    val rows =
        grown(20, 800, 0, 1)
            andalso grown(20, 800, 1, 1)
            andalso grown(20, 800, 3, 3)
            andalso grown(20, 800, 5, 5)
            andalso grown(20, 800, 900, 5)
    val one = search_geometry_ex(20, UI_TOPBAR_HEIGHT, 280, 800, 1)
    (* room for the first result row and 45 pixels: two rows more, not three *)
    val fits = airlock_int(iadd(iadd(one.resultsTop, one.rowHeight), 45))
    val short =
        if fits >= 0 then (
            if fits <= 800 then
                grown(20, fits, 5, 3)
            else
                false
        ) else
            false
    val none = grown(20, 60, 5, 1)
in
    if rows andalso short andalso none then 0 else 1
end

fun timeout_cases(): int = let
    val idle = ieq(search_flash_wait(0LL, 0LL), ~1)
    val initial = ieq(search_flash_wait(7LL, 7LL + SEARCH_FLASH_DURATION_NS), 1000)
    val rounded = ieq(search_flash_wait(1000000LL, 1000001LL), 1)
    val exact = ieq(search_flash_wait(1000001LL, 1000001LL), 0)
    val expired = ieq(search_flash_wait(1000002LL, 1000001LL), 0)
    (* a negative scroll names no row: rejected visibly (one log line), not turned into a row *)
    val g = search_geometry(12, 160, 800)
    val scroll_rejected = ieq(search_visible_hit(g, g.resultsTop, ~1), ~1)
in
    if idle andalso initial andalso rounded andalso exact andalso expired andalso scroll_rejected
    then
        0
    else
        1
end

implement main0() =
    if igt(iadd(iadd(sizes(49, 12, 0), growth_cases()), timeout_cases()), 0) then
        exit(1)
    else
        ()
