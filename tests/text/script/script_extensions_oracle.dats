#include "text/script/script_test.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "os/files.sats"
staload "os/cstr.sats"
#include "support/test_text_scan.hats"
#include "./../../support/test_nat.hats"

fun store_tag{c,i:nat}(tags: !BufN(c), i: int(i), code: int): void =
    if 4 * i + 4 <= bufn_capacity(tags) then
        bufn_set32(tags, i, airlock_int(code))
    else
        ()

fun read_tag{c:nat}(tags: !BufN(c), index: int): int = let
    val [i:int] at = airlock_int(index)
in
    if at >= 0 then (
        if 4 * at + 4 <= bufn_capacity(tags) then
            bufn_get32(tags, at)
        else
            ~1
    ) else
        ~1
end

fun tag_at(tags: &Buf >> _, index: int): int = let
    val () = buf_index_var(tags)
    val code = read_tag(tags, index)
    val () = buf_unindex_var(tags)
in
    code
end

fun expected{n,k:nat} .<n>. (
    left: int(n),
    b: !Buf,
    tags: &Buf >> Buf,
    p: int,
    en: int,
    count: int(k)
): int = let
    val at = test_text_skip_space(b, p, en)
in
    if ige(at, en) orelse test_text_token_is(b, at, at + 1, "#") then
        count
    else if left = 0 then
        ~1
    else let
        val code = script_source_tag(b, at, en)
        val () = buf_ensure(tags, airlock_int((count + 1) * 4))
        val () = buf_index_var(tags)
        val () = store_tag(tags, count, code)
        val () = buf_unindex_var(tags)
        val next = (at + 4)
    in
        expected(left - 1, b, tags, next, en, count + 1)
    end
end

fun members{n:nat} .<n>. (
    left: int(n),
    e: !ScriptExtensions,
    set: ScriptSet,
    tags: &Buf >> _,
    index: int
): bool =
    if left = 0 then
        true
    else
        script_set_contains(e, set, @{code = test_nat(tag_at(tags, index))})
            andalso members(left - 1, e, set, tags, index + 1)

fun members_checked(count: int, e: !ScriptExtensions, set: ScriptSet, tags: &Buf >> Buf): bool = let
    val n = airlock_int(count)
in
    if n >= 0 then
        members(n, e, set, tags, 0)
    else
        false
end

fun points{n:nat} .<n>. (
    left: int(n),
    s: !PropertyMap(7),
    e: !ScriptExtensions,
    tags: &Buf >> _,
    cp: int,
    count: int,
    errors: Nat
): Nat =
    if left = 0 then
        errors
    else let
        val set = script_set(e, s, test_below(cp, 1114112))
        val ok = ieq(set.count, count) andalso members_checked(count, e, set, tags)
    in
        points(left - 1, s, e, tags, cp + 1, count, errors + test_miss(ok))
    end

fun expected_checked(limit: int, b: !Buf, tags: &Buf >> Buf, p: int, en: int): int = let
    val n = airlock_int(limit)
in
    if n >= 0 then
        expected(n, b, tags, p, en, 0)
    else
        ~1
end

fun points_checked(
    size: int,
    s: !PropertyMap(7),
    e: !ScriptExtensions,
    tags: &Buf >> Buf,
    cp: int,
    count: int,
    errors: Nat
): Nat = let
    val n = airlock_int(size)
in
    if n >= 0 then
        points(n, s, e, tags, cp, count, errors)
    else
        errors + 1
end

fun row(
    s: !PropertyMap(7),
    e: !ScriptExtensions,
    b: !Buf,
    tags: &Buf >> Buf,
    p: int,
    en: int,
    c: ScriptTestCounts
): ScriptTestCounts =
    if ige(p, en) orelse test_text_token_is(b, p, p + 1, "#") then
        c
    else let
        val r = script_source_range(b, p, en)
        val count = expected_checked(en - r.field, b, tags, r.field, en)
        val size = ((r.last - r.first) + 1)
        val errors: Nat = points_checked(size, s, e, tags, r.first, count, c.errors)
    in
        @{errors = errors, rows = (c.rows + 1), points = (c.points + size)}
    end

fun lines{n:nat} .<n>. (
    left: int(n),
    s: !PropertyMap(7),
    e: !ScriptExtensions,
    b: !Buf,
    tags: &Buf >> Buf,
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
        val start = test_text_skip_space(b, p, finish)
        val next = row(s, e, b, tags, start, finish, c)
        val nextp = (finish + 1)
    in
        lines(left - 1, s, e, b, tags, nextp, en, next)
    end

fun lines_checked(
    limit: int,
    s: !PropertyMap(7),
    e: !ScriptExtensions,
    b: !Buf,
    tags: &Buf >> Buf,
    p: int,
    en: int,
    c: ScriptTestCounts
): ScriptTestCounts = let
    val n = airlock_int(limit)
in
    if n >= 0 then
        lines(n, s, e, b, tags, p, en, c)
    else
        @{errors = c.errors + 1, rows = c.rows, points = c.points}
end

implement script_test_extensions(s, e, path) =
    case+ text_file_read(path) of
    | ~TextFileError(code) => @{errors = 1, rows = 0, points = 0}
    | ~TextFile(b) => let
            var tags: Buf = buf_make(128)
            val result = lines_checked(
                buf_len(b),
                s,
                e,
                b,
                tags,
                0,
                buf_len(b),
                @{errors = 0, rows = 0, points = 0}
            )
            val () = buf_free(b)
            and () = buf_free(tags)
        in
            result
        end
