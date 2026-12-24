#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "./../../support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/word_break/word_types.sats"
#include "./../../support/test_text_scan.hats"
#include "./../../support/test_scalar_text.hats"

typedef test_summary = @{
    cases = int,
    errors = Nat
}

fun parse_sequence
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
): [r:int | ~1 <= r; r <= fuel + k] int(r) =
    if fuel = 0 then
        ~1
    else let
        val p = test_text_skip_space(source, pos, en)
        val breaks = test_text_token_is(source, p, p + 2, "÷")
        val valid = breaks orelse test_text_token_is(source, p, p + 2, "×")
        val () = bufn_set(expected, count, if breaks then 1 else 0)
        var next: int = test_text_skip_space(source, p + 2, en)
        val token_start = next
    in
        if not(valid) then
            ~1
        else if ige(next, en) orelse test_text_token_is(source, next, next + 1, "#") then
            count
        else let
            val cp = test_text_hex(source, next, en)
            val () = bufn_set32(cps, count, airlock_int(cp))
            val () = bufn_set32(starts, count, airlock_int(token_start))
            val () = bufn_set32(ends, count, airlock_int(next))
        in
            parse_sequence(fuel - 1, source, next, en, cps, starts, ends, expected, count + 1)
        end
    end

fun differences{a,e,n,i:nat} .<n>. (
    n: int(n),
    actual: !BufN(a),
    expected: !BufN(e),
    i: int(i),
    errors: Nat
): Nat =
    if n = 0 then
        errors
    else if i < bufn_capacity(actual) then (
        if i < bufn_capacity(expected) then
            differences(
                n - 1,
                actual,
                expected,
                i + 1,
                errors + test_miss(ieq(bufn_get(actual, i), bufn_get(expected, i)))
            )
        else
            errors + 1
    ) else
        errors + 1

fun check_result{a,b,c,e:nat}{n:int | 4 * n <= a; 4 * n <= b; 4 * n <= c}(
    map: !PropertyMap(1),
    db: !UnicodeDb,
    cps: BufN(a),
    starts: BufN(b),
    ends: BufN(c),
    expected: !BufN(e),
    n: int(n)
): Nat =
    if n < 0 then let
        val () = bufn_free(cps)
        val () = bufn_free(starts)
        val () = bufn_free(ends)
    in
        1
    end else let
        val text = scalar_text_of(cps, starts, ends, n, 0)
        val [a:int] actual = buf_index_open(word_boundaries(map, db, text))
        val errors =
            (let
                val fuel = airlock_int(n + 1)
            in
                if fuel >= 0 then
                    differences(fuel, actual, expected, 0, 0)
                else
                    1
            end): Nat
        val () = bufn_free(actual)
        val () = scalar_dispose(text)
    in
        errors
    end

fun check_line(map: !PropertyMap(1), db: !UnicodeDb, source: !Buf, pos: int, en: int): Nat = let
    val capacity = ((en - pos) + 1)
    val [m:int] cap = airlock_pos(max(capacity, 1))
    val cps = bufn_make(4 * cap)
    val starts = bufn_make(4 * cap)
    val ends = bufn_make(4 * cap)
    val expected = bufn_make(cap)
    val count = parse_sequence(cap, source, pos, en, cps, starts, ends, expected, 0)
    val errors = check_result(map, db, cps, starts, ends, expected, count)
    val () = bufn_free(expected)
in
    errors
end

fun report_mismatch(line: int, errors: Nat): void =
    if igt(errors, 0) then
        println!("event=word_mismatch line=", line, " errors=", errors)
    else
        ()

fun check_lines{fuel:nat} .<fuel>. (
    fuel: int(fuel),
    map: !PropertyMap(1),
    db: !UnicodeDb,
    source: !Buf,
    pos: int,
    en: int,
    line: int,
    summary: test_summary
): test_summary =
    if ige(pos, en) then
        summary
    else if fuel = 0 then
        @{cases = summary.cases, errors = summary.errors + 1}
    else let
        val finish = test_text_line_end(source, pos, en)
        val p = test_text_skip_space(source, pos, finish)
        val valid_case = ilt(p, finish) andalso not(test_text_token_is(source, p, p + 1, "#"))
        val errors = (
            if valid_case then
                check_line(map, db, source, p, finish)
            else
                0
        ): Nat
        val () = report_mismatch(line, errors)
        val next = @{
            cases = (
                if valid_case then
                    (summary.cases + 1)
                else
                    summary.cases
            ): int,
            errors = summary.errors + errors
        }
    in
        check_lines(fuel - 1, map, db, source, finish + 1, en, line + 1, next)
    end

fun check_file(map: !PropertyMap(1), db: !UnicodeDb, path: string): test_summary =
    case+ text_file_read(path) of
    | ~TextFileError(code) => @{cases = 0, errors = 1}
    | ~TextFile(source) => let
            val n = buf_len(source)
            val summary =
                (let
                    val fuel = airlock_int(n)
                in
                    if fuel >= 0 then
                        check_lines(fuel, map, db, source, 0, n, 1, @{cases = 0, errors = 0})
                    else
                        @{cases = 0, errors = 1}
                end): test_summary
            val () = buf_free(source)
        in
            summary
        end

fun with_graphemes(map: !PropertyMap(1)): Nat =
    case+ unicode_load(text_file_read(argument_at(2))) of
    | ~UnicodeDataError() => 1
    | ~UnicodeLoaded(db) => let
            val summary = check_file(map, db, argument_at(3))
            val () = unicode_dispose(db)
            val () =
                println!("event=word_conformance cases=", summary.cases, " errors=", summary.errors)
        in
            summary.errors + test_miss(ieq(summary.cases, 1944))
        end

fun run(): Nat =
    case+ property_load(text_file_read(argument_at(1)), WordProperty()) of
    | ~PropertyRejected(error) => 1
    | ~PropertyLoaded(map) => let
            val errors = with_graphemes(map)
            val () = property_dispose(map)
        in
            errors
        end

implement main0() =
    if ine(argument_count(), 4) then
        exit(2)
    else if igt(run(), 0) then
        exit(1)
    else
        ()
