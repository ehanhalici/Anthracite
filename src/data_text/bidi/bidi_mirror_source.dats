#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "data_text/bidi/bidi_mirror.sats"
#include "data_text/private/buf_slot.hats"
staload "data_text/unicode/unicode_sort.sats"

fn scalar_valid(cp: int):<> bool =
    cp >= 0 andalso cp < 1114112 andalso not(cp >= UNICODE_SURROGATE_START andalso cp <= 57343)

(* A row is stored at its count; the capacity covers 8 bytes for every line of
   the source (a row needs a line, so count <= position <= len): proven writes. A separator at the
   line end is a malformed row (the mirrored field after it is empty). *)
fn row{k,c:nat | 8 * (c + 1) <= k; k <= SZ_MAX}{p,f:nat | p <= f; f <= SZ_MAX}(
    source: !Buf,
    output: !BufN(k),
    start: int(p),
    finish: int(f),
    count: int(c)
):<1> [r:int | ~1 <= r; r <= c + 1] int(r) = let
    val @(cp, first_end) = text_hex_span(source, start, finish)
    val separator = text_skip_span(source, first_end, finish)
in
    if separator >= finish then
        ~1
    else let
        val paired_start = text_skip_span(source, separator + 1, finish)
        val @(mirror, position) = text_hex_span(source, paired_start, finish)
        val valid =
            scalar_valid(cp)
                andalso scalar_valid(mirror)
                andalso first_end > start
                andalso position > paired_start
                andalso buf_peek(source, separator) = CHAR_SEMICOLON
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
end

fn line{k,len,p,f,c:nat | p <= f; f <= len; c <= p; 8 * len <= k; k <= SZ_MAX}(
    len: int(len),
    source: !Buf,
    output: !BufN(k),
    p: int(p),
    finish: int(f),
    count: int(c)
):<1> [r:int | ~1 <= r; r <= f] int(r) = let
    val start = text_skip_span(source, p, finish)
in
    if start >= finish then
        count
    else if buf_peek(source, start) = CHAR_HASH then
        count
    else
        row(source, output, start, finish, count)
end

fun rows{k,len,p,c:nat | p <= len; c <= p; 8 * len <= k; k <= SZ_MAX} .<len-p>. (
    len: int(len),
    source: !Buf,
    output: !BufN(k),
    p: int(p),
    count: int(c)
):<1> [r:int | ~1 <= r; r <= len] int(r) =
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

fun unique_rows{k,n,i:nat | 8 * (i + n) <= k; k <= SZ_MAX} .<n>. (
    n: int(n),
    output: !BufN(k),
    i: int(i),
    previous: int
):<1> bool =
    if n = 0 then
        true
    else let
        val cp = bufn_get32(output, 2 * i)
    in
        igt(cp, previous) andalso unique_rows(n - 1, output, i + 1, cp)
    end

fn rejected{c:nat}(output: BufN(c)):<1> MirrorLoad = let
    val () = bufn_free(output)
in
    MirrorsRejected(@{failure = MirrorData(), cause = IngressMalformed()})
end

(* Sorted, unique rows become the indexed table: the rows were counted against the allocation. *)
fn table{k,n:nat | 8 * n <= k; k <= SZ_MAX}(rows: BufN(k), count: int(n)):<1> MirrorLoad =
    if unique_rows(count, rows, 0, ~1) then
        MirrorsLoaded(BidiMirrors(rows, count))
    else
        rejected(rows)

fn sorted{k,n:nat | 8 * n <= k; k <= SZ_MAX}(output: BufN(k), count: int(n)):<1> MirrorLoad =
    if unicode_rows_sort(output, count, 2, 0) then
        table(output, count)
    else
        rejected(output)

fn parsed{k,len:nat | 8 * len <= k; len <= SZ_MAX}(
    len: int(len),
    source: !Buf,
    output: BufN(k)
):<1> MirrorLoad = let
    val capacity = bufn_capacity(output) (* its type states the capacity is a size *)
    val [r:int] count = rows(len, source, output, 0, 0)
in
    if count < 1 then
        rejected(output)
    else
        sorted(output, count)
end

(* The one length gate of the table: 8 bytes per source byte must stay a size, so a source longer
   than SZ_MAX / 8 bytes (far above the Unicode table) is rejected as data. *)
implement bidi_mirrors_parse(source) = let
    val len = buf_len(source)
in
    if len <= SZ_MAX_VALUE / 8 then let
        val [k:int] output = alloc(8 * len)
    in
        parsed(len, source, output)
    end else
        MirrorsRejected(@{failure = MirrorData(), cause = IngressMalformed()})
end

implement bidi_mirrors_load(input) =
    case+ input of
    | ~TextFileError(e) => MirrorsRejected(@{failure = MirrorIo(), cause = e})
    | ~TextFile(source) => let
            val result = bidi_mirrors_parse(source)
            val () = buf_free(source)
        in
            result
        end
