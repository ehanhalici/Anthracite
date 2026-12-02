#include "data_text/script/script_internal.hats"

(* Tags of one row: s words from tag offset o, strictly increasing valid codes. *)
fun tags{c,n,m:nat | c <= SZ_MAX; 16 + 16 * n + 4 * m <= c}{o,s:nat | o + s <= m} .<s>. (
    left: int(s),
    b: !BufN(c),
    rows: int(n),
    total: int(m),
    at: int(o),
    previous: int
): bool =
    if left = 0 then
        true
    else let
        val code = ext_tag(b, rows, total, at)
    in
        script_code_valid(code)
            andalso not(script_code_implicit(@{code = code}))
            andalso code > previous
            andalso tags(left - 1, b, rows, total, at + 1, code)
    end

(* Row r: first > the previous last, first <= last < UNICODE_SCALAR_LIMIT, its tags start where
   the previous row's ended, and a positive tag count that stays inside the m tags. *)
fun rows
    {c,n,m:nat | c <= SZ_MAX; 16 + 16 * n + 4 * m <= c}
    {i:nat | i <= n}
    {o:nat | o <= m}
    .<n-i>.
(b: !BufN(c), count: int(n), total: int(m), index: int(i), previous: int, offset: int(o)): bool =
    if index >= count then
        offset = total
    else let
        val first = ext_row(b, count, index, 0)
        and last = ext_row(b, count, index, 1)
        and start = ext_row(b, count, index, 2)
        val size = ext_row(b, count, index, 3)
        val ordered =
            first > previous
                andalso last >= first
                andalso last < UNICODE_SCALAR_LIMIT
                andalso start = offset
    in
        if not(ordered) then
            false
        else if size <= 0 then
            false
        else if size > total - offset then
            false
        else
            tags(size, b, count, total, offset, 0)
                andalso rows(b, count, total, index + 1, last, offset + size)
    end

implement script_extensions_valid(b, count, total) = rows(b, count, total, 0, ~1, 0)
