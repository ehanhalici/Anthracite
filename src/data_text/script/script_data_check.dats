#include "data_text/script/script_data_internal.hats"

fun scalar(s: !PropertyMap(7), e: !ScriptExtensions, cp: int): bool = let
    val set = script_set(e, s, cp)
in
    if ieq(set.script.code, SCRIPT_UNKNOWN) then
        false
    else
        script_code_implicit(set.script) orelse script_set_contains(e, set, set.script)
end

fun points{n:nat} .<n>. (left: int(n), s: !PropertyMap(7), e: !ScriptExtensions, cp: int): bool =
    if left = 0 then
        true
    else
        scalar(s, e, cp) andalso points(left - 1, s, e, iadd(cp, 1))

(* A negative run length (last < first) is a rejected row, never a clamped empty run. *)
fun valid_run(size: int, s: !PropertyMap(7), e: !ScriptExtensions, cp: int): bool = let
    val n = airlock_int(size)
in
    if n < 0 then false else points(n, s, e, cp)
end

fun rows{c,n:nat | 16 + 16 * n <= c}{i:nat | i <= n} .<n-i>. (
    s: !PropertyMap(7),
    e: !ScriptExtensions,
    b: !BufN(c),
    count: int(n),
    index: int(i),
    remaining: int
): ScriptDataStatus =
    if index >= count then
        ScriptDataReady()
    else let
        val first = ext_row(b, count, index, 0)
        and last = ext_row(b, count, index, 1)
        val size = iadd(isub(last, first), 1)
        and width = iadd(ext_row(b, count, index, 3), 1)
    in
        if igt(size, idiv(remaining, width)) then
            ScriptDataCapacity()
        else if not(valid_run(size, s, e, first)) then
            ScriptDataInvalid()
        else
            rows(s, e, b, count, index + 1, isub(remaining, imul(size, width)))
    end

implement script_data_check(s, e) = let
    val+ ScriptExtensions(b, count, total) = e
in
    rows(s, e, b, count, 0, SCRIPT_DATA_WORK_BUDGET)
end
