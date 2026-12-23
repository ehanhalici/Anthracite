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
#include "support/test_text_scan.hats"
#include "./../../support/test_scalar_text.hats"

fun fixture_parse_exhausted(): int = anth_die_int()

fun fixture_parse_exhausted_at{k:nat}(count: int(k)): int(k) = let
    val code = anth_die_int()
in
    seen_int(airlock_int(code)) (* anth_die_int aborts; the code is only here to type the branch *);
    count
end

fun parse_cps{c,n,k:nat | 4 * (n + k) <= c} .<n>. (
    n: int(n),
    source: !Buf,
    p: int,
    en: int,
    output: !BufN(c),
    count: int(k)
): [r:nat | r <= n + k] int(r) =
    if ige(p, en) then
        count
    else if n = 0 then
        fixture_parse_exhausted_at(count)
    else let
        var next: int = test_text_skip_space(source, p, en)
    in
        if ige(next, en) then
            count
        else let
            val cp = test_text_hex(source, next, en)
            val () =
                if ilt(cp, 0) then let
                    val stop = fixture_parse_exhausted()
                in
                    ()
                end else
                    ()
            val () = bufn_set32(output, count, airlock_int(cp))
        in
            parse_cps(n - 1, source, test_text_skip_space(source, next, en), en, output, count + 1)
        end
    end

implement bidi_fixture_text(source, start, finish) = let
    val capacity = ((finish - start) + 1)
    val [m:int] cap = airlock_pos(max(capacity, 1))
    val cps = bufn_make(4 * cap)
    val starts = bufn_make(4 * cap)
    val ends = bufn_make(4 * cap)
    val count = parse_cps(cap, source, start, finish, cps, 0)
in
    scalar_text_of(cps, starts, ends, count, 0)
end

fun digits{n,v:nat} .<n>. (
    n: int(n),
    source: !Buf,
    p: &int >> _,
    finish: int,
    value: int(v)
): [r:nat] int(r) =
    if ige(p, finish) then
        value
    else if n = 0 then
        fixture_parse_exhausted_at(value)
    else let
        val byte = buf_peek(source, airlock_int(p))
    in
        if byte < 48 then
            value
        else if byte > 57 then
            value
        else let
            val () = p := (p + 1)
        in
            digits(n - 1, source, p, finish, value * 10 + (byte - 48))
        end
    end

fun digits_checked(count: int, source: !Buf, p: &int >> int, finish: int): [r:nat] int(r) = let
    val n = airlock_int(count)
in
    if n >= 0 then
        digits(n, source, p, finish, 0)
    else
        fixture_parse_exhausted_at(0)
end

implement bidi_fixture_decimal(source, position, finish) = let
    val () = position := test_text_skip_space(source, position, finish)
in
    digits_checked(((finish - position) + 1), source, position, finish)
end

implement bidi_fixture_fields(source, start, finish) = let
    val first = test_text_find_byte(source, start, finish, 59)
    val second = test_text_find_byte(source, (first + 1), finish, 59)
    val third = test_text_find_byte(source, (second + 1), finish, 59)
    val fourth = test_text_find_byte(source, (third + 1), finish, 59)
in
    @{direction = (first + 1), base = (second + 1), levels = (third + 1), order = (fourth + 1)}
end
