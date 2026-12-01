#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/source/text_source.sats"
staload "data_text/bidi/bidi_mirror.sats"
#include "data_text/private/buf_slot.hats"
#include "foundation/nat_ix.hats"
staload "data_text/unicode/unicode_sort.sats"

fun scalar_valid(cp: int): bool =
    ige(cp, 0)
        andalso ilt(cp, 1114112)
        andalso not(ige(cp, UNICODE_SURROGATE_START) andalso ile(cp, 57343))

(* A row is stored at its count; the capacity covers 8 bytes for every line of
   the source (a row needs a line, so count <= position <= len): proven writes. *)
fun row{k,c:nat | 8 * (c + 1) <= k}(
    source: !Buf,
    output: !BufN(k),
    start: int,
    finish: int,
    count: int(c)
): [r:int | ~1 <= r; r <= c + 1] int(r) = let
    var position: int = start
    val cp = text_hex(source, position, finish)
    val first_end = position
    val separator = text_skip_space(source, position, finish)
    val () = position := text_skip_space(source, iadd(separator, 1), finish)
    val paired_start = position
    val mirror = text_hex(source, position, finish)
    val valid =
        scalar_valid(cp)
            andalso scalar_valid(mirror)
            andalso igt(first_end, start)
            andalso igt(position, paired_start)
            andalso ieq(buf_peek(source, separator), CHAR_SEMICOLON)
in
    if not(valid) then
        ~1
    else let
        val () = bufn_set32(output, 2 * count, cp)
        val () = bufn_set32(output, 2 * count + 1, mirror)
    in
        count + 1
    end
end

fun line{k,len,p,f,c:nat | p <= f; f <= len; c <= p; 8 * len <= k}(
    len: int(len),
    source: !Buf,
    output: !BufN(k),
    p: int(p),
    finish: int(f),
    count: int(c)
): [r:int | ~1 <= r; r <= f] int(r) = let
    val start = text_skip_span(source, p, finish)
in
    if start >= finish then
        count
    else if ieq(buf_peek(source, start), CHAR_HASH) then
        count
    else
        row(source, output, start, finish, count)
end

fun rows{k,len,p,c:nat | p <= len; c <= p; 8 * len <= k} .<len-p>. (
    len: int(len),
    source: !Buf,
    output: !BufN(k),
    p: int(p),
    count: int(c)
): [r:int | ~1 <= r; r <= len] int(r) =
    if p >= len then
        count
    else let
        val finish = text_line_span(source, p, len)
        val next = line(len, source, output, p, finish, count)
    in
        if next < 0 then
            ~1
        else if finish < len then
            rows(len, source, output, finish + 1, next)
        else
            next
    end

fun unique_rows{k,n,i:nat | 8 * (i + n) <= k} .<n>. (
    n: int(n),
    output: !BufN(k),
    i: int(i),
    previous: int
): bool =
    if n = 0 then
        true
    else let
        val cp = bufn_get32(output, 2 * i)
    in
        igt(cp, previous) andalso unique_rows(n - 1, output, i + 1, cp)
    end

fun rejected{c:nat}(output: BufN(c)): MirrorLoad = let
    val () = bufn_free(output)
in
    MirrorsRejected(@{failure = MirrorData(), code = 0})
end

(* Sorted, unique rows become the indexed table (the capacity is compared once after the sort). *)
fun table{k,n:nat}(rows: BufN(k), count: int(n)): MirrorLoad =
    if bufn_capacity(rows) >= 8 * count then (
        if unique_rows(count, rows, 0, ~1) then
            MirrorsLoaded(BidiMirrors(rows, count))
        else
            rejected(rows)
    ) else
        rejected(rows)

fun sorted{k,n:nat | 8 * n <= k}(output: BufN(k), count: int(n)): MirrorLoad =
    if unicode_rows_sort(output, count, 2, 0) then
        table(output, count)
    else
        rejected(output)

fun parsed{k,len:nat | 8 * len <= k}(len: int(len), source: !Buf, output: BufN(k)): MirrorLoad = let
    val [r:int] count = rows(len, source, output, 0, 0)
in
    if count < 1 then
        rejected(output)
    else
        sorted(output, count)
end

implement bidi_mirrors_parse(source) =
    case+ nat_ix(buf_len(source)) of
    | ~None_vt() => let
            val () = println!("event=bidi_mirrors_parse status=rejected reason=negative_length")
        in
            MirrorsRejected(@{failure = MirrorData(), code = 0})
        end
    | ~Some_vt(len) => let
            val [k:int] output = alloc(8 * len)
        in
            parsed(len, source, output)
        end

implement bidi_mirrors_load(input) =
    case+ input of
    | ~TextFileError(code) => MirrorsRejected(@{failure = MirrorIo(), code = code})
    | ~TextFile(source) => let
            val result = bidi_mirrors_parse(source)
            val () = buf_free(source)
        in
            result
        end
