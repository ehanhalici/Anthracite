#include "text/script/script_test.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "os/files.sats"
staload "os/cstr.sats"
#include "support/test_text_scan.hats"

fun assign{n,cp:nat} .<n>. (left: int(n), dense: !BufN(1114112), cp: int(cp)): void =
    if left = 0 then
        ()
    else if cp < bufn_capacity(dense) then let
        val () = bufn_set(dense, cp, 1)
    in
        assign(left - 1, dense, cp + 1)
    end else
        ()

fun assign_checked(count: int, dense: !BufN(1114112), first: int): void = let
    val n = airlock_int(count)
    val cp = airlock_int(first)
in
    if n >= 0 then (
        if cp >= 0 then
            assign(n, dense, cp)
        else let
            val () = println!("event=test_fixture status=rejected reason=negative_count")
        in
            anth_die_void()
        end
    ) else let
        val () = println!("event=test_fixture status=rejected reason=negative_count")
    in
        anth_die_void()
    end
end

fun row(b: !Buf, dense: !BufN(1114112), p: int, en: int): void =
    if ige(p, en) orelse test_text_token_is(b, p, (p + 1), "#") then
        ()
    else let
        val r = script_source_range(b, p, en)
    in
        if test_text_token_is(b, r.field, en, "Default_Ignorable_Code_Point") then
            assign_checked(((r.last - r.first) + 1), dense, r.first)
        else
            ()
    end

fun lines{n:nat} .<n>. (left: int(n), b: !Buf, dense: !BufN(1114112), p: int, en: int): void =
    if ige(p, en) then
        ()
    else if left = 0 then
        ()
    else let
        val finish = test_text_line_end(b, p, en)
        val () = row(b, dense, test_text_skip_space(b, p, finish), finish)
    in
        lines(left - 1, b, dense, (finish + 1), en)
    end

fun compare{n,cp:nat | n + cp <= 1114112} .<n>. (
    left: int(n),
    d: !PropertyMap(8),
    dense: !BufN(1114112),
    cp: int(cp),
    errors: Nat
): Nat =
    if left = 0 then
        errors
    else let
        val ok = ieq(property_value(d, cp), bufn_get(dense, cp))
    in
        compare(left - 1, d, dense, cp + 1, (errors + test_miss(ok)))
    end

fun lines_checked(limit: int, b: !Buf, dense: !BufN(1114112), p: int, en: int): void = let
    val n = airlock_int(limit)
in
    if n >= 0 then
        lines(n, b, dense, p, en)
    else let
        val () = println!("event=test_fixture status=rejected reason=negative_count")
    in
        anth_die_void()
    end
end

implement script_test_ignorables(d, path) =
    case+ text_file_read(path) of
    | ~TextFileError(code) => 1
    | ~TextFile(b) => let
            val dense = bufn_make(1114112)
            val () = lines_checked(buf_len(b), b, dense, 0, buf_len(b))
            val errors: Nat = compare(1114112, d, dense, 0, 0)
            val () = buf_free(b)
            and () = bufn_free(dense)
        in
            errors
        end
