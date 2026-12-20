#include "data_text/script/script_internal.hats"
#include "mem_array.hats"

vtypedef Rows(l:addr,n:int,m:int) = arrayptr(ScriptExtensionRow(m), l, n)
vtypedef Tags(l:addr,m:int) = arrayptr(ScriptTag, l, m)

(* Word readers of the file: row r field f (word 4+4r+f) and tag k (word 4+4n+k), both proven in
   range by the capacity index. *)
fn raw_row{c,n:nat | c <= SZ_MAX; 16 + 16 * n <= c}{r:nat | r < n}{f:nat | f < 4}(
    b: !BufN(c),
    count: int(n),
    r: int(r),
    f: int(f)
):<> I32 = bufn_get32(b, 4 + 4 * r + f)

fn raw_tag{c,n,m:nat | c <= SZ_MAX; 16 + 16 * n + 4 * m <= c}{k:nat | k < m}(
    b: !BufN(c),
    rows: int(n),
    total: int(m),
    k: int(k)
):<> I32 = bufn_get32(b, 4 + 4 * rows + k)

(* Tags of one row: s words from tag offset o, strictly increasing valid codes, none implicit;
   each is stored at its own place. *)
fun tags_read
    {c,n,m:nat | c <= SZ_MAX; 16 + 16 * n + 4 * m <= c}
    {o,s:nat | o + s <= m}
    {p:nat}
    {lt:addr}
    .<s>.
(
    left: int(s),
    b: !BufN(c),
    rows: int(n),
    total: int(m),
    at: int(o),
    previous: int(p),
    tags: !Tags(lt, m)
):<!wrt> bool =
    if left = 0 then
        true
    else let
        val code = raw_tag(b, rows, total, at)
    in
        if not(script_code_valid(code)) then
            false
        else if script_code_implicit(@{code = code}) then
            false
        else if code <= previous then
            false
        else let
            val () = arrayptr_set_at<ScriptTag>(tags, g1int2uint_int_size(at), code)
        in
            tags_read(left - 1, b, rows, total, at + 1, code, tags)
        end
    end

(* Row r: first > the previous last, first <= last < UNICODE_SCALAR_LIMIT, its tags start where
   the previous row's ended, and a positive tag count that stays inside the m tags. *)
fun rows_read
    {c,n,m:nat | c <= SZ_MAX; 16 + 16 * n + 4 * m <= c}
    {i:nat | i <= n}
    {o:nat | o <= m}
    {p:int | ~1 <= p}
    {lr,lt:addr}
    .<n-i>.
(
    b: !BufN(c),
    count: int(n),
    total: int(m),
    index: int(i),
    previous: int(p),
    offset: int(o),
    rows: !Rows(lr, n, m),
    tags: !Tags(lt, m)
):<!wrt> bool =
    if index >= count then
        offset = total
    else let
        val first = raw_row(b, count, index, 0)
        and last = raw_row(b, count, index, 1)
        and start = raw_row(b, count, index, 2)
        val size = raw_row(b, count, index, 3)
    in
        if first <= previous then
            false
        else if last < first then
            false
        else if last >= UNICODE_SCALAR_LIMIT then
            false
        else if start != offset then
            false
        else if size <= 0 then
            false
        else if size > total - offset then
            false
        else if not(tags_read(size, b, count, total, offset, 0, tags)) then
            false
        else let
            val row = @{first = first, last = last, start = offset, size = size}
            val () = arrayptr_set_at<ScriptExtensionRow(m)>(rows, g1int2uint_int_size(index), row)
        in
            rows_read(b, count, total, index + 1, last, offset + size, rows, tags)
        end
    end

fn rejected():<> ScriptExtensionsRead =
    ScriptExtensionsRejected(@{failure = PropertyRanges(), cause = IngressMalformed()})

(* The table without tags: rows would need a tag each, so only the empty table is one. *)
fn untagged{n:nat | n <= SCRIPT_EXTENSIONS_ROWS_MAX}(count: int(n)):<1> ScriptExtensionsRead =
    if count = 0 then let
        val rows = mem_array_make_list_vt<ScriptExtensionRow(0)>(0, list_vt_nil())
        val tags = mem_array_make_list_vt<ScriptTag>(0, list_vt_nil())
    in
        ScriptExtensionsAccepted(ScriptExtensions(rows, tags, 0, 0))
    end else
        rejected()

fn tagged
    {c,n,m:nat |
        c <= SZ_MAX;
        16 + 16 * n + 4 * m <= c;
        0 < m;
        n <= SCRIPT_EXTENSIONS_ROWS_MAX;
        m <= SCRIPT_EXTENSIONS_TAGS_MAX
    }
(b: !BufN(c), count: int(n), total: int(m)):<1> ScriptExtensionsRead = let
    val blank = @{first = 0, last = 0, start = 0, size = 1}
    val rows = mem_array_make_elt<ScriptExtensionRow(m)>(g1int2uint_int_size(count), blank)
    val tags = mem_array_make_elt<ScriptTag>(g1int2uint_int_size(total), 1)
in
    if rows_read(b, count, total, 0, ~1, 0, rows, tags) then
        ScriptExtensionsAccepted(ScriptExtensions(rows, tags, count, total))
    else let
        val () = script_extensions_release(rows, tags, count, total)
    in
        rejected()
    end
end

implement script_extensions_release{n,m}(rows, tags, count, total) = let
    val () = mem_array_free<ScriptExtensionRow(m)>(rows, g1int2uint_int_size(count))
in
    mem_array_free<ScriptTag>(tags, g1int2uint_int_size(total))
end

implement script_extensions_read(b, count, total) =
    if total = 0 then
        untagged(count)
    else
        tagged(b, count, total)
