#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
staload "data_text/utf8/utf8.sats"
staload "text/line_break/line_fixture.sats"
#include "support/test_text_scan.hats"
#include "./../../support/test_scalar_text.hats"

fun fixture_exhausted(): int = anth_die_int()

fun fixture_exhausted_at{k:nat}(count: int(k)): int(k) = let
    val code = anth_die_int()
in
    seen_int(airlock_int(code)) (* anth_die_int aborts; the code is only here to type the branch *);
    count
end

fun mark{e,k:nat | k < e}(source: !Buf, p: int, expected: !BufN(e), index: int(k)): void = let
    val breaks = test_text_token_is(source, p, p + 2, "÷")
in
    if not(breaks orelse test_text_token_is(source, p, p + 2, "×")) then let
        val code = fixture_exhausted()
    in
        seen_int(airlock_int(code)) (* the call aborts; the code only types the branch *)
    end else
        bufn_set(expected, index, if breaks then 1 else 0)
end

fun parse
    {a,b,c,e,fuel,k:nat |
        4 * (fuel + k) <= a;
        4 * (fuel + k) <= b;
        4 * (fuel + k) <= c;
        fuel + k <= e
    }
    .<fuel>.
(
    fuel: int(fuel),
    source: !Buf,
    pos: int,
    en: int,
    cps: !BufN(a),
    starts: !BufN(b),
    ends: !BufN(c),
    expected: !BufN(e),
    count: int(k)
): [r:nat | r <= fuel + k] int(r) =
    if fuel = 0 then
        fixture_exhausted_at(count)
    else let
        val p = test_text_skip_space(source, pos, en)
        val () = mark(source, p, expected, count)
        var next: int = test_text_skip_space(source, p + 2, en)
        val token_start = next
    in
        if ige(next, en) orelse test_text_token_is(source, next, next + 1, "#") then
            count
        else let
            val cp = test_text_hex(source, next, en)
            val () = bufn_set32(cps, count, airlock_int(cp))
            val () = bufn_set32(starts, count, airlock_int(token_start))
            val () = bufn_set32(ends, count, airlock_int(next))
        in
            parse(fuel - 1, source, next, en, cps, starts, ends, expected, count + 1)
        end
    end

implement line_fixture_parse(source, start, en) = let
    val capacity = ((en - start) + 1)
    val [m:int] cap = airlock_pos(max(capacity, 1))
    val cps = bufn_make(4 * cap)
    val starts = bufn_make(4 * cap)
    val ends = bufn_make(4 * cap)
    val expected = bufn_make(cap)
    val count = parse(cap, source, start, en, cps, starts, ends, expected, 0)
in
    LineFixture(scalar_text_of(cps, starts, ends, count, 0), buf_index_close(expected))
end
