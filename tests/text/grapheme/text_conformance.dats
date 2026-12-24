#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "./../../support/test_errors.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "./../../support/test_bytes.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/grapheme/grapheme.sats"
#include "./../../support/test_text_scan.hats"
#include "./../../support/test_scalar_text.hats"
#include "./../../support/test_fill.hats"

fun sample(a: int, b: int, c: int, d: int): Buf = let
    val source = bufn_make(4)
    val () = bufn_set(source, 0, test_byte(a))
    val () = bufn_set(source, 1, test_byte(b))
    val () = bufn_set(source, 2, test_byte(c))
    val () = bufn_set(source, 3, test_byte(d))
in
    let
        val raw = buf_index_close(source)
        val () = test_fill(raw)
    in
        raw
    end
end

fun expect_scalar{n:int}(a: int, b: int, c: int, d: int, n: int(n), cp: int): Nat = let
    val source = sample(a, b, c, d)
    val step = utf8_step(source, n, 0)
    val ok =
        case+ step.kind of
        | Utf8Scalar() => ieq(step.value, cp) andalso ieq(step.next, n)
        | Utf8Malformed() => false
        | Utf8End() => false
    val () = buf_free(source)
in
    test_miss(ok)
end

fun expect_invalid{n:int}(a: int, b: int, c: int, d: int, n: int(n), consumed: int): Nat = let
    val source = sample(a, b, c, d)
    val step = utf8_step(source, n, 0)
    val ok =
        case+ step.kind of
        | Utf8Malformed() => ieq(step.next, consumed)
        | Utf8Scalar() => false
        | Utf8End() => false
    val () = buf_free(source)
in
    test_miss(ok)
end

fun utf8_cases(): Nat =
    expect_scalar(0, 0, 0, 0, 1, 0)
        + expect_scalar(196, 176, 0, 0, 2, 304)
        + expect_scalar(216, 168, 0, 0, 2, 1576)
        + expect_scalar(239, 180, 190, 0, 3, 64830)
        + expect_scalar(240, 159, 152, 128, 4, 128512)
        + expect_scalar(244, 143, 191, 191, 4, UNICODE_MAX_SCALAR)
        + expect_invalid(192, 128, 0, 0, 2, 1)
        + expect_invalid(237, 160, 128, 0, 3, 1)
        + expect_invalid(244, 144, 128, 128, 4, 1)
        + expect_invalid(128, 0, 0, 0, 1, 1)
        + expect_invalid(240, 159, 152, 0, 3, 3)
        + expect_invalid(226, 130, 65, 0, 3, 2)
        + expect_invalid(224, 128, 128, 0, 3, 1)
        + expect_invalid(245, 128, 128, 128, 4, 1)

fun span_ok{n:nat}(text: !ScalarTextOf(n)): bool =
    ieq(scalar_count(text), 3)
        andalso ieq(scalar_errors(text), 1)
        andalso scalar_value_is(text, 0, UNICODE_REPLACEMENT_SCALAR)
        andalso scalar_start_is(text, 0, 0)
        andalso scalar_end_is(text, 0, 2)
        andalso scalar_start_is(text, 1, 2)
        andalso scalar_value_is(text, 1, 65)
        andalso scalar_value_is(text, 2, 0)
        andalso scalar_start_is(text, 2, 3)
        andalso scalar_end_is(text, 2, 4)

fun long_ok{n:nat}(text: !ScalarTextOf(n)): bool =
    ieq(scalar_count(text), WORD16_SIGN_BIT)
        andalso ieq(scalar_errors(text), 0)
        andalso scalar_value_is(text, 32766, 304)
        andalso scalar_start_is(text, 32766, 65532)
        andalso scalar_value_is(text, 32767, 1576)
        andalso scalar_end_is(text, 32767, WORD16_MODULUS)

fun span_case(): Nat = let
    val b = sample(226, 130, 65, 0)
    val errors = (
        case+ text_decode(b, 4) of
        | ~InvalidTextSpan() => 1
        | ~DecodedText(text) => let
                val ok = span_ok(text)
                val () = scalar_dispose(text)
            in
                test_miss(ok)
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end

fun fill_long{c,n,p:nat | p + 4 * n <= c} .<n>. (n: int(n), b: !BufN(c), p: int(p)): void =
    if n = 0 then
        ()
    else let
        val () = bufn_set(b, p, 196)
        val () = bufn_set(b, p + 1, 176)
        val () = bufn_set(b, p + 2, 216)
        val () = bufn_set(b, p + 3, 168)
    in
        fill_long(n - 1, b, p + 4)
    end

fun long_case(): Nat = let
    val bn = bufn_make(WORD16_MODULUS)
    val () = fill_long(16384, bn, 0)
    val b = buf_index_close(bn)
    val () = test_fill(b)
    val errors = (
        case+ text_decode(b, WORD16_MODULUS) of
        | ~InvalidTextSpan() => 1
        | ~DecodedText(text) => let
                val ok = long_ok(text)
                val () = scalar_dispose(text)
            in
                test_miss(ok)
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end

fun source_cases(): Nat = let
    val before = mem_live()
    val errors = span_case() + long_case()
in
    errors + test_miss(ieq(before, mem_live()))
end

typedef conformance_summary = @{
    errors = Nat,
    cases = int
}

fun check_sequence{fuel:nat} .<fuel>. (
    fuel: int(fuel),
    db: !UnicodeDb,
    source: !Buf,
    pos: int,
    en: int,
    state: GraphemeState,
    errors: Nat
): Nat =
    if fuel = 0 then
        errors + 1
    else let
        val marker = test_text_skip_space(source, pos, en)
        val expected = test_text_token_is(source, marker, (marker + 2), "÷")
        var p: int = test_text_skip_space(source, (marker + 2), en)
    in
        if ige(p, en) orelse test_text_token_is(source, p, (p + 1), "#") then
            errors + test_miss(expected)
        else let
            val cp = test_text_hex(source, p, en)
            val step = grapheme_step(db, state, test_scalar(cp))
            val mismatch = test_miss(step.boundary = expected)
        in
            check_sequence(fuel - 1, db, source, p, en, step.state, errors + mismatch)
        end
    end

fun check_line(db: !UnicodeDb, source: !Buf, pos: int, en: int, line: int): Nat =
    if ige(pos, en) orelse test_text_token_is(source, pos, (pos + 1), "#") then
        0
    else let
        val errors =
            (let
                val fuel = airlock_int(((en - pos) + 1))
            in
                if fuel >= 0 then
                    check_sequence(fuel, db, source, pos, en, grapheme_initial(), 0)
                else
                    1
            end): Nat
        val () =
            if igt(errors, 0) then
                println!("event=grapheme_mismatch line=", line, " count=", errors)
            else
                ()
    in
        errors
    end

fun check_lines{fuel:nat} .<fuel>. (
    fuel: int(fuel),
    db: !UnicodeDb,
    source: !Buf,
    pos: int,
    en: int,
    line: int,
    summary: conformance_summary
): conformance_summary =
    if ige(pos, en) then
        summary
    else if fuel > 0 then let
        val finish = test_text_line_end(source, pos, en)
        val start = test_text_skip_space(source, pos, finish)
        val failed = check_line(db, source, start, finish, line)
        val cases =
            if ilt(start, finish) andalso not(test_text_token_is(source, start, (start + 1), "#"))
            then
                1
            else
                0
        val next = @{errors = summary.errors + failed, cases = g0int_add(summary.cases, cases)}
    in
        check_lines(fuel - 1, db, source, (finish + 1), en, (line + 1), next)
    end else
        @{errors = summary.errors + 1, cases = summary.cases}

fun check_file(db: !UnicodeDb, path: string): conformance_summary =
    case+ text_file_read(path) of
    | ~TextFileError(code) => @{errors = 1, cases = 0}
    | ~TextFile(source) => let
            val n = buf_len(source)
            val summary =
                (let
                    val fuel = airlock_int(n)
                in
                    if fuel >= 0 then
                        check_lines(fuel, db, source, 0, n, 1, @{errors = 0, cases = 0})
                    else
                        @{errors = 1, cases = 0}
                end): conformance_summary
            val () = buf_free(source)
        in
            summary
        end

fun run(): Nat =
    case+ unicode_load(text_file_read(argument_at(1))) of
    | ~UnicodeDataError() => 1
    | ~UnicodeLoaded(db) => let
            val summary = check_file(db, argument_at(2))
            val () = unicode_dispose(db)
            val malformed = utf8_cases()
            val spans = source_cases()
            val count_error = test_miss(ieq(summary.cases, 853))
            val () = println!(
                "event=text_conformance grapheme_cases=",
                summary.cases,
                " grapheme_errors=",
                summary.errors,
                " utf8_errors=",
                malformed,
                " source_errors=",
                spans
            )
        in
            summary.errors + malformed + spans + count_error
        end

implement main0() =
    if ine(argument_count(), 3) then
        exit(2)
    else if igt(run(), 0) then
        exit(1)
    else
        ()
