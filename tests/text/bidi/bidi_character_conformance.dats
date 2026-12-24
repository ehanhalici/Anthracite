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
staload "data_text/bidi/bidi_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/source/text_source.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/bidi/bidi_resolution.sats"
staload "data_text/bidi/bidi_line.sats"
staload "text/bidi/bidi_fixture.sats"
#include "support/test_text_scan.hats"

(* The direction field of a line: None for a code outside 0..3, a broken line. *)
fun fixture_direction(code: int): Option_vt(ParagraphDirection) =
    case+ code of
    | 0 => Some_vt(ForceLtr())
    | 1 => Some_vt(ForceRtl())
    | 2 => Some_vt(AutoLtr())
    | 3 => Some_vt(AutoRtl())
    | _ => None_vt()

typedef Scores = @{
    cases = int,
    errors = int
}

fun check_case(
    source: !Buf,
    start: int,
    finish: int,
    map: !PropertyMap(2),
    brackets: !BidiBrackets
): int = let
    val fields = bidi_fixture_fields(source, start, finish)
    val text = bidi_fixture_text(source, start, fields.direction - 1)
    val [wn:int] work = bidi_make(map, text)
    var position: int = fields.direction
    val parsed = fixture_direction(bidi_fixture_decimal(source, position, finish))
    val direction_error: int =
        case+ parsed of
        | None_vt() => 1
        | Some_vt(d) => 0
    val direction =
        case+ parsed of
        | ~None_vt() => AutoLtr()
        | ~Some_vt(d) => d
    val resolution = bidi_resolve(work, text, brackets, direction)
    val base = resolution.base
    val () = position := fields.base
    val expected = bidi_fixture_decimal(source, position, finish)
    val order = bidi_line_whole(work, base)
    val base_error: int = if ieq(base, expected) then 0 else 1
    val level_errors = bidi_fixture_check_levels(source, fields.levels, fields.order - 1, work)
    val order_errors = bidi_fixture_check_order(source, fields.order, finish, order)
    val resolve_error: int =
        if bidi_links_sound(resolution.links) then
            0
        else
            1
    val errors: int = g0int_add(
        direction_error,
        g0int_add(resolve_error, g0int_add(base_error, g0int_add(level_errors, order_errors)))
    )
    val () = bidi_order_dispose(order)
    val () = bidi_dispose(work)
    val () = scalar_dispose(text)
in
    errors
end

fun run_case(
    source: !Buf,
    start: int,
    finish: int,
    map: !PropertyMap(2),
    brackets: !BidiBrackets,
    scores: Scores
): Scores = let
    val before = mem_live()
    val errors = check_case(source, start, finish, map, brackets)
    val balanced = ieq(before, mem_live())
    val bad = igt(errors, 0) orelse not(balanced)
    val () =
        if bad andalso ilt(scores.errors, 8) then
            println!(
                "event=bidi_character_failure case=",
                scores.cases,
                " source_offset=",
                start,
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

fun lines{n:nat} .<n>. (
    n: int(n),
    source: !Buf,
    map: !PropertyMap(2),
    brackets: !BidiBrackets,
    p: int,
    scores: Scores
): Scores =
    if ige(p, buf_len(source)) then
        scores
    else if n = 0 then
        scores
    else let
        val finish = test_text_line_end(source, p, buf_len(source))
        val start = test_text_skip_space(source, p, finish)
        val comment = ige(start, finish) orelse test_text_token_is(source, start, start + 1, "#")
        val next =
            if comment then
                scores
            else
                run_case(source, start, finish, map, brackets, scores)
    in
        lines(n - 1, source, map, brackets, finish + 1, next)
    end

fun test_file(map: !PropertyMap(2), brackets: !BidiBrackets): int =
    case+ text_file_read(argument_at(3)) of
    | ~TextFileError(code) => 1
    | ~TextFile(source) => let
            val scores =
                (let
                    val fuel = airlock_int(buf_len(source) + 1)
                in
                    if fuel >= 0 then
                        lines(fuel, source, map, brackets, 0, @{cases = 0, errors = 0})
                    else
                        @{cases = 0, errors = 1}
                end): Scores
            val () = buf_free(source)
            val () = println!(
                "event=bidi_character_conformance cases=",
                scores.cases,
                " errors=",
                scores.errors
            )
        in
            (scores.errors + test_miss(ieq(scores.cases, 91707)))
        end

fun test_brackets(map: !PropertyMap(2)): int =
    case+ bidi_brackets_load(text_file_read(argument_at(2))) of
    | ~BracketsRejected(error) => 1
    | ~BracketsLoaded(brackets) => let
            val errors = test_file(map, brackets)
            val () = bidi_brackets_dispose(brackets)
        in
            errors
        end

fun run(): int =
    case+ property_load(text_file_read(argument_at(1)), BidiProperty()) of
    | ~PropertyRejected(error) => 1
    | ~PropertyLoaded(map) => let
            val errors = test_brackets(map)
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
