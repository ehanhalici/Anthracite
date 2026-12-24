#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "text/bidi/bidi_fixture.sats"
staload "text/bidi/bidi_class_fixture.sats"
#include "support/test_text_scan.hats"
#include "support/test_nat.hats"

datatype TestLine =
      LevelLine
    | OrderLine
    | DataLine
    | IgnoredLine

typedef Scores = @{
    cases = int,
    errors = int
}

typedef TestState = @{
    expected = BidiExpect,
    scores = Scores
}

fun line_kind_of(source: !Buf, start: int, finish: int): TestLine =
    if ige(start, finish) orelse test_text_token_is(source, start, start + 1, "#") then
        IgnoredLine()
    else if not(test_text_token_is(source, start, start + 1, "@")) then
        DataLine()
    else let
        val colon = test_text_find_byte(source, start, finish, 58)
    in
        if test_text_token_is(source, start, colon, "@Levels") then
            LevelLine()
        else if test_text_token_is(source, start, colon, "@Reorder") then
            OrderLine()
        else
            IgnoredLine()
    end

fun record_failure(
    scores: Scores,
    errors: Nat,
    before: int,
    source_offset: int,
    direction: ParagraphDirection
): Scores = let
    val balanced = ieq(before, mem_live())
    val bad = igt(errors, 0) orelse not(balanced)
    val () =
        if bad andalso ilt(scores.errors, 8) then
            println!(
                "event=bidi_class_failure case=",
                scores.cases,
                " source_offset=",
                source_offset,
                " errors=",
                errors,
                " balanced=",
                balanced
            )
        else
            ()
in
    @{cases = (scores.cases + 1), errors = (scores.errors + test_miss(not bad))}
end

fun test_direction(
    source: !Buf,
    start: int,
    finish: int,
    brackets: !BidiBrackets,
    direction: ParagraphDirection,
    state: TestState
): TestState = let
    val before = mem_live()
    val errors = bidi_class_test(source, start, finish, brackets, direction, state.expected)
    val scores = record_failure(state.scores, errors, before, start, direction)
in
    @{expected = state.expected, scores = scores}
end

fun test_data{b:nat}(
    source: !Buf,
    start: int,
    finish: int,
    brackets: !BidiBracketsOf(b),
    state: TestState
): TestState = let
    val semicolon = test_text_find_byte(source, start, finish, 59)
    var position: int = test_text_skip_space(source, semicolon + 1, finish)
    val bitset = test_nat(test_text_hex(source, position, finish))
    val auto =
        if igt(anth_bit(bitset, 1), 0) then
            test_direction(source, start, semicolon, brackets, AutoLtr(), state)
        else
            state
    val left =
        if igt(anth_bit(bitset, 2), 0) then
            test_direction(source, start, semicolon, brackets, ForceLtr(), auto)
        else
            auto
in
    if igt(anth_bit(bitset, 4), 0) then
        test_direction(source, start, semicolon, brackets, ForceRtl(), left)
    else
        left
end

fun update_expected(state: TestState, kind: TestLine, start: int, finish: int): TestState =
    case+ kind of
    | LevelLine() => @{
            expected = @{
                level_start = start,
                level_end = finish,
                order_start = state.expected.order_start,
                order_end = state.expected.order_end
            },
            scores = state.scores
        }
    | OrderLine() => @{
            expected = @{
                level_start = state.expected.level_start,
                level_end = state.expected.level_end,
                order_start = start,
                order_end = finish
            },
            scores = state.scores
        }
    | DataLine() => state
    | IgnoredLine() => state

fun process_line(
    source: !Buf,
    start: int,
    finish: int,
    brackets: !BidiBrackets,
    state: TestState
): TestState =
    case+ line_kind_of(source, start, finish) of
    | DataLine() => test_data(source, start, finish, brackets, state)
    | IgnoredLine() => state
    | LevelLine() => update_expected(
            state,
            LevelLine(),
            test_text_find_byte(source, start, finish, 58) + 1,
            finish
        )
    | OrderLine() => update_expected(
            state,
            OrderLine(),
            test_text_find_byte(source, start, finish, 58) + 1,
            finish
        )

fun lines{n:nat} .<n>. (
    n: int(n),
    source: !Buf,
    brackets: !BidiBrackets,
    p: int,
    state: TestState
): TestState =
    if ige(p, buf_len(source)) then
        state
    else if n = 0 then
        state
    else let
        val finish = test_text_line_end(source, p, buf_len(source))
        val start = test_text_skip_space(source, p, finish)
        val next = process_line(source, start, finish, brackets, state)
    in
        lines(n - 1, source, brackets, finish + 1, next)
    end

fun test_file(brackets: !BidiBrackets): int =
    case+ text_file_read(argument_at(2)) of
    | ~TextFileError(code) => 1
    | ~TextFile(source) => let
            val expected = @{level_start = 0, level_end = 0, order_start = 0, order_end = 0}
            val state =
                (let
                    val fuel = airlock_int(buf_len(source) + 1)
                in
                    if fuel >= 0 then
                        lines(
                            fuel,
                            source,
                            brackets,
                            0,
                            @{expected = expected, scores = @{cases = 0, errors = 0}}
                        )
                    else
                        @{expected = expected, scores = @{cases = 0, errors = 1}}
                end): TestState
            val () = buf_free(source)
            val () = println!(
                "event=bidi_class_conformance cases=",
                state.scores.cases,
                " errors=",
                state.scores.errors
            )
        in
            (state.scores.errors + test_miss(ieq(state.scores.cases, 770241)))
        end

fun run(): int =
    case+ bidi_brackets_load(text_file_read(argument_at(1))) of
    | ~BracketsRejected(error) => 1
    | ~BracketsLoaded(brackets) => let
            val errors = test_file(brackets)
            val () = bidi_brackets_dispose(brackets)
        in
            errors
        end

implement main0() =
    if ine(argument_count(), 3) then
        exit(2)
    else if igt(run(), 0) then
        exit(1)
    else
        ()
