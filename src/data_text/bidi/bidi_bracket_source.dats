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
staload "data_text/bidi/bidi_bracket_data.sats"
#include "mem_array.hats"
staload "data_text/unicode/unicode_scalar.sats"

(* The kind code of a row: 1 open, 2 close, ~1 for any other byte. *)
fn kind_at{p:int}(source: !Buf, p: int(p)):<1> [k:int | k == ~1 || k == 1 || k == 2] int(k) =
    case+ buf_peek(source, p) of
    | 111 => 1
    | 99 => 2
    | _ => ~1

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

(* A line of the file: valid tells whether it is a row; the row of an invalid one means nothing. *)
typedef ParsedRow = @{
    valid = bool,
    row = BracketRow
}

fn invalid_row():<> ParsedRow = @{valid = false, row = @{cp = 0, paired = 0, kind = 1}}

fn row_of(
    cp: UnicodeScalarRead,
    paired: UnicodeScalarRead,
    kind: [k:int | k == ~1 || k == 1 || k == 2] int(k)
):<> ParsedRow =
    if cp < 0 then
        invalid_row()
    else if paired < 0 then
        invalid_row()
    else if kind < 0 then
        invalid_row()
    else
        @{valid = true, row = @{cp = cp, paired = paired, kind = kind}}

(* "cp ; paired ; o|c" with optional blanks: a separator at the line end is a malformed row (the
   fields after it are empty). *)
fn parse_row{p,f:nat | p <= f; f <= SZ_MAX}(source: !Buf, p: int(p), en: int(f)):<1> ParsedRow = let
    val @(cp, first_end) = text_hex_span(source, p, en)
    val sep1 = text_skip_span(source, first_end, en)
in
    if sep1 >= en then
        invalid_row()
    else let
        val paired_start = text_skip_span(source, sep1 + 1, en)
        val @(paired, paired_end) = text_hex_span(source, paired_start, en)
        val sep2 = text_skip_span(source, paired_end, en)
    in
        if sep2 >= en then
            invalid_row()
        else if buf_peek(source, sep1) != CHAR_SEMICOLON then
            invalid_row()
        else if buf_peek(source, sep2) != CHAR_SEMICOLON then
            invalid_row()
        else if first_end <= p then
            invalid_row()
        else if paired_end <= paired_start then
            invalid_row()
        else
            row_of(
                scalar_of(cp),
                scalar_of(paired),
                kind_at(source, text_skip_span(source, sep2 + 1, en))
            )
    end
end

vtypedef Rows(l:addr,c:int) = arrayptr(BracketRow, l, c)

(* The scalar of the last row, ~1 before the first. *)
fn last_scalar{l:addr}{k,c:nat | c <= k}(rows: !Rows(l, k), count: int(c)):<> UnicodeScalarRead =
    if count = 0 then
        ~1
    else let
        val row = arrayptr_get_at<BracketRow>(rows, g1int2uint_int_size(count - 1))
    in
        row.cp
    end

(* A row is stored at its count: the column has a place for every byte of the source (a row needs a
   line, so count <= position <= len), hence the writes are proven. A row that is malformed or
   out of order is rejected as ~1. *)
fn row{l:addr}{k,c:nat | c + 1 <= k; k <= SZ_MAX}{p,f:nat | p <= f; f <= SZ_MAX}(
    source: !Buf,
    rows: !Rows(l, k),
    p: int(p),
    en: int(f),
    count: int(c)
):<1> [r:int | ~1 <= r; r <= c + 1] int(r) = let
    val parsed = parse_row(source, p, en)
    val next = parsed.row
in
    if not(parsed.valid) then
        ~1
    else if next.cp <= last_scalar(rows, count) then
        ~1
    else let
        val () = arrayptr_set_at<BracketRow>(rows, g1int2uint_int_size(count), next)
    in
        count + 1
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

fn pair_valid(data: !BidiBrackets, first: BracketRow):<1> bool = let
    val second = bidi_bracket_info(data, first.paired)
in
    if second.paired != first.cp then
        false
    else if first.kind = 1 then
        bidi_bracket_is_close(second.kind)
    else
        bidi_bracket_is_open(second.kind)
end

fun pairs_valid{n,i:nat | i <= n; 12 * n <= SZ_MAX} .<n-i>. (
    data: !BidiBracketsOf(n),
    n: int(n),
    i: int(i)
):<1> bool =
    if i >= n then
        true
    else let
        val first = bidi_bracket_at(data, i)
    in
        pair_valid(data, first) andalso pairs_valid(data, n, i + 1)
    end

fn rejected():<> BracketLoad =
    BracketsRejected(@{failure = BracketData(), cause = IngressMalformed()})

(* The rows were counted against the column, so the table is indexed without a re-check. *)
fn indexed{l:addr}{k,n:int | 0 < n; n <= k; 12 * k <= SZ_MAX}(
    rows: Rows(l, k),
    room: int(k),
    count: int(n)
):<1> BracketLoad = let
    val data = BidiBrackets(rows, room, count)
in
    if pairs_valid(data, count, 0) then
        BracketsLoaded(data)
    else let
        val () = bidi_brackets_dispose(data)
    in
        rejected()
    end
end

fn parsed{len:nat | 12 * len <= SZ_MAX}(len: int(len), source: !Buf):<1> BracketLoad = let
    val blank: BracketRow = @{cp = 0, paired = 0, kind = 1}
    val output = mem_array_make_elt<BracketRow>(g1int2uint_int_size(len), blank)
    val count = rows(len, source, output, 0, 0)
in
    if count < 1 then let
        val () = mem_array_free<BracketRow>(output, g1int2uint_int_size(len))
    in
        rejected()
    end else
        indexed(output, len, count)
end

(* The one length gate of the table: 12 bytes per source byte must stay a size, so a source longer
   than SZ_MAX / 12 bytes (far above the Unicode table) is rejected as data. *)
implement bidi_brackets_parse(source) = let
    val len = buf_len(source)
in
    if len <= SZ_MAX_VALUE / 12 then
        parsed(len, source)
    else
        rejected()
end

implement bidi_brackets_load(input) =
    case+ input of
    | ~TextFileError(e) => BracketsRejected(@{failure = BracketIo(), cause = e})
    | ~TextFile(source) => let
            val result = bidi_brackets_parse(source)
            val () = buf_free(source)
        in
            result
        end
