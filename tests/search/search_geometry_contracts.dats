#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "foundation/pixel.sats"
staload "ui_workspace/search/ui_search.sats"

fun geometry(lh: PxSumNat, width: PxPos, height: PxNat): int = let
    val g = search_geometry(lh, width, height)
    val controls =
        ige(g.queryTop, iadd(g.secondY, g.buttonHeight))
            andalso ige(g.statusTop, iadd(g.queryTop, g.queryHeight))
            andalso ige(g.resultsTop, iadd(g.statusTop, lh))
    val first = ieq(search_scope_hit(g, 8, g.buttonTop), SEARCH_SCOPE_VAULT)
    val second = ieq(search_scope_hit(g, g.secondX, g.secondY), SEARCH_SCOPE_DOCUMENT)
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
    if controls andalso first andalso second andalso gap andalso outside andalso after andalso hit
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

fun timeout_cases(): int = let
    val idle = ieq(search_flash_wait(0L, 0L), ~1)
    val initial = ieq(search_flash_wait(7L, 7L + SEARCH_FLASH_DURATION_NS), 1000)
    val rounded = ieq(search_flash_wait(1000000L, 1000001L), 1)
    val exact = ieq(search_flash_wait(1000001L, 1000001L), 0)
    val expired = ieq(search_flash_wait(1000002L, 1000001L), 0)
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
    if igt(iadd(sizes(49, 12, 0), timeout_cases()), 0) then
        exit(1)
    else
        ()
