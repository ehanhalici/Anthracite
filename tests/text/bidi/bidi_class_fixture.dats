#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/source/text_source.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/property_symbols.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "text/bidi/bidi_fixture.sats"
staload "text/bidi/bidi_class_fixture.sats"
#include "data_text/private/buf_slot.hats"
#include "support/test_text_scan.hats"

fun class_fixture_exhausted(): int = anth_die_int()

(* The bidi class of the token [start, en) of a fixture line; ~1 for a range that is no token. *)
fn bidi_class_at(source: !Buf, start: int, en: int): int = let
    val [e:int] e0 = airlock_int(en)
    val [s:int] s0 = airlock_int(start)
in
    if s0 < 0 then
        ~1
    else if s0 <= e0 then
        property_symbol_of(BidiProperty(), source, s0, e0)
    else
        ~1
end

fun count_values{n:nat} .<n>. (n: int(n), source: !Buf, p: int, finish: int, count: int): int =
    if ige(test_text_skip_space(source, p, finish), finish) then
        count
    else if n = 0 then
        class_fixture_exhausted()
    else let
        val start = test_text_skip_space(source, p, finish)
        val en = test_text_find_byte(source, start, finish, 32)
    in
        count_values(n - 1, source, en, finish, iadd(count, 1))
    end

fun class_values{a,b,n,i:nat | i + n <= a; i + n <= b} .<n>. (
    n: int(n),
    source: !Buf,
    p: int,
    finish: int,
    original: !BufN(a),
    current: !BufN(b),
    count: int(i)
): void =
    if n = 0 then
        ()
    else let
        val start = test_text_skip_space(source, p, finish)
        val en = test_text_find_byte(source, start, finish, 32)
        val code = bidi_class_at(source, start, en)
        val () =
            if ilt(code, 0) then let
                val stop = class_fixture_exhausted()
            in
                ()
            end else
                ()
        val () = bufn_set(original, count, code)
        val () = bufn_set(current, count, code)
    in
        class_values(n - 1, source, en, finish, original, current, count + 1)
    end

implement bidi_class_fixture(source, start, finish) = let
    val capacity = iadd(isub(finish, start), 1)
    val fuel = airlock_int(capacity)
in
    if fuel >= 0 then let
        val [k:int] n = airlock_int(count_values(fuel, source, start, finish, 0))
    in
        if n >= 0 then let
            val [a:int] original = alloc(n)
            val original_capacity = bufn_capacity(original) (* its type states n <= SZ_MAX *)
            val [b:int] current = alloc(n)
            val [c:int] levels = alloc(n)
            val none: PosOf(k) = ~1
            val matching = mem_array_make_elt<PosOf(k)>(i2sz(n), none)
            val () = class_values(n, source, start, finish, original, current, 0)
            val values = alloc(4 * n)
            val starts = alloc(4 * n)
            val ends = alloc(4 * n)
            val text = scalar_text_of(values, starts, ends, n, 0)
            val work = BidiWork(original, current, levels, matching, n, 0)
        in
            BidiClassFixture(text, work)
        end else let
            val () = println!("event=test_fixture status=rejected reason=negative_count")
        in
            anth_die_box()
        end
    end else let
        val () = println!("event=test_fixture status=rejected reason=negative_length")
    in
        anth_die_box()
    end
end
