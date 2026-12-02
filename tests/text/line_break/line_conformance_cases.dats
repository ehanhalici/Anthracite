#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "airlock.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/source/text_source.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_engine.sats"
staload "data_text/line_break/line_break_map.sats"
staload "text/line_break/line_fixture.sats"
staload "text/line_break/line_conformance.sats"
#include "support/test_text_scan.hats"

fun allowed(d: LineBreak): int =
    case+ d of
    | BreakForbidden() => 0
    | BreakOptional() => 1
    | BreakMandatory() => 1

fun compare{e,fuel,i,k:nat} .<fuel>. (
    fuel: int(fuel),
    actual: !LineBreakMapOf(k),
    expected: !BufN(e),
    i: int(i),
    n: int,
    errors: Nat,
    line: int
): Nat =
    if igt(i, n) then
        errors
    else if fuel = 0 then
        errors + 1
    else if i >= bufn_capacity(expected) then
        errors + 1
    else let
        val want = bufn_get(expected, i)
        val @(found, boundary) = line_break_opt(actual, i)
        val got: int = if found then allowed(boundary) else isub(0, 1)
        val error = test_miss(ieq(want, got))
        val () =
            if igt(error, 0) then
                println!(
                    "event=line_mismatch line=",
                    line,
                    " scalar=",
                    i,
                    " expected=",
                    want,
                    " actual=",
                    iadd(got, 0)
                )
            else
                ()
    in
        compare(fuel - 1, actual, expected, i + 1, n, errors + error, line)
    end

fun check(
    map: !PropertyMap(4),
    width: !PropertyMap(5),
    category: !PropertyMap(6),
    emoji: !UnicodeDb,
    source: !Buf,
    start: int,
    en: int,
    line: int
): Nat = let
    val baseline = mem_live()
    val+ ~LineFixture(text, expected0) = line_fixture_parse(source, start, en)
    val [e:int] expected = buf_index_open(expected0)
    val n = scalar_count(text)
    val errors = (
        case+ line_boundaries(map, width, category, emoji, text) of
        | ~LineBoundariesRejected() => 1
        | ~LineBoundariesMade(actual) => let
                val errors =
                    (let
                        val fuel = airlock_int(iadd(n, 2))
                    in
                        if fuel >= 0 then
                            compare(fuel, actual, expected, 0, n, 0, line)
                        else
                            1
                    end): Nat
                val () = line_breaks_dispose(actual)
            in
                errors
            end
    ): Nat
    val () = scalar_dispose(text)
    val () = bufn_free(expected)
in
    errors + test_miss(ieq(mem_live(), baseline))
end

fun lines{fuel:nat} .<fuel>. (
    fuel: int(fuel),
    map: !PropertyMap(4),
    width: !PropertyMap(5),
    category: !PropertyMap(6),
    emoji: !UnicodeDb,
    source: !Buf,
    pos: int,
    en: int,
    line: int,
    summary: LineSummary
): LineSummary =
    if ige(pos, en) then
        summary
    else if fuel = 0 then
        @{cases = summary.cases, errors = summary.errors + 1}
    else let
        val finish = test_text_line_end(source, pos, en)
        val p = test_text_skip_space(source, pos, finish)
        val valid = ilt(p, finish) andalso not(test_text_token_is(source, p, iadd(p, 1), "#"))
        val errors = (
            if valid then
                check(map, width, category, emoji, source, p, finish, line)
            else
                0
        ): Nat
        val next = @{
            cases = (
                if valid then
                    iadd(summary.cases, 1)
                else
                    summary.cases
            ): int,
            errors = summary.errors + errors
        }
    in
        lines(
            fuel - 1,
            map,
            width,
            category,
            emoji,
            source,
            iadd(finish, 1),
            en,
            iadd(line, 1),
            next
        )
    end

implement line_check_file(map, width, category, emoji, path) =
    case+ text_file_read(path) of
    | ~TextFileError(code) => @{cases = 0, errors = 1}
    | ~TextFile(source) => let
            val n = buf_len(source)
            val summary =
                (let
                    val fuel = airlock_int(iadd(n, 1))
                in
                    if fuel >= 0 then
                        lines(
                            fuel,
                            map,
                            width,
                            category,
                            emoji,
                            source,
                            0,
                            n,
                            1,
                            @{cases = 0, errors = 0}
                        )
                    else
                        @{cases = 0, errors = 1}
                end): LineSummary
            val () = buf_free(source)
        in
            summary
        end
