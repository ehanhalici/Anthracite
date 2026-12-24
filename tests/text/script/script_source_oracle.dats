#include "text/script/script_test.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "os/files.sats"
staload "os/cstr.sats"
#include "support/test_text_scan.hats"
#include "support/test_nat.hats"

fun points{n:nat} .<n>. (left: int(n), s: !PropertyMap(7), cp: Nat, code: int, errors: Nat): Nat =
    if left = 0 then
        errors
    else
        points(left - 1, s, cp + 1, code, errors + test_miss(ieq(property_value(s, cp), code)))

fun row(
    a: !ScriptAliases,
    s: !PropertyMap(7),
    b: !Buf,
    p: int,
    en: int,
    c: ScriptTestCounts
): ScriptTestCounts =
    if ige(p, en) orelse test_text_token_is(b, p, p + 1, "#") then
        c
    else let
        val r = script_source_range(b, p, en)
        val code = script_aliases_find(a, b, r.field, en)
        val size = ((r.last - r.first) + 1)
        val errors =
            (let
                val k = airlock_int(size)
            in
                if k >= 0 then
                    points(k, s, test_nat(r.first), code, c.errors)
                else
                    c.errors + 1
            end): Nat
    in
        @{errors = errors, rows = (c.rows + 1), points = (c.points + size)}
    end

fun lines{n:nat} .<n>. (
    left: int(n),
    a: !ScriptAliases,
    s: !PropertyMap(7),
    b: !Buf,
    p: int,
    en: int,
    c: ScriptTestCounts
): ScriptTestCounts =
    if ige(p, en) then
        c
    else if left = 0 then
        @{errors = c.errors + 1, rows = c.rows, points = c.points}
    else let
        val finish = test_text_line_end(b, p, en)
        val next = row(a, s, b, test_text_skip_space(b, p, finish), finish, c)
    in
        lines(left - 1, a, s, b, finish + 1, en, next)
    end

implement script_test_scripts(a, s, path) =
    case+ text_file_read(path) of
    | ~TextFileError(code) => @{errors = 1, rows = 0, points = 0}
    | ~TextFile(b) => let
            val result =
                (let
                    val fuel = airlock_int(buf_len(b))
                in
                    if fuel >= 0 then
                        lines(fuel, a, s, b, 0, buf_len(b), @{errors = 0, rows = 0, points = 0})
                    else
                        @{errors = 1, rows = 0, points = 0}
                end): ScriptTestCounts
            val () = buf_free(b)
        in
            result
        end
