#include "data_text/script/script_internal.hats"

fun search{c,n:nat | 16 + 16 * n <= c}{lo,hi:nat | lo <= hi; hi <= n} .<hi-lo>. (
    b: !BufN(c),
    count: int(n),
    cp: int,
    low: int(lo),
    high: int(hi)
): [i:int | ~1 <= i; i < n] int(i) =
    if low >= high then
        ~1
    else let
        val middle = low + (high - low) / 2
    in
        if ilt(cp, ext_row(b, count, middle, 0)) then
            search(b, count, cp, low, middle)
        else if igt(cp, ext_row(b, count, middle, 1)) then
            search(b, count, cp, middle + 1, high)
        else
            middle
    end

implement script_extensions_index(b, count, cp) = search(b, count, cp, 0, count)

implement script_set(extensions, scripts, cp) = let
    val+ ScriptExtensions(b, count, total) = extensions
    val index = script_extensions_index(b, count, cp)
    val code = @{code = property_value(scripts, cp)}
in
    if index < 0 then
        @{kind = ScriptSingleton(), script = code, offset = 0, count = 1}
    else
        @{
            kind = ScriptExplicitSet(),
            script = code,
            offset = ext_row(b, count, index, 2),
            count = ext_row(b, count, index, 3)
        }
end

fun explicit_at{c,n,m:nat | 16 + 16 * n + 4 * m <= c}(
    b: !BufN(c),
    count: int(n),
    total: int(m),
    set: ScriptSet,
    index: int
): ScriptCode = let
    val offset = airlock_int(set.offset)
    val size = airlock_int(set.count)
    val at = airlock_int(index)
in
    if offset < 0 then
        @{code = 0}
    else if size > total - offset then
        @{code = 0}
    else if at < 0 then
        @{code = 0}
    else if at >= size then
        @{code = 0}
    else
        @{code = ext_tag(b, count, total, offset + at)}
end

implement script_set_at(extensions, set, index) = let
    val+ ScriptExtensions(b, count, total) = extensions
in
    if ilt(index, 0) orelse ige(index, set.count) then
        @{code = 0}
    else
        case+ set.kind of
        | ScriptSingleton() => set.script
        | ScriptExplicitSet() => explicit_at(b, count, total, set, index)
end

fun contains{n:nat} .<n>. (
    left: int(n),
    extensions: !ScriptExtensions,
    set: ScriptSet,
    code: ScriptCode,
    index: int
): bool =
    if left = 0 then
        false
    else let
        val candidate = script_set_at(extensions, set, index)
    in
        ieq(candidate.code, code.code)
            orelse contains(left - 1, extensions, set, code, iadd(index, 1))
    end

implement script_set_contains(extensions, set, code) = let
    val n = airlock_int(set.count)
in
    if n <= 0 then
        false
    else
        contains(n, extensions, set, code, 0)
end
