#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"
staload "data_text/normalization/normalization_types.sats"
staload "text/normalization/normalization_fixture.sats"
staload "data_text/normalization/normalization_load.sats"
staload "data_text/normalization/normalization_data.sats"
#include "support/test_text_scan.hats"

fun normalization_part_invalid(): NormalizationTestPart = anth_die_box()

fun part_of(code: int): NormalizationTestPart =
    case+ code of
    | 48 => SpecificPart()
    | 49 => CharacterPart()
    | 50 => CanonicalPart()
    | 51 => CompatibilityPart()
    | 52 => ClosurePart()
    | 53 => CompositePart()
    | _ => normalization_part_invalid()

fun test_case(
    data: !NormalizationData,
    source: !Buf,
    mask: !BufN(1114112),
    start: int,
    finish: int,
    state: NormalizationTestState
): NormalizationTestState = let
    val before = mem_live()
    val columns = normalization_fixture_columns(source, start, finish)
    val errors = normalization_fixture_test(data, columns)
    val marked = normalization_fixture_mark(columns, mask, state.part)
    val () = normalization_fixture_dispose(columns)
    val balanced = ieq(before, mem_live())
    val bad = igt((errors + (marked)), 0) orelse not(balanced)
    val () =
        if bad andalso ilt(state.scores.errors, 8) then
            println!(
                "event=normalization_failure case=",
                state.scores.cases,
                " source_offset=",
                start,
                " errors=",
                errors,
                " balanced=",
                balanced
            )
        else
            ()
    val scores = @{
        cases = (state.scores.cases + 1),
        errors = (state.scores.errors + test_miss(not bad))
    }
in
    @{part = state.part, scores = scores}
end

fun process_line(
    data: !NormalizationData,
    source: !Buf,
    mask: !BufN(1114112),
    start: int,
    finish: int,
    state: NormalizationTestState
): NormalizationTestState =
    if ige(start, finish) orelse test_text_token_is(source, start, start + 1, "#") then
        state
    else if test_text_token_is(source, start, start + 1, "@") then
        @{part = part_of(buf_peek(source, airlock_int(start + 5))), scores = state.scores}
    else
        test_case(data, source, mask, start, finish, state)

fun lines{n:nat} .<n>. (
    n: int(n),
    data: !NormalizationData,
    source: !Buf,
    mask: !BufN(1114112),
    p: int,
    state: NormalizationTestState
): NormalizationTestState =
    if ige(p, buf_len(source)) then
        state
    else if n = 0 then
        state
    else let
        val finish = test_text_line_end(source, p, buf_len(source))
        val start = test_text_skip_space(source, p, finish)
        val next = process_line(data, source, mask, start, finish, state)
    in
        lines(n - 1, data, source, mask, finish + 1, next)
    end

fun test_source{m:nat}(data: !NormalizationDataOf(m), source: !Buf): int = let
    val mask = bufn_make(1114112)
    val initial = @{part = SpecificPart(), scores = @{cases = 0, errors = 0}}
    val state =
        (let
            val fuel = airlock_int(buf_len(source) + 1)
        in
            if fuel >= 0 then
                lines(fuel, data, source, mask, 0, initial)
            else
                @{part = SpecificPart(), scores = @{cases = 0, errors = 1}}
        end): NormalizationTestState
    val () = println!(
        "event=normalization_conformance cases=",
        state.scores.cases,
        " checks=",
        state.scores.cases * 20,
        " errors=",
        state.scores.errors
    )
    val stable_errors = normalization_fixture_stable(data, mask)
    val () = bufn_free(mask)
in
    (stable_errors + (state.scores.errors + test_miss(ieq(state.scores.cases, 20171))))
end

fun test_file(data: !NormalizationData): int =
    case+ text_file_read(argument_at(2)) of
    | ~TextFileError(code) => 1
    | ~TextFile(source) => let
            val errors = test_source(data, source)
            val () = buf_free(source)
        in
            errors
        end

fun run(): int =
    case+ normalization_load(text_file_read(argument_at(1))) of
    | ~NormalizationRejected(error) => let
            val () = println!("event=normalization_load_failed")
        in
            1
        end
    | ~NormalizationLoaded(data) => let
            val errors = test_file(data)
            val () = normalization_dispose(data)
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
