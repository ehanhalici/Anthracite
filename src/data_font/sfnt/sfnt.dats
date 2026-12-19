#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
staload "data_font/sfnt/sfnt.sats"
staload "foundation/arith.sats"

(* ---- checked readers of an unindexed image (consumers outside the sfnt module) ---- *)

(* The proven negation of the literal: a plain ~1 compiles to a checked operation. *)
macdef NO_WORD = arith_neg(1)

(* buf_peek answers [~1,255]: ~1 is a read outside the file. *)
fn join16{h,l:int | h >= ~1; h < 256; l >= ~1; l < 256}(
    hi: int(h),
    lo: int(l)
):<> [r:int | r >= ~1; r <= 65535] int(r) =
    if hi < 0 then
        NO_WORD
    else if lo < 0 then
        NO_WORD
    else
        arith_add(arith_mul(hi, 256), lo)

(* The byte after p; p = I32_MAX has none (it is outside the file, like any read past it). *)
fn peek_next{p:int}(b: !Buf, p: int(p)):<1> [v:int | v >= ~1; v < 256] int(v) =
    if p < 2147483647 then
        buf_peek(b, arith_add(p, 1))
    else
        NO_WORD

fn be16_at{p:int}(b: !Buf, p: int(p)):<1> [r:int | r >= ~1; r <= 65535] int(r) =
    join16(buf_peek(b, p), peek_next(b, p))

(* The word two bytes on; past I32_MAX it is outside the file, and so is the word at p (hi is
   then ~1 and this is not reached). *)
fn be16_at_next2{p:int}(b: !Buf, p: int(p)):<1> [r:int | r >= ~1; r <= 65535] int(r) =
    if p < 2147483646 then
        be16_at(b, arith_add(p, 2))
    else
        NO_WORD

(* The raw offset from outside enters typed code here, once (any int is a 32-bit int). *)
implement sfnt_be16(b, p) = be16_at(b, int_of_llint(llint_of_any_int(p)))

implement sfnt_be32(b, p0) = let
    val p = int_of_llint(llint_of_any_int(p0))
    val hi = be16_at(b, p)
in
    if hi < 0 then
        NO_WORD
    else if hi > 32767 then
        NO_WORD
    else let
        val lo = be16_at_next2(b, p)
    in
        if lo < 0 then
            NO_WORD
        else
            arith_add(arith_mul(hi, 65536), lo)
    end
end

(* The proven readers for a caller that carries no bound on the image: the capacity read states
   n <= SZ_MAX, so the offsets o + 1 and o + 2 are proven sums; the values are proven. *)
implement sfnt_u16(b, o) = let
    val cap = bufn_capacity(b)
in
    arith_add(arith_mul(bufn_get(b, o), BYTE_RADIX), bufn_get(b, arith_add(o, 1)))
end

implement sfnt_s16(b, o) = let
    val v = sfnt_u16(b, o)
in
    if v >= WORD16_SIGN_BIT then
        arith_sub(v, WORD16_MODULUS)
    else
        v
end

implement sfnt_u32(b, o) = let
    val cap = bufn_capacity(b)
    val hi = sfnt_u16(b, o)
in
    if hi >= WORD16_SIGN_BIT then
        NO_WORD
    else
        arith_add(arith_mul(hi, WORD16_MODULUS), sfnt_u16(b, arith_add(o, 2)))
end

(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). The readers
   above are the one part of the file that is not strict: sfnt_be16 and sfnt_be32 take a plain int
   offset that no proof can bound (their last caller is the conformance fixture), and sfnt_u16,
   sfnt_s16 and sfnt_u32 serve the callers whose image index carries no SZ_MAX bound; both groups go
   with those callers. The module's own code reads through the proven twins below. *)
#include "foundation/arith_strict.hats"
#include "mem_array.hats"

(* ---- proven readers of the indexed image ---- *)

implement sfnt_u16_at(b, o) = bufn_get(b, o) * BYTE_RADIX + bufn_get(b, o + 1)

implement sfnt_s16_at(b, o) = let
    val v = sfnt_u16_at(b, o)
in
    if v >= WORD16_SIGN_BIT then
        v - WORD16_MODULUS
    else
        v
end

implement sfnt_u32_at(b, o) = let
    val hi = sfnt_u16_at(b, o)
in
    if hi >= WORD16_SIGN_BIT then
        ~1
    else
        hi * WORD16_MODULUS + sfnt_u16_at(b, o + 2)
end

(* Encode the four ASCII bytes in network order without an opaque decimal tag. The characters are
   literals, so the word is a typed constant: the first byte below 128 keeps it a natural. *)
fn table_tag{a,b,c,d:nat | a < 128; b < 256; c < 256; d < 256}(
    a: char(a),
    b: char(b),
    c: char(c),
    d: char(d)
):<> [t:nat] int(t) =
    ((char2int1(a) * BYTE_RADIX + char2int1(b)) * BYTE_RADIX + char2int1(c)) * BYTE_RADIX
        + char2int1(d)

fn table_code_raw(t: SfntTable):<> [c:nat] int(c) =
    case+ t of
    | TableHead() => table_tag('h', 'e', 'a', 'd')
    | TableHhea() => table_tag('h', 'h', 'e', 'a')
    | TableMaxp() => table_tag('m', 'a', 'x', 'p')
    | TableCmap() => table_tag('c', 'm', 'a', 'p')
    | TableLoca() => table_tag('l', 'o', 'c', 'a')
    | TableGlyf() => table_tag('g', 'l', 'y', 'f')
    | TableHmtx() => table_tag('h', 'm', 't', 'x')
    | TableKern() => table_tag('k', 'e', 'r', 'n')
    | TableGsub() => table_tag('G', 'S', 'U', 'B')
    | TableGpos() => table_tag('G', 'P', 'O', 'S')
    | TableGdef() => table_tag('G', 'D', 'E', 'F')
    | TableCff() => table_tag('C', 'F', 'F', ' ')

implement sfnt_table_code(t) = table_code_raw(t)

(* ---- the directory, proven once ---- *)

fn slot_none{m:nat}():<> SfntSlotOf(m) = @{present = false, offset = 0, length = 0}

(* The tables of one directory, each span proven inside the image of m bytes. *)
typedef SfntDirOf(m:int) = @{
    head = SfntSlotOf(m),
    hhea = SfntSlotOf(m),
    maxp = SfntSlotOf(m),
    cmap = SfntSlotOf(m),
    loca = SfntSlotOf(m),
    glyf = SfntSlotOf(m),
    hmtx = SfntSlotOf(m),
    kern = SfntSlotOf(m),
    gsub = SfntSlotOf(m),
    gpos = SfntSlotOf(m),
    gdef = SfntSlotOf(m),
    cff = SfntSlotOf(m)
}

fn dir_empty{m:nat}():<> SfntDirOf(m) =
    @{
        head = slot_none{m}(),
        hhea = slot_none{m}(),
        maxp = slot_none{m}(),
        cmap = slot_none{m}(),
        loca = slot_none{m}(),
        glyf = slot_none{m}(),
        hmtx = slot_none{m}(),
        kern = slot_none{m}(),
        gsub = slot_none{m}(),
        gpos = slot_none{m}(),
        gdef = slot_none{m}(),
        cff = slot_none{m}()
    }

(* A record whose tag names a table the reader uses keeps its span; any other tag is
   validated like every record but not kept. *)
fn dir_capture{m:nat}(dir: &SfntDirOf(m) >> _, tag: int, slot: SfntSlotOf(m)):<1> void =
    if ieq(tag, table_tag('h', 'e', 'a', 'd')) then
        dir.head := slot
    else if ieq(tag, table_tag('h', 'h', 'e', 'a')) then
        dir.hhea := slot
    else if ieq(tag, table_tag('m', 'a', 'x', 'p')) then
        dir.maxp := slot
    else if ieq(tag, table_tag('c', 'm', 'a', 'p')) then
        dir.cmap := slot
    else if ieq(tag, table_tag('l', 'o', 'c', 'a')) then
        dir.loca := slot
    else if ieq(tag, table_tag('g', 'l', 'y', 'f')) then
        dir.glyf := slot
    else if ieq(tag, table_tag('h', 'm', 't', 'x')) then
        dir.hmtx := slot
    else if ieq(tag, table_tag('k', 'e', 'r', 'n')) then
        dir.kern := slot
    else if ieq(tag, table_tag('G', 'S', 'U', 'B')) then
        dir.gsub := slot
    else if ieq(tag, table_tag('G', 'P', 'O', 'S')) then
        dir.gpos := slot
    else if ieq(tag, table_tag('G', 'D', 'E', 'F')) then
        dir.gdef := slot
    else if ieq(tag, table_tag('C', 'F', 'F', ' ')) then
        dir.cff := slot
    else
        ()

(* A table span as stored for the overlap sort: its offset and length, whose sum is inside the
   file (directory_pass proved it before writing the pair). *)
typedef SpanPair = [o,l:nat | o + l <= SZ_MAX] @{
    off = int(o),
    len = int(l)
}

(* Record i of t at p (r = t - i records left, all inside the image): tag order, offset
   floor and alignment, the span inside the file and outside the directory. The span is
   proven here, once; its offset and length are kept as pair i for the overlap sort. *)
fun directory_pass
    {n,m,p,r,i,t:nat | m <= n; m <= SZ_MAX; p + 16 * r <= m; i + r == t; t <= SZ_MAX; n <= SZ_MAX}
    {la:addr}
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    len: int(m),
    p: int(p),
    i: int(i),
    count: int(t),
    pairs: !arrayptr(SpanPair, la, t),
    previous: int,
    floor: int,
    dir_off: int,
    dir_end: int,
    dir: &SfntDirOf(m) >> _
):<1> bool =
    if r = 0 then
        true
    else let
        val tag = sfnt_u32_at(b, p)
        val off = sfnt_u32_at(b, p + 8)
        val length = sfnt_u32_at(b, p + 12)
    in
        if ile(tag, previous) then
            false
        else if off < 0 then
            false
        else if ilt(off, floor) then
            false
        else if off % 4 <> 0 then
            false
        else if length < 0 then
            false
        else if length > len - off then
            false
        else if not(off >= dir_end orelse off + length <= dir_off) then
            false
        else let
            val slot: SfntSlotOf(m) = @{present = true, offset = off, length = length}
            val () = dir_capture{m}(dir, tag, slot)
            val () = arrayptr_set_at<SpanPair>(pairs, i2sz(i), @{off = off, len = length})
        in
            directory_pass(
                r - 1,
                b,
                len,
                p + 16,
                i + 1,
                count,
                pairs,
                tag,
                floor,
                dir_off,
                dir_end,
                dir
            )
        end
    end

(* ---- table overlap: a radix sort of the (offset, length) pairs by offset ---- *)

(* A cursor of the counting sort over n pairs: a bucket count or a start / next slot, never
   past n. *)
typedef Cursor(n:int) = [v:nat | v <= n] int(v)

(* a + b when it is at most n, else ~1. The one place the counting-sort bound is checked: the
   counts of the 256 buckets add up to the n pairs (each pair is counted once, in the bucket of
   its digit), so no sum below ever passes n and ~1 is not reached by a sorted input; the type
   cannot carry the sum of 256 mutable counters, so this test states it. *)
typedef WithinSum(a:int,b:int,n:int) =
    [s:int | (s == ~1 && n < a + b) || (s == a + b && s <= n)] int(s)

fn add_within{n,a,b:nat | a <= n; b <= SZ_MAX; n <= SZ_MAX}(
    a: int(a),
    b: int(b),
    n: int(n)
):<> WithinSum(a, b, n) = let
    val s = a + b
in
    if s <= n then s else ~1
end

(* Byte `place` (0 the least significant) of an offset, a bucket index. *)
fn radix_digit{o,p:nat | p < 4}(off: int(o), place: int(p)):<> [k:nat | k < 256] int(k) =
    if place = 0 then
        off % 256
    else if place = 1 then
        (off / 256) % 256
    else if place = 2 then
        (off / 65536) % 256
    else
        (off / 16777216) % 256

(* The cursor of bucket k, advanced by one: the slot it was at, below n; ~1 when it would pass n. *)
fn cursor_take{n,k:nat | k < 256; n <= SZ_MAX}{l:addr}(
    counts: !arrayptr(Cursor(n), l, 256),
    k: int(k),
    n: int(n)
):<!wrt> [at:int | ~1 <= at; at < n] int(at) = let
    val at = arrayptr_get_at<Cursor(n)>(counts, i2sz(k))
    val s = add_within(at, 1, n)
in
    if s < 0 then
        ~1
    else let
        val () = arrayptr_set_at<Cursor(n)>(counts, i2sz(k), s)
    in
        at
    end
end

(* Each pair of the input counted into the bucket of its digit; false only when cursor_take
   refuses (never for n pairs, see add_within). *)
fun radix_count{l1,l2:addr}{n,i,r:nat | i + r == n; n <= SZ_MAX}{d:nat | d < 4} .<r>. (
    r: int(r),
    pairs: !arrayptr(SpanPair, l1, n),
    count: int(n),
    counts: !arrayptr(Cursor(n), l2, 256),
    i: int(i),
    place: int(d)
):<!wrt> bool =
    if r = 0 then
        true
    else let
        val pair = arrayptr_get_at<SpanPair>(pairs, i2sz(i))
        val k = radix_digit(pair.off, place)
    in
        if cursor_take(counts, k, count) < 0 then
            false
        else
            radix_count(r - 1, pairs, count, counts, i + 1, place)
    end

(* Counts to start slots: bucket i starts where the buckets before it end. *)
fun radix_prefix{l:addr}{n,i,r:nat | i + r == 256; n <= SZ_MAX} .<r>. (
    r: int(r),
    counts: !arrayptr(Cursor(n), l, 256),
    count: int(n),
    i: int(i),
    total: Cursor(n)
):<!wrt> bool =
    if r = 0 then
        true
    else let
        val bucket = arrayptr_get_at<Cursor(n)>(counts, i2sz(i))
        val () = arrayptr_set_at<Cursor(n)>(counts, i2sz(i), total)
        val next = add_within(total, bucket, count)
    in
        if next < 0 then
            false
        else
            radix_prefix(r - 1, counts, count, i + 1, next)
    end

(* Each pair of the input to the next slot of its bucket; false only when cursor_take refuses. *)
fun radix_scatter{l1,l2,l3:addr}{n,i,r:nat | i + r == n; n <= SZ_MAX}{d:nat | d < 4} .<r>. (
    r: int(r),
    input: !arrayptr(SpanPair, l1, n),
    output: !arrayptr(SpanPair, l2, n),
    count: int(n),
    counts: !arrayptr(Cursor(n), l3, 256),
    i: int(i),
    place: int(d)
):<!wrt> bool =
    if r = 0 then
        true
    else let
        val pair = arrayptr_get_at<SpanPair>(input, i2sz(i))
        val k = radix_digit(pair.off, place)
        val at = cursor_take(counts, k, count)
    in
        if at < 0 then
            false
        else let
            val () = arrayptr_set_at<SpanPair>(output, i2sz(at), pair)
        in
            radix_scatter(r - 1, input, output, count, counts, i + 1, place)
        end
    end

fun counts_zero{l:addr}{n,i,r:nat | i + r == 256; n <= SZ_MAX} .<r>. (
    r: int(r),
    counts: !arrayptr(Cursor(n), l, 256),
    count: int(n),
    i: int(i)
):<!wrt> void =
    if r = 0 then
        ()
    else let
        val () = arrayptr_set_at<Cursor(n)>(counts, i2sz(i), 0)
    in
        counts_zero(r - 1, counts, count, i + 1)
    end

(* One stable counting pass on the byte `place` of the offsets, input to output. *)
fn radix_pass{l1,l2,l3:addr}{n:nat | n <= SZ_MAX}{d:nat | d < 4}(
    input: !arrayptr(SpanPair, l1, n),
    output: !arrayptr(SpanPair, l2, n),
    counts: !arrayptr(Cursor(n), l3, 256),
    count: int(n),
    place: int(d)
):<!wrt> bool = let
    val () = counts_zero(256, counts, count, 0)
in
    if not(radix_count(count, input, count, counts, 0, place)) then
        false
    else if radix_prefix(256, counts, count, 0, 0) then
        radix_scatter(count, input, output, count, counts, 0, place)
    else
        false
end

(* The four digits of a 32-bit offset, least significant first; the sorted pairs end in pairs
   (an even number of passes). *)
fn radix_passes{l1,l2,l3:addr}{n:nat | n <= SZ_MAX}(
    pairs: !arrayptr(SpanPair, l1, n),
    scratch: !arrayptr(SpanPair, l2, n),
    counts: !arrayptr(Cursor(n), l3, 256),
    count: int(n)
):<!wrt> bool =
    if not(radix_pass(pairs, scratch, counts, count, 0)) then
        false
    else if not(radix_pass(scratch, pairs, counts, count, 1)) then
        false
    else if not(radix_pass(pairs, scratch, counts, count, 2)) then
        false
    else
        radix_pass(scratch, pairs, counts, count, 3)

fun disjoint_ranges{l:addr}{n,i,r:nat | i + r == n; n <= SZ_MAX} .<r>. (
    r: int(r),
    sorted: !arrayptr(SpanPair, l, n),
    count: int(n),
    i: int(i),
    previous_end: int
):<> bool =
    if r = 0 then
        true
    else let
        val pair = arrayptr_get_at<SpanPair>(sorted, i2sz(i))
    in
        if pair.len = 0 then
            disjoint_ranges(r - 1, sorted, count, i + 1, previous_end)
        else if pair.off < previous_end then
            false
        else
            disjoint_ranges(r - 1, sorted, count, i + 1, pair.off + pair.len)
    end

fn sort_disjoint{l1,l2,l3:addr}{t:nat | t <= SZ_MAX}(
    pairs: !arrayptr(SpanPair, l1, t),
    scratch: !arrayptr(SpanPair, l2, t),
    counts: !arrayptr(Cursor(t), l3, 256),
    t: int(t)
):<!wrt> bool =
    if radix_passes(pairs, scratch, counts, t) then
        disjoint_ranges(t, pairs, t, 0, 0)
    else
        false

(* The t records at d+12: every span valid (kept in dir) and no two non-empty spans overlap. *)
fn directory_scan{n,m,d,t:nat | m <= n; m <= SZ_MAX; t <= 65535; d + 12 + 16 * t <= m; n <= SZ_MAX}(
    b: !BufN(n),
    len: int(m),
    d: int(d),
    t: int(t),
    floor: int,
    dir: &SfntDirOf(m) >> _
):<1> bool =
    if t = 0 then
        false
    else let
        val none: SpanPair = @{off = 0, len = 0}
        val pairs = mem_array_make_elt<SpanPair>(i2sz(t), none)
        val scratch = mem_array_make_elt<SpanPair>(i2sz(t), none)
        val counts = mem_array_make_elt<Cursor(t)>(i2sz(256), 0)
        val valid =
            directory_pass(t, b, len, d + 12, 0, t, pairs, 0, floor, d, d + 12 + 16 * t, dir)
        val sorted = sort_disjoint(pairs, scratch, counts, t)
        val () = mem_array_free<SpanPair>(pairs, i2sz(t))
        val () = mem_array_free<SpanPair>(scratch, i2sz(t))
        val () = mem_array_free<Cursor(t)>(counts, i2sz(256))
    in
        valid andalso sorted
    end

fn sfnt_container_valid(ver: int):<1> bool =
    ieq(ver, WORD16_MODULUS)
        orelse ieq(ver, 1953658213)
        orelse ieq(ver, table_tag('O', 'T', 'T', 'O'))

fn outline_kind_of(ver: int):<1> SfntOutlineKind =
    if ieq(ver, table_tag('O', 'T', 'T', 'O')) then
        OutlineCff()
    else
        OutlineTrueType()

#include "data_font/sfnt/private/cff_parse.hats"

(* ---- glyph locations ---- *)

implement sfnt_loca_free(loca) =
    case+ loca of
    | ~SfntNoLoca() => ()
    | ~SfntLocaOf{m,go,c}{l}(image, glyf, spans, count) =>
        mem_array_free<SfntSpanOf(m)>(spans, i2sz(count))

(* Entry i + 1 of a long loca (4-byte entries), read once: not before the entry ahead of it and
   inside glyf, it ends glyph i, whose span is written. false: the entry is no location. *)
fun loca_long_spans
    {n,m:nat | n <= SZ_MAX; m <= SZ_MAX}
    {lo,go,gl,g,i,r,p:nat | lo + 4 * (g + 1) <= n; go + gl <= m; i + r == g; p <= gl}
    {l:addr}
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    lo: int(lo),
    i: int(i),
    previous: int(p),
    glyf: int(go),
    limit: int(gl),
    spans: !arrayptr(SfntSpanOf(m), l, g)
):<!wrt> bool =
    if r = 0 then
        true
    else let
        val at = sfnt_u32_at(b, lo + 4 * i + 4)
    in
        if at < previous then
            false
        else if at > limit then
            false
        else let
            val () = arrayptr_set_at<SfntSpanOf(m)>(
                spans,
                i2sz(i),
                @{offset = glyf + previous, length = at - previous}
            )
        in
            loca_long_spans{n,m}(r - 1, b, lo, i + 1, at, glyf, limit, spans)
        end
    end

(* The same over a short loca (2-byte entries, the offset divided by 2). *)
fun loca_short_spans
    {n,m:nat | n <= SZ_MAX; m <= SZ_MAX}
    {lo,go,gl,g,i,r,p:nat | lo + 2 * (g + 1) <= n; go + gl <= m; i + r == g; p <= gl}
    {l:addr}
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    lo: int(lo),
    i: int(i),
    previous: int(p),
    glyf: int(go),
    limit: int(gl),
    spans: !arrayptr(SfntSpanOf(m), l, g)
):<!wrt> bool =
    if r = 0 then
        true
    else let
        val at = sfnt_u16_at(b, lo + 2 * i + 2) * 2
    in
        if at < previous then
            false
        else if at > limit then
            false
        else let
            val () = arrayptr_set_at<SfntSpanOf(m)>(
                spans,
                i2sz(i),
                @{offset = glyf + previous, length = at - previous}
            )
        in
            loca_short_spans{n,m}(r - 1, b, lo, i + 1, at, glyf, limit, spans)
        end
    end

(* The glyph spans of a long loca whose first entry is inside glyf; false: not a usable loca. *)
fn loca_long_decode
    {n,m,lo,go,gl,g:nat | lo + 4 * (g + 1) <= n; go + gl <= m; n <= SZ_MAX; m <= SZ_MAX}
(
    b: !BufN(n),
    m: int(m),
    lo: int(lo),
    glyf: int(go),
    limit: int(gl),
    glyphs: int(g),
    loca: &SfntLoca >> _
):<1> bool = let
    val first = sfnt_u32_at(b, lo)
in
    if first < 0 then
        false
    else if first > limit then
        false
    else let
        val spans = mem_array_make_elt<SfntSpanOf(m)>(i2sz(glyphs), @{offset = glyf, length = 0})
        val valid = loca_long_spans{n,m}(glyphs, b, lo, 0, first, glyf, limit, spans)
        val () = sfnt_loca_free(loca)
        val () = loca := SfntLocaOf(m, glyf, spans, glyphs)
    in
        valid
    end
end

fn loca_short_decode
    {n,m,lo,go,gl,g:nat | lo + 2 * (g + 1) <= n; go + gl <= m; n <= SZ_MAX; m <= SZ_MAX}
(
    b: !BufN(n),
    m: int(m),
    lo: int(lo),
    glyf: int(go),
    limit: int(gl),
    glyphs: int(g),
    loca: &SfntLoca >> _
):<1> bool = let
    val first = sfnt_u16_at(b, lo) * 2
in
    if first > limit then
        false
    else let
        val spans = mem_array_make_elt<SfntSpanOf(m)>(i2sz(glyphs), @{offset = glyf, length = 0})
        val valid = loca_short_spans{n,m}(glyphs, b, lo, 0, first, glyf, limit, spans)
        val () = sfnt_loca_free(loca)
        val () = loca := SfntLocaOf(m, glyf, spans, glyphs)
    in
        valid
    end
end

(* ---- the character map ---- *)

fn cmap_encoding_score(platform: int, encoding: int, format: int):<1> int =
    if ieq(format, 12) then (
        if ieq(platform, 3) andalso ieq(encoding, 10) then
            4
        else if ieq(platform, 0) andalso ieq(encoding, 4) then
            3
        else
            0
    ) else if ieq(format, 4) then (
        if ieq(platform, 3) andalso ieq(encoding, 1) then
            2
        else if ieq(platform, 0) andalso ile(encoding, 3) then
            1
        else
            0
    ) else
        0

(* A candidate subtable, its span proven inside the image; score ~1 rejects the cmap. *)
typedef CmapCandidate(m:int) = [o,l:nat | o + l <= m] @{
    offset = int(o),
    length = int(l),
    format = int,
    score = int
}

fn cmap_candidate_at
    {n,m:nat | m <= n; n <= SZ_MAX}
    {c,cl,p:nat | c + cl <= m; c + 4 <= p; p + 8 <= c + cl}
(b: !BufN(n), c: int(c), cl: int(cl), p: int(p)):<1> CmapCandidate(m) = let
    val off = sfnt_u32_at(b, p + 4)
    val bad: CmapCandidate(m) = @{offset = c, length = 0, format = 0, score = ~1}
in
    if off < 0 then
        bad
    else if off > cl - 4 then
        bad
    else let
        val at = c + off
        val fmt = sfnt_u16_at(b, at)
        val len = (
            if fmt <> 12 then
                sfnt_u16_at(b, at + 2)
            else if off <= cl - 16 then
                sfnt_u32_at(b, at + 4)
            else
                sfnt_u16_at(b, at + 2)
        ): [r:int | r >= ~1] int(r)
    in
        if len < 0 then
            bad
        else if len > cl - off then
            bad
        else
            @{
                offset = at,
                length = len,
                format = fmt,
                score = cmap_encoding_score(sfnt_u16_at(b, p), sfnt_u16_at(b, p + 2), fmt)
            }
    end
end

fun cmap_choose
    {n,m:nat | m <= n; n <= SZ_MAX}
    {c,cl,p,r:nat | c + cl <= m; c + 4 <= p; p + 8 * r <= c + cl}
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    c: int(c),
    cl: int(cl),
    p: int(p),
    best: CmapCandidate(m)
):<1> CmapCandidate(m) =
    if r = 0 then
        best
    else let
        val candidate = cmap_candidate_at{n,m}(b, c, cl, p)
    in
        if ilt(candidate.score, 0) then
            candidate
        else
            cmap_choose{n,m}(
                r - 1,
                b,
                c,
                cl,
                p + 8,
                if igt(candidate.score, best.score) then
                    candidate
                else
                    best
            )
    end

fn cmap_selection{n,m:nat | m <= n; n <= SZ_MAX}{c,cl:nat | c + cl <= m; 4 <= cl}(
    b: !BufN(n),
    c: int(c),
    cl: int(cl)
):<1> CmapCandidate(m) = let
    val k = sfnt_u16_at(b, c + 2)
    val none: CmapCandidate(m) = @{offset = c, length = cl, format = 0, score = 0}
in
    if ine(sfnt_u16_at(b, c), 0) then
        none
    else if 4 + 8 * k > cl then
        none
    else
        cmap_choose{n,m}(k, b, c, cl, c + 4, none)
end

(* Format 4 glyph ids: the glyph word of code k of a segment is read at q + 2k, proven
   inside the subtable by the one span check of the segment. *)
fun cmap4_range_codes
    {n,o,q,k,r,dl,g:nat | o + q + 2 * (k + r) <= n; dl <= 65535; g <= 65535; n <= SZ_MAX}
    .<r>.
(r: int(r), b: !BufN(n), o: int(o), q: int(q), k: int(k), delta: int(dl), glyphs: int(g)):<1> bool =
    if r = 0 then
        true
    else let
        val word = sfnt_u16_at(b, o + q + 2 * k)
        val gid =
            if word = 0 then
                0
            else
                (word + delta) % WORD16_MODULUS
    in
        if ige(gid, glyphs) then
            false
        else
            cmap4_range_codes(r - 1, b, o, q, k + 1, delta, glyphs)
    end

fun cmap4_delta_codes{r,c,dl,g:nat | c + r <= 65536; dl <= 65535; g <= 65535} .<r>. (
    r: int(r),
    cp: int(c),
    delta: int(dl),
    glyphs: int(g)
):<> bool =
    if r = 0 then
        true
    else if (cp + delta) % WORD16_MODULUS >= glyphs then
        false
    else
        cmap4_delta_codes(r - 1, cp + 1, delta, glyphs)

fn cmap4_segment_valid
    {n,o,l,s,i,g:nat | o + l <= n; 16 + 8 * s <= l; i < s; g <= 65535; n <= SZ_MAX}
(
    b: !BufN(n),
    o: int(o),
    l: int(l),
    s: int(s),
    i: int(i),
    previous: int,
    glyphs: int(g)
):<1> bool = let
    val finish = sfnt_u16_at(b, o + 14 + 2 * i)
    val start = sfnt_u16_at(b, o + 16 + 2 * (s + i))
    val delta = sfnt_u16_at(b, o + 16 + 2 * (2 * s + i))
    val at = 16 + 2 * (3 * s + i)
    val range = sfnt_u16_at(b, o + at)
in
    if not(igt(start, previous)) then
        false
    else if finish < start then
        false
    else if range = 0 then
        cmap4_delta_codes(finish - start + 1, start, delta, glyphs)
    else if range % 2 <> 0 then
        false
    else if at + range < 16 + 8 * s then
        false
    else if at + range + 2 * (finish - start + 1) > l then
        false
    else
        cmap4_range_codes(finish - start + 1, b, o, at + range, 0, delta, glyphs)
end

fun cmap4_segments
    {n,o,l,s,i,r,g:nat | o + l <= n; 16 + 8 * s <= l; i + r == s; g <= 65535; n <= SZ_MAX}
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    o: int(o),
    l: int(l),
    s: int(s),
    i: int(i),
    previous: int,
    glyphs: int(g)
):<1> bool =
    if r = 0 then
        ieq(previous, WORD16_MAX_VALUE)
    else if not(cmap4_segment_valid(b, o, l, s, i, previous, glyphs)) then
        false
    else
        cmap4_segments(r - 1, b, o, l, s, i + 1, sfnt_u16_at(b, o + 14 + 2 * i), glyphs)

fun cmap12_groups{n,p,r,g:nat | p + 12 * r <= n; g <= 65535; n <= SZ_MAX} .<r>. (
    r: int(r),
    b: !BufN(n),
    p: int(p),
    previous: int,
    glyphs: int(g)
):<1> bool =
    if r = 0 then
        true
    else let
        val start = sfnt_u32_at(b, p)
        val finish = sfnt_u32_at(b, p + 4)
        val gid = sfnt_u32_at(b, p + 8)
    in
        if ile(start, previous) then
            false
        else if finish < start then
            false
        else if finish > UNICODE_MAX_SCALAR then
            false
        else if gid < 0 then
            false
        else if gid >= glyphs then
            false
        else if finish - start >= glyphs - gid then
            false
        else
            cmap12_groups(r - 1, b, p + 12, finish, glyphs)
    end

(* The selected subtable validated and typed: None when it is not a usable cmap. *)
fn character_map{n,m,g:nat | m <= n; g <= 65535; n <= SZ_MAX}(
    b: !BufN(n),
    selected: CmapCandidate(m),
    glyphs: int(g)
):<1> Option_vt(SfntCmapOf(m)) = let
    val o = selected.offset
    val l = selected.length
in
    if ile(selected.score, 0) then
        None_vt()
    else if l < 16 then
        None_vt()
    else if ieq(selected.format, 4) then let
        val doubled = sfnt_u16_at(b, o + 6)
        val s = half(doubled)
    in
        if s <= 0 then
            None_vt() (* no segments is not a cmap *)
        else if ine(doubled, 2 * s) then
            None_vt()
        else if 16 + 8 * s > l then
            None_vt()
        else if ine(sfnt_u16_at(b, o + 14 + 2 * s), 0) then
            None_vt()
        else if not(cmap4_segments(s, b, o, l, s, 0, ~1, glyphs)) then
            None_vt()
        else
            Some_vt(@{kind = CmapSegmented(), offset = o, length = l, segs = s, groups = 0})
    end else if ieq(selected.format, 12) then let
        val g = sfnt_u32_at(b, o + 12)
    in
        if g < 0 then
            None_vt() (* a count beyond the signed domain *)
        else if ine(sfnt_u16_at(b, o + 2), 0) then
            None_vt()
        else if g > (l - 16) / 12 then
            None_vt() (* keeps 12*g below the signed limit *)
        else if 16 + 12 * g > l then
            None_vt()
        else if not(cmap12_groups(g, b, o + 16, ~1, glyphs)) then
            None_vt()
        else
            Some_vt(@{kind = CmapGrouped(), offset = o, length = l, segs = 0, groups = g})
    end else
        None_vt()
end

(* ---- the face ---- *)

fn maxp_version_ok(ver: int, outline: SfntOutlineKind):<1> bool =
    case+ outline of
    | OutlineTrueType() => ieq(ver, WORD16_MODULUS)
    | OutlineCff() => ieq(ver, 20480)

fn outline_tables_present{m:nat}(dir: SfntDirOf(m), outline: SfntOutlineKind):<> bool =
    case+ outline of
    | OutlineTrueType() =>
        dir.maxp.length >= 32 andalso dir.loca.length >= 2 andalso dir.glyf.present
    | OutlineCff() => dir.cff.length >= 4

(* The CFF table is parsed against the image; glyphs is the maxp count it must match. *)
fn cff_outline_valid{n,m:nat | m <= n; n <= SZ_MAX}(
    b: !BufN(n),
    len: int(m),
    dir: SfntDirOf(m),
    glyphs: int
):<1> bool = let
    val slot = dir.cff
    val ctx = cff_build_ctx(b, len, @{offset = slot.offset, length = slot.length}, glyphs)
in
    ctx.valid
end

(* The width of a loca entry, 4 bytes or 2: the head's indexToLocFormat. *)
datatype LocaWidth =
      LocaShort
    | LocaLong

fun loca_width_of{f:int}(format: int(f)):<!ntm> LocaWidth =
    if format = 1 then LocaLong() else LocaShort()

(* The glyph locations of a TrueType outline decoded into loca; false: they are not usable (the caller
   owns loca either way). *)
fn loca_decode{n,m,g:nat | m <= n; n <= SZ_MAX; g <= 65535}(
    b: !BufN(n),
    len: int(m),
    dir: SfntDirOf(m),
    width: LocaWidth,
    glyphs: int(g),
    loca: &SfntLoca >> _
):<1> bool = let
    val lo = dir.loca
    val gl = dir.glyf
    val e = glyphs + 1
in
    case+ width of
    | LocaLong() =>
        if 4 * e > lo.length then
            false
        else
            loca_long_decode(b, len, lo.offset, gl.offset, gl.length, glyphs, loca)
    | LocaShort() =>
        if 2 * e > lo.length then
            false
        else
            loca_short_decode(b, len, lo.offset, gl.offset, gl.length, glyphs, loca)
end

(* The outline of the face is usable: glyph locations (kept in loca), or the CFF table. *)
fn outline_located{n,m,g:nat | m <= n; n <= SZ_MAX; g <= 65535}(
    b: !BufN(n),
    len: int(m),
    dir: SfntDirOf(m),
    outline: SfntOutlineKind,
    width: LocaWidth,
    glyphs: int(g),
    loca: &SfntLoca >> _
):<1> bool =
    case+ outline of
    | OutlineTrueType() => loca_decode{n,m,g}(b, len, dir, width, glyphs, loca)
    | OutlineCff() => cff_outline_valid{n,m}(b, len, dir, glyphs)

(* The character map of the face, and the face from its proven tables. *)
fn face_info
    {n,m,g,mm,ho,hl:nat |
        m <= n;
        g <= 65535;
        mm <= g;
        mm > 0;
        ho + hl <= m;
        4 * mm + 2 * (g - mm) <= hl;
        n <= SZ_MAX
    }
(
    b: !BufN(n),
    len: int(m),
    dir: SfntDirOf(m),
    t: int,
    outline: SfntOutlineKind,
    units: SfntFaceUnits,
    ascender: SfntMetric,
    descender: SfntMetric,
    line_gap: SfntMetric,
    glyphs: int(g),
    hm: int(mm),
    loca: SfntLoca,
    hmtx: @{offset = int(ho), length = int(hl)}
):<1> SfntParsed = let
    val c = dir.cmap
in
    if c.length < 4 then let
        val () = sfnt_loca_free(loca)
    in
        InvalidSfnt(SfntOutline())
    end else
        case+ character_map{n,m,g}(b, cmap_selection{n,m}(b, c.offset, c.length), glyphs) of
        | ~None_vt() => let
                val () = sfnt_loca_free(loca)
            in
                InvalidSfnt(SfntCharacterMap())
            end
        | ~Some_vt(cmap) => let
                val lo = dir.loca
                val e = (
                    case+ outline of
                      OutlineTrueType() => glyphs + 1
                    | OutlineCff() => 0
                ): [e:nat | e == 0 || e == g + 1] int(e)
                val gl = (
                    case+ outline of
                      OutlineTrueType() => dir.glyf
                    | OutlineCff() => slot_none{m}()
                ): SfntSlotOf(m)
                val cf = (
                    case+ outline of
                      OutlineTrueType() => slot_none{m}()
                    | OutlineCff() => dir.cff
                ): SfntSlotOf(m)
                val info: SfntInfoOf(m) = @{
                    image = len,
                    tables = t,
                    units = units,
                    ascender = ascender,
                    descender = descender,
                    line_gap = line_gap,
                    glyphs = glyphs,
                    hmetrics = hm,
                    loca_entries = e,
                    outline = outline,
                    glyf = @{offset = gl.offset, length = gl.length},
                    loca = @{offset = lo.offset, length = lo.length},
                    cff = @{offset = cf.offset, length = cf.length},
                    hmtx = hmtx,
                    cmap = cmap,
                    head = dir.head,
                    hhea = dir.hhea,
                    maxp = dir.maxp,
                    cmap_table = dir.cmap,
                    kern = dir.kern,
                    gsub = dir.gsub,
                    gpos = dir.gpos,
                    gdef = dir.gdef
                }
            in
                ValidSfnt(info, loca)
            end
end

(* head, hhea and maxp are read once their lengths are proven; hmtx and loca are proven
   against the counts they hold. *)
fn parse_static{n,m:nat | m <= n; n <= SZ_MAX}(
    b: !BufN(n),
    len: int(m),
    dir: SfntDirOf(m),
    t: int,
    outline: SfntOutlineKind
):<1> SfntParsed = let
    val h = dir.head
    val a = dir.hhea
    val x = dir.maxp
    val hm = dir.hmtx
in
    if h.length < 54 then
        InvalidSfnt(SfntOutline())
    else if a.length < 36 then
        InvalidSfnt(SfntOutline())
    else if dir.cmap.length < 4 then
        InvalidSfnt(SfntOutline())
    else if hm.length < 4 then
        InvalidSfnt(SfntOutline())
    else if x.length < 6 then
        InvalidSfnt(SfntOutline())
    else if not(outline_tables_present{m}(dir, outline)) then
        InvalidSfnt(SfntOutline())
    else let
        val units = sfnt_u16_at(b, h.offset + 18)
        val fmt = sfnt_s16_at(b, h.offset + 50)
        val glyphs = sfnt_u16_at(b, x.offset + 4)
        val count = sfnt_u16_at(b, a.offset + 34)
    in
        if ine(sfnt_u32_at(b, h.offset + 12), 1594834165) then
            InvalidSfnt(SfntMetrics())
        else if units < 16 then
            InvalidSfnt(SfntMetrics())
        else if units > 16384 then
            InvalidSfnt(SfntMetrics())
        else if not(ieq(fmt, 0) orelse ieq(fmt, 1)) then
            InvalidSfnt(SfntMetrics())
        else if ine(sfnt_s16_at(b, a.offset + 32), 0) then
            InvalidSfnt(SfntMetrics())
        else if not(maxp_version_ok(sfnt_u32_at(b, x.offset), outline)) then
            InvalidSfnt(SfntMetrics())
        else if count <= 0 then
            InvalidSfnt(SfntMetrics())
        else if count > glyphs then
            InvalidSfnt(SfntMetrics())
        else if 4 * count + 2 * (glyphs - count) > hm.length then
            InvalidSfnt(SfntMetrics())
        else let
            var located_spans: SfntLoca = SfntNoLoca()
            val located =
                outline_located(b, len, dir, outline, loca_width_of(fmt), glyphs, located_spans)
            val loca = located_spans
        in
            if not(located) then let
                val () = sfnt_loca_free(loca)
            in
                InvalidSfnt(SfntLocations())
            end else
                face_info(
                    b,
                    len,
                    dir,
                    t,
                    outline,
                    units,
                    sfnt_s16_at(b, a.offset + 4),
                    sfnt_s16_at(b, a.offset + 6),
                    sfnt_s16_at(b, a.offset + 8),
                    glyphs,
                    count,
                    loca,
                    @{offset = hm.offset, length = hm.length}
                )
        end
    end
end

(* The face whose directory starts at d; table data starts at or past floor. *)
fn parse_face_at{n,m,d:nat | m <= n; m <= SZ_MAX; d <= SZ_MAX; n <= SZ_MAX}(
    b: !BufN(n),
    len: int(m),
    d: int(d),
    floor: int
):<1> SfntParsed =
    if d + 4 > len then
        InvalidSfnt(SfntContainer())
    else let
        val ver = sfnt_u32_at(b, d)
    in
        if not(sfnt_container_valid(ver)) then
            InvalidSfnt(SfntContainer())
        else if d + 12 > len then
            InvalidSfnt(SfntDirectoryNoted(SfntNoteDirectoryHeaderOutsideFile()))
        else let
            val t = sfnt_u16_at(b, d + 4)
        in
            if d + 12 + 16 * t > len then
                InvalidSfnt(SfntDirectoryNoted(SfntNoteDirectoryInvalid()))
            else let
                var dir = dir_empty{m}()
            in
                if directory_scan(b, len, d, t, floor, dir) then
                    parse_static(b, len, dir, t, outline_kind_of(ver))
                else
                    InvalidSfnt(SfntDirectoryNoted(SfntNoteDirectoryInvalid()))
            end
        end
    end

#include "data_font/sfnt/private/ttc_parse.hats"

fn parse_indexed{n:nat | n <= SZ_MAX}(b: !BufN(n)):<1> SfntParsed = let
    val len = bufn_len(b)
in
    if len < 12 then
        InvalidSfnt(SfntDirectory())
    else if ieq(sfnt_u32_at(b, 0), table_tag('t', 't', 'c', 'f')) then
        parse_ttc(b, len)
    else if not(sfnt_container_valid(sfnt_u32_at(b, 0))) then
        InvalidSfnt(SfntContainer())
    else
        parse_face_at(b, len, 0, 12 + 16 * sfnt_u16_at(b, 4))
end

implement sfnt_parse(b) = let
    val () = buf_index_var(b)
    val parsed = parse_indexed(b)
    val () = buf_unindex_var(b)
in
    parsed
end

fn open_parsed(b0: Buf):<1> SfntLoaded = let
    var b = b0
in
    case+ sfnt_parse(b) of
    | ~ValidSfnt(info, loca) => LoadedSfnt(SfntFace(b, info, loca))
    | ~InvalidSfnt(error) => let
            val () = buf_free(b)
        in
            RejectedSfnt(error)
        end
end

implement sfnt_open_buffer_noted(b0, note) = let
    var b = b0
in
    case+ ttc_unpack_face0(b, note) of
    | ~Some_vt(standalone) => let
            val () = buf_free(b)
        in
            open_parsed(standalone)
        end
    | ~None_vt() => open_parsed(b)
end

implement sfnt_open_read_noted(input, note) =
    case+ input of
    | ~TextFileError(code) => RejectedSfnt(SfntIo(code))
    | ~TextFile(b) => sfnt_open_buffer_noted(b, note)

implement sfnt_open_read(input) = let
    var note = SfntNoteNone()
in
    sfnt_open_read_noted(input, note)
end

implement sfnt_dispose(face) = let
    val+ ~SfntFace(b, info, loca) = face
    val () = sfnt_loca_free(loca)
in
    buf_free(b)
end

implement sfnt_info(face) = let
    val+ SfntFace(b, info, loca) = face
in
    info
end

implement sfnt_info_empty{m}(m) = let
    val empty = @{offset = 0, length = 0}
    val cmap: SfntCmapOf(m) = @{
        kind = CmapSegmented(),
        offset = 0,
        length = 0,
        segs = 0,
        groups = 0
    }
in
    @{
        image = m,
        tables = 0,
        units = 16,
        ascender = 0,
        descender = 0,
        line_gap = 0,
        glyphs = 0,
        hmetrics = 0,
        loca_entries = 0,
        outline = OutlineTrueType(),
        glyf = empty,
        loca = empty,
        cff = empty,
        hmtx = empty,
        cmap = cmap,
        head = slot_none{m}(),
        hhea = slot_none{m}(),
        maxp = slot_none{m}(),
        cmap_table = slot_none{m}(),
        kern = slot_none{m}(),
        gsub = slot_none{m}(),
        gpos = slot_none{m}(),
        gdef = slot_none{m}()
    }
end

implement sfnt_metadata_empty() = @{present = false, info = sfnt_info_empty(0)}

fn slot_table{n:nat}(slot: SfntSlotOf(n)):<> SfntOptional =
    if slot.present then
        HasSfntTable(@{offset = slot.offset, length = slot.length})
    else
        NoSfntTable()

fn span_has(offset: int, length: int):<> SfntOptional =
    HasSfntTable(@{offset = offset, length = length})

fn info_table{n:nat}(info: SfntInfoOf(n), table: SfntTable):<1> SfntOptional =
    if ile(info.tables, 0) then
        NoSfntTable()
    else
        case+ table of
        | TableHead() => slot_table{n}(info.head)
        | TableHhea() => slot_table{n}(info.hhea)
        | TableMaxp() => slot_table{n}(info.maxp)
        | TableCmap() => slot_table{n}(info.cmap_table)
        | TableKern() => slot_table{n}(info.kern)
        | TableGsub() => slot_table{n}(info.gsub)
        | TableGpos() => slot_table{n}(info.gpos)
        | TableGdef() => slot_table{n}(info.gdef)
        | TableLoca() =>
            if info.loca_entries > 0 then
                span_has(info.loca.offset, info.loca.length)
            else
                NoSfntTable()
        | TableGlyf() =>
            if info.loca_entries > 0 then
                span_has(info.glyf.offset, info.glyf.length)
            else
                NoSfntTable()
        | TableHmtx() => span_has(info.hmtx.offset, info.hmtx.length)
        | TableCff() =>
            if info.loca_entries = 0 then
                span_has(info.cff.offset, info.cff.length)
            else
                NoSfntTable()

implement sfnt_info_table(info, table) = info_table(info, table)

(* A slot that is there: its span was proven inside the image at ingestion. *)
fn slot_has{n:nat}{o,l:nat | o + l <= n}(offset: int(o), length: int(l)):<> SfntSlotOf(n) =
    @{present = true, offset = offset, length = length}

implement sfnt_info_slot{m}(info, table) =
    if ile(info.tables, 0) then
        slot_none{m}()
    else
        case+ table of
        | TableHead() => info.head
        | TableHhea() => info.hhea
        | TableMaxp() => info.maxp
        | TableCmap() => info.cmap_table
        | TableKern() => info.kern
        | TableGsub() => info.gsub
        | TableGpos() => info.gpos
        | TableGdef() => info.gdef
        | TableLoca() =>
            if info.loca_entries > 0 then
                slot_has{m}(info.loca.offset, info.loca.length)
            else
                slot_none{m}()
        | TableGlyf() =>
            if info.loca_entries > 0 then
                slot_has{m}(info.glyf.offset, info.glyf.length)
            else
                slot_none{m}()
        | TableHmtx() => slot_has{m}(info.hmtx.offset, info.hmtx.length)
        | TableCff() =>
            if info.loca_entries = 0 then
                slot_has{m}(info.cff.offset, info.cff.length)
            else
                slot_none{m}()

(* ---- binding a face to the bytes it is read under ---- *)

(* A face parsed at another length is rejected: its answer is the empty face of the image, the
   data every lookup reads as "nothing" (glyph 0, zero metrics, the empty span). *)
fn info_bound{n,m:nat | m <= SZ_MAX}(info: SfntInfoOf(n), m: int(m)):<> SfntInfoOf(m) =
    if info.image = m then
        info
    else
        sfnt_info_empty(m)

implement sfnt_info_bind{m}(info, m) = info_bound(info, m)

(* ---- proven lookups ---- *)

(* Glyph 0 is the face's missing glyph (.notdef): the answer for a code it does not map. *)
macdef NOTDEF_GLYPH = 0

fn midpoint{lo,hi:nat | lo < hi; hi <= SZ_MAX}(
    lo: int(lo),
    hi: int(hi)
):<> [m:nat | lo <= m; m < hi] int(m) = lo + half(hi - lo)

fn word16_sum{a,b:nat | a <= 65535; b <= 65535}(
    a: int(a),
    b: int(b)
):<> [r:nat | r <= 65535] int(r) =
    if a + b >= WORD16_MODULUS then
        a + b - WORD16_MODULUS
    else
        a + b

(* ---- the character map rows: the subtable decoded once per fill, then searched ---- *)

fn cmap_rows_free(rows: SfntCmapRows):<1> void =
    case+ rows of
    | ~SfntNoCmap() => ()
    | ~SfntCmap4{s}{t}{ls,lw}(segs, s, words, t) => let
            val () = mem_array_free<SfntCmapSeg(t)>(segs, i2sz(s))
        in
            mem_array_free<natLte(65535)>(words, i2sz(t))
        end
    | ~SfntCmap12{g}{lg}(groups, g) => mem_array_free<SfntCmapGroup>(groups, i2sz(g))

implement sfnt_charmap_make() =
    SfntCharMap(mem_array_make_elt<natLte(65535)>(i2sz(848), 0), SfntNoCmap())

implement sfnt_charmap_free(map) = let
    val+ ~SfntCharMap(entries, rows) = map
    val () = mem_array_free<natLte(65535)>(entries, i2sz(848))
in
    cmap_rows_free(rows)
end

(* The words of segments i .. s - 1 of a format-4 subtable counted (the glyph words of its range
   segments): segments strictly after the previous one and inside 0 .. 65535, range words inside the
   subtable. The count is at most previous + 1, the codes the segments before cover; ~1: the bytes are
   no format-4 subtable. *)
fun cmap4_count
    {n,o,l,s,i,r:nat | o + l <= n; o + l <= SZ_MAX; 16 + 8 * s <= l; i + r == s}
    {p,t:int | p >= ~1; p <= 65535; 0 <= t; t <= p + 1}
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    o: int(o),
    l: int(l),
    s: int(s),
    i: int(i),
    previous: int(p),
    total: int(t)
):<> [w:int | w >= ~1; w <= 65536] int(w) =
    if r = 0 then
        total
    else let
        val finish = sfnt_u16_at(b, o + 14 + 2 * i)
        val start = sfnt_u16_at(b, o + 16 + 2 * (s + i))
        val at = 16 + 2 * (3 * s + i)
        val range = sfnt_u16_at(b, o + at)
    in
        if start <= previous then
            ~1
        else if finish < start then
            ~1
        else if range = 0 then
            cmap4_count(r - 1, b, o, l, s, i + 1, finish, total)
        else if at + range + 2 * (finish - start + 1) > l then
            ~1
        else
            cmap4_count(r - 1, b, o, l, s, i + 1, finish, total + (finish - start + 1))
    end

(* Glyph words k .. k + r - 1 of a range segment, read from q + 2k of the subtable, into the word
   row from w + k. *)
fun cmap4_words
    {n,o,q,k,r,w,t:nat |
        o + q + 2 * (k + r) <= n;
        o + q + 2 * (k + r) <= SZ_MAX;
        w + k + r <= t;
        t <= 65536
    }
    {lw:addr}
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    o: int(o),
    q: int(q),
    k: int(k),
    w: int(w),
    words: !arrayptr(natLte(65535), lw, t)
):<!wrt> void =
    if r = 0 then
        ()
    else let
        val () = arrayptr_set_at<natLte(65535)>(words, i2sz(w + k), sfnt_u16_at(b, o + q + 2 * k))
    in
        cmap4_words(r - 1, b, o, q, k + 1, w, words)
    end

(* Segments i .. s - 1 into their rows, the glyph words of a range segment from w on in the word row
   of t words, which cmap4_count counted over the same bytes. The words of a range segment are compared
   once with the room the count left: the two passes read the same bytes, so the comparison only
   rejects bytes changed between them. false: the bytes are no format-4 subtable. *)
fun cmap4_fill
    {n,o,l,s,i,r,w,t:nat |
        o + l <= n;
        o + l <= SZ_MAX;
        16 + 8 * s <= l;
        i + r == s;
        w <= t;
        t <= 65536
    }
    {ls,lw:addr}
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    o: int(o),
    l: int(l),
    s: int(s),
    i: int(i),
    w: int(w),
    t: int(t),
    segs: !arrayptr(SfntCmapSeg(t), ls, s),
    words: !arrayptr(natLte(65535), lw, t)
):<!wrt> bool =
    if r = 0 then
        true
    else let
        val finish = sfnt_u16_at(b, o + 14 + 2 * i)
        val start = sfnt_u16_at(b, o + 16 + 2 * (s + i))
        val delta = sfnt_u16_at(b, o + 16 + 2 * (2 * s + i))
        val at = 16 + 2 * (3 * s + i)
        val range = sfnt_u16_at(b, o + at)
    in
        if finish < start then
            false
        else if range = 0 then let
            val row: SfntCmapSeg(t) = @{finish = finish, start = start, delta = delta, base = ~1}
            val () = arrayptr_set_at<SfntCmapSeg(t)>(segs, i2sz(i), row)
        in
            cmap4_fill(r - 1, b, o, l, s, i + 1, w, t, segs, words)
        end else if at + range + 2 * (finish - start + 1) > l then
            false
        else if finish - start + 1 > t - w then
            false
        else let
            val () = cmap4_words(finish - start + 1, b, o, at + range, 0, w, words)
            val row: SfntCmapSeg(t) = @{finish = finish, start = start, delta = delta, base = w}
            val () = arrayptr_set_at<SfntCmapSeg(t)>(segs, i2sz(i), row)
        in
            cmap4_fill(r - 1, b, o, l, s, i + 1, w + (finish - start + 1), t, segs, words)
        end
    end

(* The rows of the s segments with the t glyph words counted for them. *)
fn cmap4_rows_of{n,o,l,s,t:nat | o + l <= n; o + l <= SZ_MAX; 16 + 8 * s <= l; s >= 1; t <= 65536}(
    b: !BufN(n),
    o: int(o),
    l: int(l),
    s: int(s),
    t: int(t)
):<1> SfntCmapRows = let
    val empty: SfntCmapSeg(t) = @{finish = 0, start = 0, delta = 0, base = ~1}
    val segs = mem_array_make_elt<SfntCmapSeg(t)>(i2sz(s), empty)
    val words = mem_array_make_elt<natLte(65535)>(i2sz(t), 0)
in
    if cmap4_fill(s, b, o, l, s, 0, 0, t, segs, words) then
        SfntCmap4(segs, s, words, t)
    else let
        val () = mem_array_free<SfntCmapSeg(t)>(segs, i2sz(s))
        val () = mem_array_free<natLte(65535)>(words, i2sz(t))
    in
        SfntNoCmap()
    end
end

fn cmap4_rows{n,o,l,s:nat | o + l <= n; o + l <= SZ_MAX; 16 + 8 * s <= l; s >= 1}(
    b: !BufN(n),
    o: int(o),
    l: int(l),
    s: int(s)
):<1> SfntCmapRows = let
    val t = cmap4_count(s, b, o, l, s, 0, ~1, 0)
in
    if t < 0 then
        SfntNoCmap()
    else
        cmap4_rows_of(b, o, l, s, t)
end

(* Groups i .. g - 1 of a format-12 subtable from p into their rows: a group inside the scalars whose
   glyph ids stay below 65536. false: the bytes are no format-12 subtable. *)
fun cmap12_fill
    {n,p,g,i,r:nat | p + 12 * r <= n; p + 12 * r <= SZ_MAX; i + r == g; g <= SZ_MAX}
    {lg:addr}
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    p: int(p),
    i: int(i),
    groups: !arrayptr(SfntCmapGroup, lg, g)
):<!wrt> bool =
    if r = 0 then
        true
    else let
        val start = sfnt_u32_at(b, p)
        val finish = sfnt_u32_at(b, p + 4)
        val first = sfnt_u32_at(b, p + 8)
    in
        if start < 0 then
            false
        else if finish < start then
            false
        else if finish > UNICODE_MAX_SCALAR then
            false
        else if first < 0 then
            false
        else if finish - start > WORD16_MAX_VALUE - first then
            false
        else let
            val row: SfntCmapGroup = @{start = start, finish = finish, first = first}
            val () = arrayptr_set_at<SfntCmapGroup>(groups, i2sz(i), row)
        in
            cmap12_fill(r - 1, b, p + 12, i + 1, groups)
        end
    end

fn cmap12_rows{n,o,g:nat | o + 16 + 12 * g <= n; o + 16 + 12 * g <= SZ_MAX; g >= 1}(
    b: !BufN(n),
    o: int(o),
    g: int(g)
):<1> SfntCmapRows = let
    val empty: SfntCmapGroup = @{start = 0, finish = 0, first = 0}
    val groups = mem_array_make_elt<SfntCmapGroup>(i2sz(g), empty)
in
    if cmap12_fill(g, b, o + 16, 0, groups) then
        SfntCmap12(groups, g)
    else let
        val () = mem_array_free<SfntCmapGroup>(groups, i2sz(g))
    in
        SfntNoCmap()
    end
end

(* The rows of the face's cmap over the image it is bound to (the subtable was proven inside it). *)
fn cmap_rows{n,m:nat | m <= n}(b: !BufN(n), info: SfntInfoOf(m)):<1> SfntCmapRows = let
    val image = bufn_capacity(b) (* its type states n <= SZ_MAX *)
    val map = info.cmap
in
    case+ map.kind of
    | CmapSegmented() =>
        if map.segs = 0 then
            SfntNoCmap()
        else
            cmap4_rows(b, map.offset, map.length, map.segs)
    | CmapGrouped() =>
        if map.groups = 0 then
            SfntNoCmap()
        else
            cmap12_rows(b, map.offset, map.groups)
end

(* The glyph of code c of a segment that holds it: by delta, or through its glyph word (0 stays the
   missing glyph). *)
fn cmap4_glyph{t,c:nat | t <= 65536}{lw:addr}(
    row: SfntCmapSeg(t),
    words: !arrayptr(natLte(65535), lw, t),
    c: int(c)
):<> [g:nat | g <= 65535] int(g) =
    if c < row.start then
        0
    else if c > row.finish then
        0
    else if row.base < 0 then
        word16_sum(c, row.delta)
    else let
        val word = arrayptr_get_at<natLte(65535)>(words, i2sz(row.base + (c - row.start)))
    in
        if word = 0 then
            0
        else
            word16_sum(word, row.delta)
    end

fun cmap4_find
    {s,t,lo,hi,c:nat | lo <= hi; hi <= s; s <= SZ_MAX; t <= 65536; c <= 65535}
    {ls,lw:addr}
    .<hi-lo>.
(
    segs: !arrayptr(SfntCmapSeg(t), ls, s),
    words: !arrayptr(natLte(65535), lw, t),
    c: int(c),
    lo: int(lo),
    hi: int(hi)
):<> [g:nat | g <= 65535] int(g) =
    if lo >= hi then
        0
    else let
        val mid = midpoint(lo, hi)
        val row = arrayptr_get_at<SfntCmapSeg(t)>(segs, i2sz(mid))
    in
        if c > row.finish then
            cmap4_find(segs, words, c, mid + 1, hi)
        else if c < row.start then
            cmap4_find(segs, words, c, lo, mid)
        else
            cmap4_glyph(row, words, c)
    end

fun cmap12_find{g,lo,hi,c:nat | lo <= hi; hi <= g; g <= SZ_MAX}{lg:addr} .<hi-lo>. (
    groups: !arrayptr(SfntCmapGroup, lg, g),
    c: int(c),
    lo: int(lo),
    hi: int(hi)
):<> [r:nat | r <= 65535] int(r) =
    if lo >= hi then
        0
    else let
        val mid = midpoint(lo, hi)
        val row = arrayptr_get_at<SfntCmapGroup>(groups, i2sz(mid))
    in
        if c < row.start then
            cmap12_find(groups, c, lo, mid)
        else if c > row.finish then
            cmap12_find(groups, c, mid + 1, hi)
        else
            row.first + (c - row.start)
    end

fn is_scalar{c:int}(c: int(c)):<> bool(c >= 0
    && c <= UNICODE_MAX_SCALAR
    && (c < UNICODE_SURROGATE_START || c >= UNICODE_SURROGATE_LIMIT)) =
    if c < 0 then
        false
    else if c > UNICODE_MAX_SCALAR then
        false
    else if c < UNICODE_SURROGATE_START then
        true
    else
        c >= UNICODE_SURROGATE_LIMIT

(* The glyph of code c: 0 when c is no scalar or the rows map none. *)
fn map_rows{c:int}(rows: !SfntCmapRows, c: int(c)):<> [g:nat | g <= 65535] int(g) =
    if not(is_scalar(c)) then
        NOTDEF_GLYPH
    else
        case+ rows of
        | SfntNoCmap() => 0
        | SfntCmap4(segs, s, words, t) =>
            if c > WORD16_MAX_VALUE then
                0
            else
                cmap4_find(segs, words, c, 0, s)
        | SfntCmap12(groups, g) => cmap12_find(groups, c, 0, g)

(* Entry i of the direct map is the scalar i below 592 (U+0000..U+024F), else 1536 + i - 592 (U+0600..U+06FF). *)
fn direct_scalar{i:nat | i < 848}(i: int(i)):<> [c:nat] int(c) = if i < 592 then i else 944 + i

fun direct_fill{k,i:nat | i + k == 848}{l:addr} .<k>. (
    k: int(k),
    i: int(i),
    d: !arrayptr(natLte(65535), l, 848),
    rows: !SfntCmapRows
):<!wrt> void =
    if k = 0 then
        ()
    else let
        val () = arrayptr_set_at<natLte(65535)>(d, i2sz(i), map_rows(rows, direct_scalar(i)))
    in
        direct_fill(k - 1, i + 1, d, rows)
    end

(* The map decoded from the face over the image it is bound to, then its direct entries. *)
fn charmap_fill{n,m:nat | m <= n}(
    map: !SfntCharMap,
    b: !BufN(n),
    info: SfntInfoOf(m)
):<1> void = let
    val+ @SfntCharMap(entries, rows) = map
    val () = cmap_rows_free(rows)
    val () = rows := cmap_rows(b, info)
    val () = direct_fill(848, 0, entries, rows)
    prval () = fold@(map)
in
    ()
end

implement sfnt_direct_fill_buf(d, b, info) = let
    val () = buf_index_borrow(b)
    val bound = sfnt_info_bind(info, bufn_len(b))
    val () = charmap_fill(d, b, bound)
    val () = buf_unindex_borrow(b)
in
    ()
end

(* The bind of sfnt_info_bind, its answer kept as data: one comparison, as there. *)
fn direct_fill_bound{n,m,i:nat | m <= n; m <= SZ_MAX}(
    d: !SfntCharMap,
    b: !BufN(n),
    info: SfntInfoOf(i),
    m: int(m)
):<1> SfntBind =
    if info.image = m then let
        val () = charmap_fill(d, b, info)
    in
        SfntBindAccepted()
    end else let
        val () = charmap_fill(d, b, sfnt_info_empty(m))
    in
        SfntBindImageLengthMismatch()
    end

implement sfnt_direct_fill_bound(d, b, info) = let
    val () = buf_index_borrow(b)
    val bind = direct_fill_bound(d, b, info, bufn_len(b))
    val () = buf_unindex_borrow(b)
in
    bind
end

(* Entry i of the direct map: a glyph id below 65536, filled from the rows (or 0 before it is filled). *)
fn direct_entry{i:nat | i < 848}{l:addr}(
    d: !arrayptr(natLte(65535), l, 848),
    i: int(i)
):<> natLte(65535) = arrayptr_get_at<natLte(65535)>(d, i2sz(i))

fn charmap_glyph{c:nat}(map: !SfntCharMap, cp: int(c)):<> natLte(65535) = let
    val+ SfntCharMap(entries, rows) = map
in
    if cp < 592 then
        direct_entry(entries, cp)
    else if cp < 1536 then
        map_rows(rows, cp)
    else if cp < 1792 then
        direct_entry(entries, cp - 944)
    else
        map_rows(rows, cp)
end

implement sfnt_map_direct(d, cp) = charmap_glyph(d, cp)

(* The plain code point's one index lift: a negative one is no scalar. *)
implement sfnt_map_n(d, cp) = let
    val c = airlock_int(cp)
in
    if c < 0 then
        NOTDEF_GLYPH
    else
        charmap_glyph(d, c)
end

(* Glyph k below g: its advance is long metric min(k, m-1), its bearing the long metric's
   or the trailing bearing k - m; hmtx holds both by the type of the face. *)
fn metrics_at
    {n,ho,g,m,k:nat |
        m <= g;
        m > 0;
        ho + 4 * m + 2 * (g - m) <= n;
        k < g;
        ho + 4 * m + 2 * (g - m) <= SZ_MAX
    }
(b: !BufN(n), ho: int(ho), g: int(g), m: int(m), k: int(k)):<> GlyphMetrics =
    if k < m then
        @{advance = sfnt_u16_at(b, ho + 4 * k), bearing = sfnt_s16_at(b, ho + 4 * k + 2)}
    else
        @{
            advance = sfnt_u16_at(b, ho + 4 * (m - 1)),
            bearing = sfnt_s16_at(b, ho + 4 * m + 2 * (k - m))
        }

(* The metrics of glyph id k: an id outside the face has none (zero). *)
fn metrics_of{n,m,k:nat | m <= n}(b: !BufN(n), info: SfntInfoOf(m), k: int(k)):<> GlyphMetrics =
    if k >= info.glyphs then
        @{advance = 0, bearing = 0}
    else
        metrics_at(b, info.hmtx.offset, info.glyphs, info.hmetrics, k)

(* The face for a glyph id that is still a plain int: its one index lift. *)
implement sfnt_metrics_n(b, info, gid) = let
    val k = airlock_int(gid)
in
    if k < 0 then
        @{advance = 0, bearing = 0}
    else
        metrics_of(b, info, k)
end

implement sfnt_metrics_in(b, info, gid) = let
    val () = buf_index_var(b)
    val bound = sfnt_info_bind(info, bufn_len(b))
    val m = metrics_of(b, bound, gid)
    val () = buf_unindex_var(b)
in
    m
end

(* The same for a glyph id that is still a plain int (sfnt_glyph_metrics). *)
fn metrics_var(b: &Buf, info: SfntInfo, gid: int):<> GlyphMetrics = let
    val () = buf_index_var(b)
    val bound = sfnt_info_bind(info, bufn_len(b))
    val m = sfnt_metrics_n(b, bound, gid)
    val () = buf_unindex_var(b)
in
    m
end

implement sfnt_glyph_window_in(b, loca, gid) = let
    val len = buf_len(b)
in
    case+ loca of
    | SfntNoLoca() => @{image = len, offset = 0, length = 0}
    | SfntLocaOf{m,go,c}{l}(image, glyf, spans, count) =>
        if image <> len then
            @{image = len, offset = 0, length = 0}
        else if gid < count then let
            val span = arrayptr_get_at<SfntSpanOf(m)>(spans, i2sz(gid))
        in
            @{image = image, offset = span.offset, length = span.length}
        end else
            @{image = image, offset = glyf, length = 0}
end

(* One lookup of a face that keeps no character map (tests, one-off queries): the map is decoded for
   the lookup and released. *)
implement sfnt_map(b, info, cp) = let
    val map = sfnt_charmap_make()
    val () = sfnt_direct_fill_buf(map, b, info)
    val g = sfnt_map_n(map, cp)
    val () = sfnt_charmap_free(map)
in
    g
end

implement sfnt_metrics(b, info, gid) = let
    val () = buf_index_borrow(b)
    val bound = sfnt_info_bind(info, bufn_len(b))
    val m = sfnt_metrics_n(b, bound, gid)
    val () = buf_unindex_borrow(b)
in
    m
end

implement sfnt_glyph(face, cp) =
    case+ face of
    | @SfntFace(b, info, loca) => let
            val g = sfnt_map(b, info, cp)
        in
            fold@(face);
            g
        end

implement sfnt_glyph_metrics(face, gid) =
    case+ face of
    | @SfntFace(b, info, loca) => let
            val m = metrics_var(b, info, gid)
        in
            fold@(face);
            m
        end
