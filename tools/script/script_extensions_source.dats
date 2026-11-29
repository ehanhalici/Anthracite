#include "script_compile_internal.hats"

fun tag_boundary{n,e,f:nat | f <= e; e <= n}(b: !BufN(n), e: int(e), finish: int(f)): bool = let
    val c = scan_byte(b, e, finish)
in
    if finish >= e then
        true
    else
        ieq(c, 32) orelse ieq(c, 9) orelse ieq(c, 35)
end

(* Each tag consumes four bytes, so the unread span e - p is the measure. *)
fun tags{n,e,p:nat | p <= e; e <= n} .<e-p>. (
    aliases: !ScriptAliases,
    b: !BufN(n),
    e: int(e),
    p: int(p),
    output: &Buf >> Buf,
    row: int,
    total: int
): int = let
    val at = scan_blank(b, e, p)
in
    if at < e then (
        if ieq(bufn_get(b, at), 35) then
            total
        else if at + 4 <= e then let
            val code = source_tag(b, e, at)
        in
            if tag_boundary(b, e, at + 4) andalso script_aliases_contains(aliases, code) then let
                val () = word_put(output, imul(total, 2), row)
                val () = word_put(output, iadd(imul(total, 2), 1), code)
            in
                tags(aliases, b, e, at + 4, output, row, iadd(total, 1))
            end else
                ~1
        end else
            ~1
    ) else
        total
end

fun append(
    rows: &Buf >> Buf,
    first: int,
    last: int,
    count: int,
    tag_first: int,
    tag_count: int
): void = let
    val at = imul(count, 4)
    val () = word_put(rows, at, first)
    val () = word_put(rows, iadd(at, 1), last)
    val () = word_put(rows, iadd(at, 2), tag_first)
in
    word_put(rows, iadd(at, 3), tag_count)
end

fun row_tags{n,e,f:nat | f <= e; e <= n}(
    aliases: !ScriptAliases,
    b: !BufN(n),
    e: int(e),
    field: int(f),
    first: int,
    last: int,
    rows: &Buf >> Buf,
    output: &Buf >> Buf,
    count: int,
    total: int
): ScriptSourceCounts = let
    val finish = tags(aliases, b, e, field, output, first, total)
    val ok = igt(finish, total)
    val () =
        if ok then
            append(rows, first, last, count, total, isub(finish, total))
        else
            ()
in
    @{valid = ok, rows = if ok then iadd(count, 1) else count, total = finish}
end

fun row{n,e,p:nat | p <= e; e <= n}(
    aliases: !ScriptAliases,
    b: !BufN(n),
    e: int(e),
    p: int(p),
    rows: &Buf >> Buf,
    output: &Buf >> Buf,
    count: int,
    total: int
): ScriptSourceCounts =
    if p >= e then
        @{valid = true, rows = count, total = total}
    else if ieq(bufn_get(b, p), 35) then
        @{valid = true, rows = count, total = total}
    else let
        val r = source_range(b, e, p)
    in
        if r.valid then
            row_tags(aliases, b, e, r.field, r.first, r.last, rows, output, count, total)
        else
            @{valid = false, rows = count, total = total}
    end

fun lines{n,m,p:nat | p <= m; m <= n} .<m-p>. (
    aliases: !ScriptAliases,
    b: !BufN(n),
    m: int(m),
    p: int(p),
    rows: &Buf >> Buf,
    output: &Buf >> Buf,
    count: int,
    total: int
): ScriptSourceCounts =
    if p < m then let
        val finish = scan_find(b, m, p, 10)
        val start = scan_blank(b, finish, p)
        val result = row(aliases, b, finish, start, rows, output, count, total)
    in
        if not(result.valid) then
            result
        else if finish < m then
            lines(aliases, b, m, finish + 1, rows, output, result.rows, result.total)
        else
            result
    end else
        @{valid = true, rows = count, total = total}

implement script_extensions_source(aliases, b, rows, tags) = let
    val m = bufn_len(b)
in
    if m > SCRIPT_TOOL_INPUT_LIMIT then
        @{valid = false, rows = 0, total = 0}
    else
        lines(aliases, b, m, 0, rows, tags, 0, 0)
end
