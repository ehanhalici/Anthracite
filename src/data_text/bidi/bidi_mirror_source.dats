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
#include "mem_array.hats"
staload "data_text/unicode/unicode_scalar.sats"

(* A field that is a scalar (no surrogate), ~1 for any other number. *)
fn scalar_of{v:int}(cp: int(v)):<> UnicodeScalarRead =
    if cp < 0 then
        ~1
    else if cp > UNICODE_MAX_SCALAR then
        ~1
    else if cp >= UNICODE_SURROGATE_START andalso cp <= 57343 then
        ~1
    else
        cp

vtypedef Rows(l:addr,c:int) = arrayptr(MirrorRow, l, c)

fn row_get{l:addr}{k,i:nat | i < k}(rows: !Rows(l, k), i: int(i)):<> MirrorRow =
    arrayptr_get_at<MirrorRow>(rows, g1int2uint_int_size(i))

fn row_set{l:addr}{k,i:nat | i < k}(rows: !Rows(l, k), i: int(i), row: MirrorRow):<!wrt> void =
    arrayptr_set_at<MirrorRow>(rows, g1int2uint_int_size(i), row)

(* The row goes to its place among the first i rows, which ascend: the rows above it move up by one.
   The file lists its rows in order, so a row normally stays at i. false when the scalar is
   listed twice. *)
fun insert{l:addr}{k,i:nat | i < k; k <= SZ_MAX} .<i>. (
    rows: !Rows(l, k),
    i: int(i),
    row: MirrorRow
):<!wrt> bool =
    if i = 0 then let
        val () = row_set(rows, 0, row)
    in
        true
    end else let
        val before = row_get(rows, i - 1)
    in
        if before.cp < row.cp then let
            val () = row_set(rows, i, row)
        in
            true
        end else if before.cp = row.cp then
            false
        else let
            val () = row_set(rows, i, before)
        in
            insert(rows, i - 1, row)
        end
    end

(* A row is counted when it is stored; the column has a place for every byte of the source (a row
   needs a line, so count <= position <= len): proven writes. A separator at the line end is a
   malformed row (the mirrored field after it is empty). *)
fn row{l:addr}{k,c:nat | c + 1 <= k; k <= SZ_MAX}{p,f:nat | p <= f; f <= SZ_MAX}(
    source: !Buf,
    output: !Rows(l, k),
    start: int(p),
    finish: int(f),
    count: int(c)
):<1> [r:int | ~1 <= r; r <= c + 1] int(r) = let
    val @(first, first_end) = text_hex_span(source, start, finish)
    val separator = text_skip_span(source, first_end, finish)
in
    if separator >= finish then
        ~1
    else let
        val paired_start = text_skip_span(source, separator + 1, finish)
        val @(second, position) = text_hex_span(source, paired_start, finish)
        val cp = scalar_of(first)
        val mirror = scalar_of(second)
    in
        if cp < 0 then
            ~1
        else if mirror < 0 then
            ~1
        else if first_end <= start then
            ~1
        else if position <= paired_start then
            ~1
        else if buf_peek(source, separator) != CHAR_SEMICOLON then
            ~1
        else if insert(output, count, @{cp = cp, mirror = mirror}) then
            count + 1
        else
            ~1
    end
end

fn line{l:addr}{k,len,p,f,c:nat | p <= f; f <= len; c <= p; len <= k; k <= SZ_MAX}(
    len: int(len),
    source: !Buf,
    output: !Rows(l, k),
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

fun rows{l:addr}{k,len,p,c:nat | p <= len; c <= p; len <= k; k <= SZ_MAX} .<len-p>. (
    len: int(len),
    source: !Buf,
    output: !Rows(l, k),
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

fn rejected():<> MirrorLoad = MirrorsRejected(@{failure = MirrorData(), cause = IngressMalformed()})

fn parsed{len:nat | 8 * len <= SZ_MAX}(len: int(len), source: !Buf):<1> MirrorLoad = let
    val blank: MirrorRow = @{cp = 0, mirror = 0}
    val output = mem_array_make_elt<MirrorRow>(g1int2uint_int_size(len), blank)
    val count = rows(len, source, output, 0, 0)
in
    if count < 1 then let
        val () = mem_array_free<MirrorRow>(output, g1int2uint_int_size(len))
    in
        rejected()
    end else
        MirrorsLoaded(BidiMirrors(output, len, count))
end

(* The one length gate of the table: 8 bytes per source byte must stay a size, so a source longer
   than SZ_MAX / 8 bytes (far above the Unicode table) is rejected as data. *)
implement bidi_mirrors_parse(source) = let
    val len = buf_len(source)
in
    if len <= SZ_MAX_VALUE / 8 then
        parsed(len, source)
    else
        rejected()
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
