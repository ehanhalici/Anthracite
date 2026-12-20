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
#include "data_text/private/buf_slot.hats"

(* The kind code of a row: 1 open, 2 close, ~1 for any other byte. *)
fn kind_at{p:int}(source: !Buf, p: int(p)):<1> [k:int | ~1 <= k; k <= 2] int(k) =
    case+ buf_peek(source, p) of
    | 111 => 1
    | 99 => 2
    | _ => ~1

fn scalar_valid(cp: int):<1> bool =
    cp >= 0 andalso cp < 1114112 andalso not(cp >= UNICODE_SURROGATE_START andalso cp <= 57343)

typedef ParsedRow = @{
    cp = int,
    paired = int,
    kind = int,
    valid = bool
}

val invalid_row: ParsedRow = @{cp = 0, paired = 0, kind = 0, valid = false}

(* "cp ; paired ; o|c" with optional blanks: a separator at the line end is a malformed row (the
   fields after it are empty). *)
fn parse_row{p,f:nat | p <= f; f <= SZ_MAX}(source: !Buf, p: int(p), en: int(f)):<1> ParsedRow = let
    val @(cp, first_end) = text_hex_span(source, p, en)
    val sep1 = text_skip_span(source, first_end, en)
in
    if sep1 >= en then
        invalid_row
    else let
        val paired_start = text_skip_span(source, sep1 + 1, en)
        val @(paired, paired_end) = text_hex_span(source, paired_start, en)
        val sep2 = text_skip_span(source, paired_end, en)
    in
        if sep2 >= en then
            invalid_row
        else let
            val kind = kind_at(source, text_skip_span(source, sep2 + 1, en))
            val valid =
                buf_peek(source, sep1) = CHAR_SEMICOLON
                    andalso buf_peek(source, sep2) = CHAR_SEMICOLON
                    andalso first_end > p
                    andalso paired_end > paired_start
                    andalso scalar_valid(cp)
                    andalso scalar_valid(paired)
                    andalso kind > 0
        in
            @{cp = cp, paired = paired, kind = kind, valid = valid}
        end
    end
end

(* A row is stored at its count: the capacity covers 12 bytes for every line of
   the source (a row needs a line, so count <= position <= len), hence the writes
   are proven. A row that is malformed or out of order is rejected as -1. *)
fn row{k,c:nat | 12 * (c + 1) <= k; k <= SZ_MAX}{p,f:nat | p <= f; f <= SZ_MAX}(
    source: !Buf,
    rows: !BufN(k),
    p: int(p),
    en: int(f),
    count: int(c)
):<1> [r:int | ~1 <= r; r <= c + 1] int(r) = let
    val parsed = parse_row(source, p, en)
    val previous =
        if count = 0 then
            ~1
        else
            bufn_get32(rows, 3 * (count - 1))
in
    if not(parsed.valid) orelse ile(parsed.cp, previous) then
        ~1
    else let
        val at = 3 * count
        val () = bufn_set32(rows, at, parsed.cp)
        val () = bufn_set32(rows, at + 1, parsed.paired)
        val () = bufn_set32(rows, at + 2, parsed.kind)
    in
        count + 1
    end
end

fn line{k,len,p,f,c:nat | p <= f; f <= len; c <= p; 12 * len <= k; k <= SZ_MAX}(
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

fun rows{k,len,p,c:nat | p <= len; c <= p; 12 * len <= k; k <= SZ_MAX} .<len-p>. (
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

fn pair_valid(data: !BidiBrackets, cp: int):<1> bool = let
    val first = bidi_bracket_info(data, cp)
    val second = bidi_bracket_info(data, first.paired)
in
    second.paired = cp
        andalso (bidi_bracket_is_open(first.kind) andalso bidi_bracket_is_close(second.kind)
            orelse bidi_bracket_is_close(first.kind) andalso bidi_bracket_is_open(second.kind))
end

(* Row i + n - 1 is the last one checked: the rows i.. are below the count, so each read is proven. *)
fun pairs_valid{n,i:nat | i + n <= SZ_MAX} .<n>. (
    n: int(n),
    data: !BidiBrackets,
    i: int(i)
):<1> bool =
    if n = 0 then
        true
    else let
        val+ BidiBrackets(output, count) = data
        val cp = (
            if i < count then
                bufn_get32(output, 3 * i)
            else
                ~1
        ): int
    in
        pair_valid(data, cp) andalso pairs_valid(n - 1, data, i + 1)
    end

fn rejected{c:nat}(output: BufN(c)):<1> BracketLoad = let
    val () = bufn_free(output)
in
    BracketsRejected(@{failure = BracketData(), cause = IngressMalformed()})
end

(* The rows were counted against the allocation, so the table is indexed without a re-check. *)
fn indexed{k,n:nat | 12 * n <= k; k <= SZ_MAX}(rows: BufN(k), count: int(n)):<1> BracketLoad = let
    val data = BidiBrackets(rows, count)
    val valid = pairs_valid(count, data, 0)
in
    if valid then
        BracketsLoaded(data)
    else let
        val () = bidi_brackets_dispose(data)
    in
        BracketsRejected(@{failure = BracketData(), cause = IngressMalformed()})
    end
end

fn parsed{k,len:nat | 12 * len <= k; len <= SZ_MAX}(
    len: int(len),
    source: !Buf,
    output: BufN(k)
):<1> BracketLoad = let
    val capacity = bufn_capacity(output) (* its type states the capacity is a size *)
    val [r:int] count = rows(len, source, output, 0, 0)
in
    if count < 1 then
        rejected(output)
    else
        indexed(output, count)
end

(* The one length gate of the table: 12 bytes per source byte must stay a size, so a source longer
   than SZ_MAX / 12 bytes (far above the Unicode table) is rejected as data. *)
implement bidi_brackets_parse(source) = let
    val len = buf_len(source)
in
    if len <= SZ_MAX_VALUE / 12 then let
        val [k:int] output = alloc(12 * len)
    in
        parsed(len, source, output)
    end else
        BracketsRejected(@{failure = BracketData(), cause = IngressMalformed()})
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
