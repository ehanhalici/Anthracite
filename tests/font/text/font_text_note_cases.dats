#include "font/native/ownership/font_native_test.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "data_font/text/font_text.sats"
staload "os/files.sats"
#include "support/test_files.hats"
staload "os/cstr.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/text/private/font_text_dispatch.sats"
staload "data_text/source/text_source.sats"
#include "support/test_text_scan.hats"

fun drawn(result: FontTextResult, width: int): Nat = let
    val read = font_text_open(result)
in
    case+ read.issue of
    | FontTextReady() => test_miss(ieq(read.value, width))
    | FontTextInactive() => 1
    | FontTextFailed() => 1
end

fun line_checked(f: !Font, r: !Rend, b: Buf, n: Nat, index: int): Nat = let
    val measured = font_text_open(font_text_width(f, b, n))
    val errors = (
        case+ measured.issue of
        | FontTextInactive() => 1
        | FontTextFailed() => 1
        | FontTextReady() => drawn(font_text_draw(f, r, b, n, 20, 300, 0xFFFFFFFFu), measured.value)
    ): Nat
    val () =
        if ine(errors, 0) then
            println!("event=native_note_line line=", (index + 0), " errors=", errors)
        else
            ()
    val () = buf_free(b)
in
    errors
end

fun line(f: !Font, r: !Rend, source: !Buf, start: int, finish: int, index: int): Nat = let
    val from = airlock_int(start)
    val n = airlock_int(finish - start)
in
    if from < 0 then
        1
    else if n < 0 then
        1
    else
        case+ font_text_slice_source(source, from, n) of
        | ~FontTextSourceRejected() => 1
        | ~FontTextSourceReady(b) => line_checked(f, r, b, n, index)
end

fun lines{fuel:nat} .<fuel>. (
    fuel: int(fuel),
    f: !Font,
    r: !Rend,
    source: !Buf,
    start: int,
    limit: int,
    index: int,
    errors: Nat
): Nat =
    if ige(start, limit) then
        errors
    else if fuel = 0 then
        errors + 1
    else let
        val finish = test_text_line_end(source, start, limit)
        val outcome = line(f, r, source, start, finish, index)
    in
        lines(fuel - 1, f, r, source, (finish + 1), limit, (index + 1), errors + outcome)
    end

implement native_text_note_cases(f, r) = let
    val path = c_getenv("ANTHRACITE_NATIVE_TEST_NOTE")
in
    if cstr_is_empty(path) then
        0
    else
        case+ text_file_read(path) of
        | ~TextFileError(error) => 1
        | ~TextFile(source) => let
                val fuel = airlock_int((buf_len(source) + 1))
                val errors = (
                    if fuel >= 0 then
                        lines(fuel, f, r, source, 0, buf_len(source), 0, 0)
                    else
                        1
                ): Nat
                val () = buf_free(source)
                val () = println!("event=native_note_render errors=", errors)
            in
                errors
            end
end
