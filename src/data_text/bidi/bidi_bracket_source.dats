#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/source/text_source.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
#include "data_text/private/buf_slot.hats"
#include "foundation/nat_ix.hats"

fun kind_at(source: !Buf, p: int): int =
    case+ buf_peek(source, p) of
    | 111 => 1
    | 99 => 2
    | _ => ~1

fun scalar_valid(cp: int): bool =
    ige(cp, 0)
        andalso ilt(cp, 1114112)
        andalso not(ige(cp, UNICODE_SURROGATE_START) andalso ile(cp, 57343))

typedef ParsedRow = @{
    cp = int,
    paired = int,
    kind = int,
    valid = bool
}

fun parse_row(source: !Buf, p: int, en: int): ParsedRow = let
    var next: int = p
    val cp = text_hex(source, next, en)
    val first_end = next
    val sep1 = text_skip_space(source, next, en)
    val () = next := text_skip_space(source, iadd(sep1, 1), en)
    val paired_start = next
    val paired = text_hex(source, next, en)
    val paired_end = next
    val sep2 = text_skip_space(source, next, en)
    val kind = kind_at(source, text_skip_space(source, iadd(sep2, 1), en))
    val valid =
        ieq(buf_peek(source, sep1), CHAR_SEMICOLON)
            andalso ieq(buf_peek(source, sep2), CHAR_SEMICOLON)
            andalso igt(first_end, p)
            andalso igt(paired_end, paired_start)
            andalso scalar_valid(cp)
            andalso scalar_valid(paired)
            andalso igt(kind, 0)
in
    @{cp = cp, paired = paired, kind = kind, valid = valid}
end

(* A row is stored at its count: the capacity covers 12 bytes for every line of
   the source (a row needs a line, so count <= position <= len), hence the writes
   are proven. A row that is malformed or out of order is rejected as -1. *)
fun row{k,c:nat | 12 * (c + 1) <= k}(
    source: !Buf,
    rows: !BufN(k),
    p: int,
    en: int,
    count: int(c)
): [r:int | ~1 <= r; r <= c + 1] int(r) = let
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

fun line{k,len,p,f,c:nat | p <= f; f <= len; c <= p; 12 * len <= k}(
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

fun rows{k,len,p,c:nat | p <= len; c <= p; 12 * len <= k} .<len-p>. (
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

fun pair_valid(data: !BidiBrackets, cp: int): bool = let
    val first = bidi_bracket_info(data, cp)
    val second = bidi_bracket_info(data, first.paired)
in
    ieq(second.paired, cp)
        andalso (bidi_bracket_is_open(first.kind) andalso bidi_bracket_is_close(second.kind)
            orelse bidi_bracket_is_close(first.kind) andalso bidi_bracket_is_open(second.kind))
end

fun pairs_valid{n:nat} .<n>. (n: int(n), data: !BidiBrackets, i: int): bool =
    if n = 0 then
        true
    else let
        val+ BidiBrackets(output, count) = data
        val r = airlock_int(i)
        val cp = (
            if r < 0 then
                ~1
            else if r >= count then
                ~1
            else
                bufn_get32(output, 3 * r)
        ): int
    in
        pair_valid(data, cp) andalso pairs_valid(n - 1, data, iadd(i, 1))
    end

fun rejected{c:nat}(output: BufN(c)): BracketLoad = let
    val () = bufn_free(output)
in
    BracketsRejected(@{failure = BracketData(), code = 0})
end

(* The rows were counted against the allocation, so the table is indexed without a re-check. *)
fun indexed{k,n:nat | 12 * n <= k}(rows: BufN(k), count: int(n)): BracketLoad = let
    val data = BidiBrackets(rows, count)
    val valid = pairs_valid(count, data, 0)
in
    if valid then
        BracketsLoaded(data)
    else let
        val () = bidi_brackets_dispose(data)
    in
        BracketsRejected(@{failure = BracketData(), code = 0})
    end
end

fun accept{k,len:nat | 12 * len <= k}(output: BufN(k), count: int(len)): BracketLoad =
    indexed(output, count)

fun parsed{k,len:nat | 12 * len <= k}(
    len: int(len),
    source: !Buf,
    output: BufN(k)
): BracketLoad = let
    val [r:int] count = rows(len, source, output, 0, 0)
in
    if count < 1 then
        rejected(output)
    else
        accept(output, count)
end

implement bidi_brackets_parse(source) =
    case+ nat_ix(buf_len(source)) of
    | ~None_vt() => let
            val () = println!("event=bidi_brackets_parse status=rejected reason=negative_length")
        in
            BracketsRejected(@{failure = BracketData(), code = 0})
        end
    | ~Some_vt(len) => let
            val [k:int] output = alloc(12 * len)
        in
            parsed(len, source, output)
        end

implement bidi_brackets_load(input) =
    case+ input of
    | ~TextFileError(code) => BracketsRejected(@{failure = BracketIo(), code = code})
    | ~TextFile(source) => let
            val result = bidi_brackets_parse(source)
            val () = buf_free(source)
        in
            result
        end
