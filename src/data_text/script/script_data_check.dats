#include "data_text/script/script_data_internal.hats"

fn scalar(s: !PropertyMap(7), e: !ScriptExtensions, cp: UnicodeScalar):<1> bool = let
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
):<1> bool =
    if left = 0 then
        true
    else
        scalar(s, e, cp) andalso points(left - 1, s, e, cp + 1)

(* Row r of the typed table: its scalars first..last and its tag count come from the element
   type (0 <= first <= last < UNICODE_SCALAR_LIMIT, 0 < size), so the row is only charged and
   walked. *)
fun rows
    {n,m:nat | n <= SCRIPT_EXTENSIONS_ROWS_MAX; m <= SCRIPT_EXTENSIONS_TAGS_MAX}
    {i:nat | i <= n}
    {r:nat}
    {l:addr}
    .<n-i>.
(
    s: !PropertyMap(7),
    e: !ScriptExtensions,
    table: !ScriptExtensionRows(l, n, m),
    count: int(n),
    index: int(i),
    remaining: int(r)
):<1> ScriptDataStatus =
    if index >= count then
        ScriptDataReady()
    else let
        val row = ext_row{n,m}(table, index)
        val size = row.last - row.first + 1
        val left = script_charged(size, row.size + 1, remaining)
    in
        if left < 0 then
            ScriptDataCapacity()
        else if not(points(size, s, e, row.first)) then
            ScriptDataInvalid()
        else
            rows{n,m}(s, e, table, count, index + 1, left)
    end

implement script_data_check(s, e) = let
    val+ ScriptExtensions{n,m}(table, tags, count, total) = e
in
    rows{n,m}(s, e, table, count, 0, SCRIPT_DATA_WORK_BUDGET)
end
