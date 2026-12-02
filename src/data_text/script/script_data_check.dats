#include "data_text/script/script_data_internal.hats"

fun scalar(s: !PropertyMap(7), e: !ScriptExtensions, cp: int): bool = let
    val set = script_set(e, s, cp)
in
    if set.script.code = SCRIPT_UNKNOWN then
        false
    else
        script_code_implicit(set.script) orelse script_set_contains(e, set, set.script)
end

(* The scalars cp..cp+left-1 of one row, all below UNICODE_SCALAR_LIMIT. *)
fun points{n,p:nat | p + n <= 1114112} .<n>. (
    left: int(n),
    s: !PropertyMap(7),
    e: !ScriptExtensions,
    cp: int(p)
): bool =
    if left = 0 then
        true
    else
        scalar(s, e, cp) andalso points(left - 1, s, e, cp + 1)

(* A row is reread from the table: the parse proved 0 <= first <= last < UNICODE_SCALAR_LIMIT
   and 0 < count <= m, but the stored words carry no range, so a row outside them answers
   ScriptDataInvalid here (no table that passed the parse has one). *)
fun rows{c,n,m:nat | c <= SZ_MAX; 16 + 16 * n + 4 * m <= c}{i:nat | i <= n}{r:nat} .<n-i>. (
    s: !PropertyMap(7),
    e: !ScriptExtensions,
    b: !BufN(c),
    count: int(n),
    total: int(m),
    index: int(i),
    remaining: int(r)
): ScriptDataStatus =
    if index >= count then
        ScriptDataReady()
    else let
        val first = ext_row(b, count, index, 0)
        and last = ext_row(b, count, index, 1)
        and tags = ext_row(b, count, index, 3)
    in
        if first < 0 then
            ScriptDataInvalid()
        else if last < first then
            ScriptDataInvalid()
        else if last >= UNICODE_SCALAR_LIMIT then
            ScriptDataInvalid()
        else if tags <= 0 then
            ScriptDataInvalid()
        else if tags > total then
            ScriptDataInvalid()
        else let
            val size = last - first + 1
            val left = script_charged(size, tags + 1, remaining)
        in
            if left < 0 then
                ScriptDataCapacity()
            else if not(points(size, s, e, first)) then
                ScriptDataInvalid()
            else
                rows(s, e, b, count, total, index + 1, left)
        end
    end

implement script_data_check(s, e) = let
    val+ ScriptExtensions(b, count, total) = e
in
    rows(s, e, b, count, total, 0, SCRIPT_DATA_WORK_BUDGET)
end
