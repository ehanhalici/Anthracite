#include "script_compile_internal.hats"
staload "os/fs_buf.sats"

(* Row i of the c-row table is words 4i..4i+3; the table was grown to 16c bytes first. *)
fun offsets{n,c,i:nat | 16 * c <= n; i <= c} .<c-i>. (
    rows: !BufN(n),
    count: int(c),
    index: int(i),
    total: int
): int =
    if index < count then let
        val size = bufn_get32(rows, 4 * index + 3)
        val () = bufn_set32(rows, 4 * index + 2, airlock_int(total))
    in
        offsets(rows, count, index + 1, total + size)
    end else
        total

fun rows_offsets{c:nat}(rows: &Buf >> Buf, count: int(c)): int = let
    val () = buf_index_var(rows)
    val () = bufn_reserve(rows, 16 * count)
    val expected = offsets(rows, count, 0, 0)
    val () = buf_unindex_var(rows)
in
    expected
end

(* Tag j of t is words 2j,2j+1 of the tag table (grown to 8t bytes) and word 4+4c+j of the output. *)
fun emit_tags{n,t,c,j:nat | 8 * t <= n; j <= t} .<t-j>. (
    tags: !BufN(n),
    total: int(t),
    count: int(c),
    index: int(j),
    output: &Buf >> Buf
): void =
    if index < total then let
        val () = word_put(output, 4 + 4 * count + index, bufn_get32(tags, 2 * index + 1))
    in
        emit_tags(tags, total, count, index + 1, output)
    end else
        ()

fun tags_emit{t,c:nat}(
    tags: &Buf >> Buf,
    total: int(t),
    count: int(c),
    output: &Buf >> Buf
): void = let
    val () = buf_index_var(tags)
    val () = bufn_reserve(tags, 8 * total)
    val () = emit_tags(tags, total, count, 0, output)
in
    buf_unindex_var(tags)
end

(* The 16 byte rows of the count rows in rows, when they fit its capacity. *)
fun append_rows{m,c:nat}(output: &Buf >> Buf, rows: !BufN(m), count: int(c)): void =
    if 16 * count <= bufn_capacity(rows) then
        buf_append_range(output, rows, 0, 16 * count)
    else
        ()

fun assembled{c,t:nat}(
    rows: &Buf >> Buf,
    tags: &Buf >> Buf,
    count: int(c),
    total: int(t)
): Buf = let
    val bytes = 16 + 16 * count + 4 * total
    var output: Buf = buf_make(bytes)
    val () = word_put(output, 0, SCRIPT_EXTENSIONS_MAGIC)
    and () = word_put(output, 1, PROPERTY_VERSION)
    val () = word_put(output, 2, count)
    and () = word_put(output, 3, total)
    val () = buf_extend(output, 16)
    val () = buf_index_var(rows)
    val () = append_rows(output, rows, count)
    val () = buf_unindex_var(rows)
    val () = tags_emit(tags, total, count, output)
    val () = buf_extend(output, 16 + 16 * count + 4 * total)
in
    output
end

(* The bytes the reader's gate accepted, written when the tag count the rows add up to is the
   header's. *)
fun accepted(out: Buf, expected: int, total: int, path: string): bool = let
    val written =
        if expected = total then
            fs_write_buf(path, out, buf_len(out)) = 1
        else
            false
    val () = buf_free(out)
in
    written
end

fun write_sorted{c,t:nat}(
    rows: &Buf >> Buf,
    tags: &Buf >> Buf,
    count: int(c),
    total: int(t),
    path: string
): bool = let
    val expected = rows_offsets(rows, count)
    val b = buf_index_open(assembled(rows, tags, count, total))
in
    case+ script_extensions_of(b) of
    | ~ScriptExtensionsRejected(e) => let
            val () = bufn_free(b)
        in
            false
        end
    | ~ScriptExtensionsAccepted(extensions) => let
            val () = script_extensions_dispose(extensions)
        in
            accepted(buf_index_close(b), expected, total, path)
        end
end

(* The tag pairs are ordered by their second word, then stably by their first. *)
fun order_tags{n:nat}(tags: !BufN(n), total: int): bool = let
    val t = airlock_int(total)
in
    if t < 0 then
        false
    else if 8 * t > bufn_capacity(tags) then
        false
    else if word_rows_sort(tags, t, 2, 1) then
        word_rows_sort(tags, t, 2, 0)
    else
        false
end

fun sort_tags(tags: &Buf >> Buf, total: int): bool = let
    val () = buf_index_var(tags)
    val ok = order_tags(tags, total)
    val () = buf_unindex_var(tags)
in
    ok
end

fun sort_indexed{n:nat}(rows: !BufN(n), count: int): bool = let
    val c = airlock_int(count)
in
    if c < 0 then
        false
    else if 16 * c > bufn_capacity(rows) then
        false
    else
        unicode_rows_sort(rows, c, 4, 0)
end

fun sort_rows(rows: &Buf >> Buf, count: int): bool = let
    val () = buf_index_var(rows)
    val ok = sort_indexed(rows, count)
    val () = buf_unindex_var(rows)
in
    ok
end

fun sort_all(rows: &Buf >> Buf, tags: &Buf >> Buf, count: int, total: int): bool =
    if sort_tags(tags, total) then
        sort_rows(rows, count)
    else
        false

implement script_extensions_write(rows, tags, count, total, path) =
    if sort_all(rows, tags, count, total) then let
        val [c:int] c = airlock_int(count)
        val [t:int] t = airlock_int(total)
    in
        if c >= 0 then (
            if t >= 0 then
                write_sorted(rows, tags, c, t, path)
            else let
                val () = println!("event=script_extensions status=rejected reason=negative_count")
            in
                false
            end
        ) else let
            val () = println!("event=script_extensions status=rejected reason=negative_count")
        in
            false
        end
    end else
        false
