#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/source/text_source.sats"
staload "data_text/source/text_fields.sats"
staload "text/utf8/scalar_fixture.sats"
#include "support/test_text_scan.hats"
#include "./../../support/test_scalar_text.hats"

fun scalar_fixture_exhausted(): int = anth_die_int()

fun scalar_fixture_exhausted_at{k:nat}(count: int(k)): int(k) = let
    val code = anth_die_int()
in
    seen_int(airlock_int(code)) (* anth_die_int aborts; the code is only here to type the branch *);
    count
end

fun cps{c,n,k:nat | 4 * (n + k) <= c} .<n>. (
    n: int(n),
    source: !Buf,
    p: int,
    finish: int,
    values: !BufN(c),
    count: int(k)
): [r:nat | r <= n + k] int(r) =
    if ige(test_text_skip_space(source, p, finish), finish) then
        count
    else if n = 0 then
        scalar_fixture_exhausted_at(count)
    else let
        val start = test_text_skip_space(source, p, finish)
        var position: int = start
        val cp = test_text_hex(source, position, finish)
        val () =
            if ile(position, start) then let
                val stop = scalar_fixture_exhausted()
            in
                ()
            end else
                ()
        val () = bufn_set32(values, count, airlock_int(cp))
    in
        cps(n - 1, source, position, finish, values, count + 1)
    end

implement scalar_fixture_parse(source, start, finish) = let
    val capacity = ((finish - start) + 1)
    val [m:int] cap = airlock_pos(max(capacity, 1))
    val values = bufn_make(4 * cap)
    val starts = bufn_make(4 * cap)
    val ends = bufn_make(4 * cap)
    val count = cps(cap, source, start, finish, values, 0)
in
    scalar_text_of(values, starts, ends, count, 0)
end

implement scalar_fixture_column(source, start, finish, column) = let
    val first = test_text_field(source, start, finish, column)
    val last = test_text_find_byte(source, first, finish, 59)
in
    scalar_fixture_parse(source, first, last)
end

fun differences{a,e,n,i,m:nat | i + n <= a; i + n <= e} .<n>. (
    n: int(n),
    actual: !ScalarTextOf(a),
    expected: !ScalarTextOf(e),
    i: int(i),
    errors: int(m)
): [r:nat] int(r) =
    if n = 0 then
        errors
    else let
        val same = ieq(scalar_value_at(actual, i), scalar_value_at(expected, i))
        val miss = test_miss(same)
    in
        differences(n - 1, actual, expected, i + 1, errors + miss)
    end

implement scalar_fixture_differences(actual, expected) = let
    val a = scalar_count(actual)
    val e = scalar_count(expected)
in
    if a = e then
        differences(a, actual, expected, 0, 0)
    else
        1
end
