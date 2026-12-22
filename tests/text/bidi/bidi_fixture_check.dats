#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/source/text_source.sats"
staload "data_text/bidi/bidi_line.sats"
staload "text/bidi/bidi_fixture.sats"
#include "text/bidi/bidi_probe.hats"
#include "support/test_text_scan.hats"

fun levels{w:nat}{n:nat} .<n>. (
    n: int(n),
    source: !Buf,
    p: int,
    finish: int,
    work: !BidiWorkOf(w),
    i: int,
    errors: Nat
): Nat =
    if ige(test_text_skip_space(source, p, finish), finish) then
        errors + test_miss(ieq(i, bidi_count(work)))
    else if n = 0 then
        errors + 1
    else let
        var next: int = test_text_skip_space(source, p, finish)
        val removed = test_text_token_is(source, next, (next + 1), "x")
        val expected =
            if removed then let
                val () = next := (next + 1)
            in
                ~1
            end else
                bidi_fixture_decimal(source, next, finish)
        val error = test_miss(removed orelse ieq(expected, probe_level(work, i)))
    in
        levels(n - 1, source, next, finish, work, (i + 1), errors + error)
    end

fun levels_checked{w:nat}(
    count: int,
    source: !Buf,
    start: int,
    finish: int,
    work: !BidiWorkOf(w)
): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then
        levels(n, source, start, finish, work, 0, 0)
    else
        1
end

implement bidi_fixture_check_levels(source, start, finish, work) =
    levels_checked(((finish - start) + 1), source, start, finish, work)

fun indices{n:nat} .<n>. (
    n: int(n),
    source: !Buf,
    p: int,
    finish: int,
    order: !BidiOrder,
    i: int,
    errors: Nat
): Nat =
    if ige(test_text_skip_space(source, p, finish), finish) then
        errors + test_miss(ieq(i, bidi_order_count(order)))
    else if n = 0 then
        errors + 1
    else let
        var next: int = p
        val expected = bidi_fixture_decimal(source, next, finish)
        val error =
            test_miss(ilt(i, bidi_order_count(order)) andalso ieq(expected, probe_order(order, i)))
    in
        indices(n - 1, source, next, finish, order, (i + 1), errors + error)
    end

fun indices_checked(count: int, source: !Buf, start: int, finish: int, order: !BidiOrder): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then
        indices(n, source, start, finish, order, 0, 0)
    else
        1
end

implement bidi_fixture_check_order(source, start, finish, order) =
    indices_checked(((finish - start) + 1), source, start, finish, order)
