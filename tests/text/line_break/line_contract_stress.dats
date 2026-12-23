#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_engine.sats"
staload "data_text/line_break/line_break_map.sats"
staload "text/line_break/line_contracts.sats"
#include "./../../support/test_scalar_text.hats"

datatype Stress =
      StressMarks
    | StressSpaces
    | StressRegional

fun cp_of(test: Stress, i: int, n: int): int =
    case+ test of
    | StressRegional() => 127462
    | StressSpaces() =>
        if ieq(i, 0) then
            40
        else if ieq(i, n - 1) then
            97
        else
            32
    | StressMarks() =>
        if ieq(i, 0) orelse ieq(i, n - 1) then
            97
        else if ieq(i, n - 2) then
            32
        else
            776

fun boundary_of(test: Stress, i: int, n: int): int =
    if ieq(i, n) then
        2
    else if ieq(i, 0) then
        0
    else
        case+ test of
        | StressRegional() => if ieq(i % 2, 0) then 1 else 0
        | StressSpaces() => 0
        | StressMarks() => if ieq(i, n - 1) then 1 else 0

fun fill
    {a,b,c,fuel,i:nat | 4 * (fuel + i) <= a; 4 * (fuel + i) <= b; 4 * (fuel + i) <= c}
    .<fuel>.
(
    fuel: int(fuel),
    test: Stress,
    cps: !BufN(a),
    starts: !BufN(b),
    ends: !BufN(c),
    i: int(i),
    n: int
): void =
    if fuel = 0 then
        ()
    else let
        val () = bufn_set32(cps, i, airlock_int(cp_of(test, i, n)))
        val () = bufn_set32(starts, i, i * 4)
        val () = bufn_set32(ends, i, (i + 1) * 4)
    in
        fill(fuel - 1, test, cps, starts, ends, i + 1, n)
    end

fun text_of{n:pos}(test: Stress, n: int(n)): ScalarText = let
    val cps = bufn_make(4 * n)
    val starts = bufn_make(4 * n)
    val ends = bufn_make(4 * n)
    val () = fill(n, test, cps, starts, ends, 0, n)
in
    scalar_text_of(cps, starts, ends, n, 0)
end

fun differences{fuel,k:nat}{i:int} .<fuel>. (
    fuel: int(fuel),
    test: Stress,
    result: !LineBreakMapOf(k),
    i: int(i),
    n: int,
    errors: Nat
): Nat =
    if fuel = 0 then
        errors
    else let
        val @(found, boundary) = line_break_opt(result, i)
        val actual =
            if found then
                line_break_code(boundary)
            else
                (0 - 1)
        val want = boundary_of(test, i, n)
    in
        differences(fuel - 1, test, result, (i + 1), n, (errors + test_miss(ieq(actual, want))))
    end

fun check{n:pos}(
    map: !PropertyMap(4),
    width: !PropertyMap(5),
    category: !PropertyMap(6),
    db: !UnicodeDb,
    test: Stress,
    n: int(n)
): Nat = let
    val baseline = mem_live()
    val text = text_of(test, n)
    val errors = (
        case+ line_boundaries(map, width, category, db, text) of
        | ~LineBoundariesRejected() => 1
        | ~LineBoundariesMade(result) => let
                val errors =
                    (let
                        val fuel = airlock_int((n + 1))
                    in
                        if fuel >= 0 then
                            differences(fuel, test, result, 0, n, 0)
                        else
                            1
                    end): Nat
                val () = line_breaks_dispose(result)
            in
                errors
            end
    ): Nat
    val () = scalar_dispose(text)
in
    (errors + (test_miss(ieq(mem_live(), baseline))))
end

implement line_contract_stress(map, width, category, db) = let
    val a = check(map, width, category, db, StressMarks(), 32771)
    val b = check(map, width, category, db, StressSpaces(), 32770)
    val c = check(map, width, category, db, StressRegional(), WORD16_SIGN_BIT)
    val () =
        println!("event=line_stress marks=32768 spaces=32768 regional=32768 errors=", a + b + c)
in
    a + b + c
end
