#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "os/cstr.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
staload "data_font/sfnt/sfnt.sats"
#include "foundation/checked_ix.hats"

(* ---- proven readers of the indexed image ---- *)

implement sfnt_u16(b, o) = bufn_get(b, o) * BYTE_RADIX + bufn_get(b, o + 1)

implement sfnt_s16(b, o) = let
    val v = sfnt_u16(b, o)
in
    if v >= WORD16_SIGN_BIT then
        v - WORD16_MODULUS
    else
        v
end

implement sfnt_u32(b, o) = let
    val hi = sfnt_u16(b, o)
in
    if hi >= WORD16_SIGN_BIT then
        ~1
    else
        hi * WORD16_MODULUS + sfnt_u16(b, o + 2)
end

(* ---- checked readers of an unindexed image (consumers outside the sfnt module) ---- *)

(* buf_peek answers [~1,255]: ~1 is a read outside the file. *)
fun join16{h,l:int | h >= ~1; h < 256; l >= ~1; l < 256}(
    hi: int(h),
    lo: int(l)
): [r:int | r >= ~1; r <= 65535] int(r) =
    if hi < 0 then
        ~1
    else if lo < 0 then
        ~1
    else
        hi * 256 + lo

implement sfnt_be16(b, p) = join16(buf_peek(b, p), buf_peek(b, iadd(p, 1)))

implement sfnt_signed16(b, p) = let
    val v = sfnt_be16(b, p)
in
    if v < 0 then
        SFNT_ABSENT16
    else if v >= 32768 then
        v - 65536
    else
        v
end

implement sfnt_be32(b, p) = let
    val hi = sfnt_be16(b, p)
in
    if hi < 0 then
        ~1
    else if hi > 32767 then
        ~1
    else let
        val lo = sfnt_be16(b, iadd(p, 2))
    in
        if lo < 0 then ~1 else hi * 65536 + lo
    end
end

implement sfnt_contains(span, p, n) =
    ige(p, 0) andalso ige(n, 0) andalso ile(p, span.length) andalso ile(n, isub(span.length, p))

(* Encode the four ASCII bytes in network order without an opaque decimal tag. *)
fun table_tag(text: string): int =
    iadd(
        imul(
            iadd(
                imul(iadd(imul(c_str_byte(text, 0), BYTE_RADIX), c_str_byte(text, 1)), BYTE_RADIX),
                c_str_byte(text, 2)
            ),
            BYTE_RADIX
        ),
        c_str_byte(text, 3)
    )

fun table_code_raw(t: SfntTable): int =
    case+ t of
    | TableHead() => table_tag("head")
    | TableHhea() => table_tag("hhea")
    | TableMaxp() => table_tag("maxp")
    | TableCmap() => table_tag("cmap")
    | TableLoca() => table_tag("loca")
    | TableGlyf() => table_tag("glyf")
    | TableHmtx() => table_tag("hmtx")
    | TableKern() => table_tag("kern")
    | TableGsub() => table_tag("GSUB")
    | TableGpos() => table_tag("GPOS")
    | TableGdef() => table_tag("GDEF")
    | TableCff() => table_tag("CFF ")

implement sfnt_table_code(t) = checked_nat("sfnt_table_code", table_code_raw(t))

(* ---- the directory, proven once ---- *)

fun slot_none{m:nat}(): SfntSlotOf(m) = @{present = false, offset = 0, length = 0}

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

fun dir_empty{m:nat}(): SfntDirOf(m) =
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
fun dir_capture{m:nat}(dir: &SfntDirOf(m) >> _, tag: int, slot: SfntSlotOf(m)): void =
    if ieq(tag, table_tag("head")) then
        dir.head := slot
    else if ieq(tag, table_tag("hhea")) then
        dir.hhea := slot
    else if ieq(tag, table_tag("maxp")) then
        dir.maxp := slot
    else if ieq(tag, table_tag("cmap")) then
        dir.cmap := slot
    else if ieq(tag, table_tag("loca")) then
        dir.loca := slot
    else if ieq(tag, table_tag("glyf")) then
        dir.glyf := slot
    else if ieq(tag, table_tag("hmtx")) then
        dir.hmtx := slot
    else if ieq(tag, table_tag("kern")) then
        dir.kern := slot
    else if ieq(tag, table_tag("GSUB")) then
        dir.gsub := slot
    else if ieq(tag, table_tag("GPOS")) then
        dir.gpos := slot
    else if ieq(tag, table_tag("GDEF")) then
        dir.gdef := slot
    else if ieq(tag, table_tag("CFF ")) then
        dir.cff := slot
    else
        ()

(* Record i of t at p (r = t - i records left, all inside the image): tag order, offset
   floor and alignment, the span inside the file and outside the directory. The span is
   proven here, once; its offset and length are kept as word pair i for the overlap sort. *)
fun directory_pass{n,m,p,r,i,t,c:nat | m <= n; p + 16 * r <= m; i + r == t; 8 * t <= c} .<r>. (
    r: int(r),
    b: !BufN(n),
    len: int(m),
    p: int(p),
    i: int(i),
    count: int(t),
    pairs: !BufN(c),
    previous: int,
    floor: int,
    dir_off: int,
    dir_end: int,
    dir: &SfntDirOf(m) >> _
): bool =
    if r = 0 then
        true
    else let
        val tag = sfnt_u32(b, p)
        val off = sfnt_u32(b, p + 8)
        val length = sfnt_u32(b, p + 12)
    in
        if ile(tag, previous) then
            false
        else if off < 0 then
            false
        else if ilt(off, floor) then
            false
        else if ine(imod(off, 4), 0) then
            false
        else if length < 0 then
            false
        else if length > len - off then
            false
        else if not(ige(off, dir_end) orelse ile(iadd(off, length), dir_off)) then
            false
        else let
            val slot: SfntSlotOf(m) = @{present = true, offset = off, length = length}
            val () = dir_capture{m}(dir, tag, slot)
            val () = bufn_set32(pairs, 2 * i, off)
            val () = bufn_set32(pairs, 2 * i + 1, length)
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

(* ---- table overlap: a radix sort of the (offset, length) word pairs by offset ---- *)

(* A stored offset word is a natural number below 2^31 (the pass above wrote it); a bucket
   outside [0,256) is a pair the pass did not write: it rejects (false). *)
fun radix_count{c1,c2,n,i,r:nat | i + r == n; 8 * n <= c1; 1024 <= c2} .<r>. (
    r: int(r),
    pairs: !BufN(c1),
    count: int(n),
    counts: !BufN(c2),
    i: int(i),
    divisor: int
): bool =
    if r = 0 then
        true
    else let
        val k = airlock_int(imod(idiv(bufn_get32(pairs, 2 * i), divisor), 256))
    in
        if k >= 0 then (
            if k < 256 then let
                val () = bufn_set32(counts, k, iadd(bufn_get32(counts, k), 1))
            in
                radix_count(r - 1, pairs, count, counts, i + 1, divisor)
            end else
                false
        ) else
            false
    end

fun radix_prefix{c:nat | 1024 <= c}{i,r:nat | i + r == 256} .<r>. (
    r: int(r),
    counts: !BufN(c),
    i: int(i),
    total: int
): void =
    if r = 0 then
        ()
    else let
        val count = bufn_get32(counts, i)
        val () = bufn_set32(counts, i, total)
    in
        radix_prefix(r - 1, counts, i + 1, iadd(total, count))
    end

fun radix_scatter{c1,c2,c3,n,i,r:nat | i + r == n; 8 * n <= c1; 8 * n <= c2; 1024 <= c3} .<r>. (
    r: int(r),
    input: !BufN(c1),
    output: !BufN(c2),
    count: int(n),
    counts: !BufN(c3),
    i: int(i),
    divisor: int
): bool =
    if r = 0 then
        true
    else let
        val off = bufn_get32(input, 2 * i)
        val k = airlock_int(imod(idiv(off, divisor), 256))
    in
        if k >= 0 then (
            if k < 256 then let
                val at = airlock_int(bufn_get32(counts, k))
            in
                if at >= 0 then (
                    if at < count then let
                        val () = bufn_set32(output, 2 * at, off)
                        val () = bufn_set32(output, 2 * at + 1, bufn_get32(input, 2 * i + 1))
                        val () = bufn_set32(counts, k, iadd(at, 1))
                    in
                        radix_scatter(r - 1, input, output, count, counts, i + 1, divisor)
                    end else
                        false
                ) else
                    false
            end else
                false
        ) else
            false
    end

fun counts_zero{c:nat | 1024 <= c}{i,r:nat | i + r == 256} .<r>. (
    r: int(r),
    counts: !BufN(c),
    i: int(i)
): void =
    if r = 0 then
        ()
    else let
        val () = bufn_set32(counts, i, 0)
    in
        counts_zero(r - 1, counts, i + 1)
    end

fun radix_passes{c1,c2,c3,n,p:nat | 8 * n <= c1; 8 * n <= c2; 1024 <= c3} .<p>. (
    p: int(p),
    input: !BufN(c1),
    output: !BufN(c2),
    counts: !BufN(c3),
    count: int(n),
    divisor: int
): bool =
    if p = 0 then
        true
    else let
        val () = counts_zero(256, counts, 0)
    in
        if radix_count(count, input, count, counts, 0, divisor) then let
            val () = radix_prefix(256, counts, 0, 0)
        in
            if radix_scatter(count, input, output, count, counts, 0, divisor) then let
                val next = if p = 1 then divisor else imul(divisor, 256)
            in
                radix_passes(p - 1, output, input, counts, count, next)
            end else
                false
        end else
            false
    end

fun disjoint_ranges{c,n,i,r:nat | i + r == n; 8 * n <= c} .<r>. (
    r: int(r),
    sorted: !BufN(c),
    count: int(n),
    i: int(i),
    previous_end: int
): bool =
    if r = 0 then
        true
    else let
        val off = bufn_get32(sorted, 2 * i)
        val length = bufn_get32(sorted, 2 * i + 1)
    in
        if ieq(length, 0) then
            disjoint_ranges(r - 1, sorted, count, i + 1, previous_end)
        else if ilt(off, previous_end) then
            false
        else
            disjoint_ranges(r - 1, sorted, count, i + 1, iadd(off, length))
    end

fun sort_disjoint{c1,c2,c3,t:nat | 8 * t <= c1; 8 * t <= c2; 1024 <= c3}(
    valid: bool,
    pairs: !BufN(c1),
    scratch: !BufN(c2),
    counts: !BufN(c3),
    t: int(t)
): bool =
    if not(valid) then
        false
    else if radix_passes(4, pairs, scratch, counts, t, 1) then
        disjoint_ranges(t, pairs, t, 0, 0)
    else
        false

(* n word pairs; one spare byte keeps an empty table allocated. *)
fun pairs_store{n:nat}(n: int(n)): [c:nat | 8 * n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(8 * n)

macdef TABLES_DISJOINT_COUNTS_INITIAL_BYTES = 1024

(* The t records at d+12: every span valid (kept in dir) and no two non-empty spans overlap. *)
fun directory_scan{n,m,d,t:nat | m <= n; d + 12 + 16 * t <= m}(
    b: !BufN(n),
    len: int(m),
    d: int(d),
    t: int(t),
    floor: int,
    dir: &SfntDirOf(m) >> _
): bool =
    if t = 0 then
        false
    else let
        val pairs = pairs_store(t)
        val scratch = pairs_store(t)
        val counts = bufn_make(TABLES_DISJOINT_COUNTS_INITIAL_BYTES)
        val valid =
            directory_pass(t, b, len, d + 12, 0, t, pairs, 0, floor, d, d + 12 + 16 * t, dir)
        val disjoint = sort_disjoint(valid, pairs, scratch, counts, t)
        val () = bufn_free(pairs)
        val () = bufn_free(scratch)
        val () = bufn_free(counts)
    in
        disjoint
    end

fun sfnt_container_valid(ver: int): bool =
    ieq(ver, WORD16_MODULUS) orelse ieq(ver, 1953658213) orelse ieq(ver, table_tag("OTTO"))

fun outline_kind_of(ver: int): SfntOutlineKind =
    if ieq(ver, table_tag("OTTO")) then
        OutlineCff()
    else
        OutlineTrueType()

#include "data_font/sfnt/private/cff_parse.hats"

(* ---- glyph locations ---- *)

fun loca_long_check{n,lo,i,r:nat | lo + 4 * (i + r) <= n} .<r>. (
    r: int(r),
    b: !BufN(n),
    lo: int(lo),
    i: int(i),
    previous: int,
    limit: int
): bool =
    if r = 0 then
        true
    else let
        val at = sfnt_u32(b, lo + 4 * i)
    in
        if ilt(at, previous) orelse igt(at, limit) then
            false
        else
            loca_long_check(r - 1, b, lo, i + 1, at, limit)
    end

fun loca_short_check{n,lo,i,r:nat | lo + 2 * (i + r) <= n} .<r>. (
    r: int(r),
    b: !BufN(n),
    lo: int(lo),
    i: int(i),
    previous: int,
    limit: int
): bool =
    if r = 0 then
        true
    else let
        val at = sfnt_u16(b, lo + 2 * i) * 2
    in
        if ilt(at, previous) orelse igt(at, limit) then
            false
        else
            loca_short_check(r - 1, b, lo, i + 1, at, limit)
    end

(* ---- the character map ---- *)

fun cmap_encoding_score(platform: int, encoding: int, format: int): int =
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

fun cmap_candidate_at{n,m:nat | m <= n}{c,cl,p:nat | c + cl <= m; c + 4 <= p; p + 8 <= c + cl}(
    b: !BufN(n),
    c: int(c),
    cl: int(cl),
    p: int(p)
): CmapCandidate(m) = let
    val off = sfnt_u32(b, p + 4)
    val bad: CmapCandidate(m) = @{offset = c, length = 0, format = 0, score = ~1}
in
    if off < 0 then
        bad
    else if off > cl - 4 then
        bad
    else let
        val at = c + off
        val fmt = sfnt_u16(b, at)
        val len = (
            if fmt = 12 then (
                if off <= cl - 16 then
                    sfnt_u32(b, at + 4)
                else
                    sfnt_u16(b, at + 2)
            ) else
                sfnt_u16(b, at + 2)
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
                score = cmap_encoding_score(sfnt_u16(b, p), sfnt_u16(b, p + 2), fmt)
            }
    end
end

fun cmap_choose
    {n,m:nat | m <= n}
    {c,cl,p,r:nat | c + cl <= m; c + 4 <= p; p + 8 * r <= c + cl}
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    c: int(c),
    cl: int(cl),
    p: int(p),
    best: CmapCandidate(m)
): CmapCandidate(m) =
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

fun cmap_selection{n,m:nat | m <= n}{c,cl:nat | c + cl <= m; 4 <= cl}(
    b: !BufN(n),
    c: int(c),
    cl: int(cl)
): CmapCandidate(m) = let
    val k = sfnt_u16(b, c + 2)
    val none: CmapCandidate(m) = @{offset = c, length = cl, format = 0, score = 0}
in
    if ine(sfnt_u16(b, c), 0) then
        none
    else if 4 + 8 * k > cl then
        none
    else
        cmap_choose{n,m}(k, b, c, cl, c + 4, none)
end

(* Format 4 glyph ids: the glyph word of code k of a segment is read at q + 2k, proven
   inside the subtable by the one span check of the segment. *)
fun cmap4_range_codes{n,o,q,k,r:nat | o + q + 2 * (k + r) <= n} .<r>. (
    r: int(r),
    b: !BufN(n),
    o: int(o),
    q: int(q),
    k: int(k),
    delta: int,
    glyphs: int
): bool =
    if r = 0 then
        true
    else let
        val word = sfnt_u16(b, o + q + 2 * k)
        val gid =
            if ieq(word, 0) then
                0
            else
                imod(iadd(word, delta), WORD16_MODULUS)
    in
        if ige(gid, glyphs) then
            false
        else
            cmap4_range_codes(r - 1, b, o, q, k + 1, delta, glyphs)
    end

fun cmap4_delta_codes{r:nat} .<r>. (r: int(r), cp: int, delta: int, glyphs: int): bool =
    if r = 0 then
        true
    else if ige(imod(iadd(cp, delta), WORD16_MODULUS), glyphs) then
        false
    else
        cmap4_delta_codes(r - 1, iadd(cp, 1), delta, glyphs)

fun cmap4_segment_valid{n,o,l,s,i:nat | o + l <= n; 16 + 8 * s <= l; i < s}(
    b: !BufN(n),
    o: int(o),
    l: int(l),
    s: int(s),
    i: int(i),
    previous: int,
    glyphs: int
): bool = let
    val finish = sfnt_u16(b, o + 14 + 2 * i)
    val start = sfnt_u16(b, o + 16 + 2 * (s + i))
    val delta = sfnt_u16(b, o + 16 + 2 * (2 * s + i))
    val at = 16 + 2 * (3 * s + i)
    val range = sfnt_u16(b, o + at)
in
    if not(igt(start, previous)) then
        false
    else if finish < start then
        false
    else if range = 0 then
        cmap4_delta_codes(finish - start + 1, start, delta, glyphs)
    else if ine(imod(range, 2), 0) then
        false
    else if at + range < 16 + 8 * s then
        false
    else if at + range + 2 * (finish - start + 1) > l then
        false
    else
        cmap4_range_codes(finish - start + 1, b, o, at + range, 0, delta, glyphs)
end

fun cmap4_segments{n,o,l,s,i,r:nat | o + l <= n; 16 + 8 * s <= l; i + r == s} .<r>. (
    r: int(r),
    b: !BufN(n),
    o: int(o),
    l: int(l),
    s: int(s),
    i: int(i),
    previous: int,
    glyphs: int
): bool =
    if r = 0 then
        ieq(previous, WORD16_MAX_VALUE)
    else if not(cmap4_segment_valid(b, o, l, s, i, previous, glyphs)) then
        false
    else
        cmap4_segments(r - 1, b, o, l, s, i + 1, sfnt_u16(b, o + 14 + 2 * i), glyphs)

fun cmap12_groups{n,p,r:nat | p + 12 * r <= n} .<r>. (
    r: int(r),
    b: !BufN(n),
    p: int(p),
    previous: int,
    glyphs: int
): bool =
    if r = 0 then
        true
    else let
        val start = sfnt_u32(b, p)
        val finish = sfnt_u32(b, p + 4)
        val gid = sfnt_u32(b, p + 8)
    in
        if ile(start, previous)
            orelse ilt(finish, start)
            orelse igt(finish, UNICODE_MAX_SCALAR)
            orelse ilt(gid, 0)
            orelse ige(gid, glyphs)
            orelse ige(isub(finish, start), isub(glyphs, gid))
        then
            false
        else
            cmap12_groups(r - 1, b, p + 12, finish, glyphs)
    end

(* The selected subtable validated and typed: None when it is not a usable cmap. *)
fun character_map{n,m:nat | m <= n}(
    b: !BufN(n),
    selected: CmapCandidate(m),
    glyphs: int
): Option_vt(SfntCmapOf(m)) = let
    val o = selected.offset
    val l = selected.length
in
    if ile(selected.score, 0) then
        None_vt()
    else if l < 16 then
        None_vt()
    else if ieq(selected.format, 4) then let
        val doubled = sfnt_u16(b, o + 6)
        val s = half(doubled)
    in
        if s <= 0 then
            None_vt() (* no segments is not a cmap *)
        else if ine(doubled, 2 * s) then
            None_vt()
        else if 16 + 8 * s > l then
            None_vt()
        else if ine(sfnt_u16(b, o + 14 + 2 * s), 0) then
            None_vt()
        else if not(cmap4_segments(s, b, o, l, s, 0, ~1, glyphs)) then
            None_vt()
        else
            Some_vt(@{kind = CmapSegmented(), offset = o, length = l, segs = s, groups = 0})
    end else if ieq(selected.format, 12) then let
        val g = sfnt_u32(b, o + 12)
    in
        if g < 0 then
            None_vt() (* a count beyond the signed domain *)
        else if ine(sfnt_u16(b, o + 2), 0) then
            None_vt()
        else if igt(g, idiv(isub(l, 16), 12)) then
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

fun maxp_version_ok(ver: int, outline: SfntOutlineKind): bool =
    case+ outline of
    | OutlineTrueType() => ieq(ver, WORD16_MODULUS)
    | OutlineCff() => ieq(ver, 20480)

fun outline_tables_present{m:nat}(dir: SfntDirOf(m), outline: SfntOutlineKind): bool =
    case+ outline of
    | OutlineTrueType() =>
        dir.maxp.length >= 32
            andalso dir.loca.present
            andalso dir.loca.length >= 2
            andalso dir.glyf.present
    | OutlineCff() => dir.cff.present andalso dir.cff.length >= 4

(* The CFF table is parsed against the image; glyphs is the maxp count it must match. *)
fun cff_outline_valid{n,m:nat | m <= n}(
    b: !BufN(n),
    len: int(m),
    dir: SfntDirOf(m),
    glyphs: int
): bool = let
    val slot = dir.cff
    val ctx = cff_build_ctx(b, len, @{offset = slot.offset, length = slot.length}, glyphs)
in
    ctx.valid
end

fun loca_fits{lb:bool}{e,l:nat}(
    lb: bool(lb),
    e: int(e),
    l: int(l)
): bool((lb && 4 * e <= l) || (~lb && 2 * e <= l)) = if lb then 4 * e <= l else 2 * e <= l

(* The character map of the face, and the face from its proven tables. *)
fun face_info
    {n,m,g,mm,ho,hl:nat;
        lb:bool |
        m <= n;
        g <= 65535;
        mm <= g;
        mm > 0;
        ho + hl <= m;
        4 * mm + 2 * (g - mm) <= hl
    }
(
    b: !BufN(n),
    len: int(m),
    dir: SfntDirOf(m),
    t: int,
    outline: SfntOutlineKind,
    units: int,
    ascender: int,
    descender: int,
    line_gap: int,
    glyphs: int(g),
    hm: int(mm),
    lb: bool(lb),
    hmtx: @{offset = int(ho), length = int(hl)}
): SfntParsed = let
    val c = dir.cmap
in
    if c.length < 4 then
        InvalidSfnt(SfntOutline())
    else
        case+ character_map{n,m}(b, cmap_selection{n,m}(b, c.offset, c.length), glyphs) of
        | ~None_vt() => InvalidSfnt(SfntCharacterMap())
        | ~Some_vt(cmap) => let
                val lo = dir.loca
                val e = (
                    case+ outline of
                      OutlineTrueType() => glyphs + 1
                    | OutlineCff() => 0
                ): [e:nat | e == 0 || e == g + 1] int(e)
            in
                if not(loca_fits(lb, e, lo.length)) then
                    InvalidSfnt(SfntLocations())
                else let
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
                        long_loca = lb,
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
                    ValidSfnt(info)
                end
            end
end

(* head, hhea and maxp are read once their lengths are proven; hmtx and loca are proven
   against the counts they hold. *)
fun parse_static{n,m:nat | m <= n}(
    b: !BufN(n),
    len: int(m),
    dir: SfntDirOf(m),
    t: int,
    outline: SfntOutlineKind
): SfntParsed = let
    val h = dir.head
    val a = dir.hhea
    val x = dir.maxp
    val hm = dir.hmtx
in
    if not(h.present) then
        InvalidSfnt(SfntOutline())
    else if h.length < 54 then
        InvalidSfnt(SfntOutline())
    else if not(a.present) then
        InvalidSfnt(SfntOutline())
    else if a.length < 36 then
        InvalidSfnt(SfntOutline())
    else if not(dir.cmap.present) then
        InvalidSfnt(SfntOutline())
    else if dir.cmap.length < 4 then
        InvalidSfnt(SfntOutline())
    else if not(hm.present) then
        InvalidSfnt(SfntOutline())
    else if hm.length < 4 then
        InvalidSfnt(SfntOutline())
    else if not(x.present) then
        InvalidSfnt(SfntOutline())
    else if x.length < 6 then
        InvalidSfnt(SfntOutline())
    else if not(outline_tables_present{m}(dir, outline)) then
        InvalidSfnt(SfntOutline())
    else let
        val units = sfnt_u16(b, h.offset + 18)
        val fmt = sfnt_s16(b, h.offset + 50)
        val glyphs = sfnt_u16(b, x.offset + 4)
        val count = sfnt_u16(b, a.offset + 34)
    in
        if ine(sfnt_u32(b, h.offset + 12), 1594834165) then
            InvalidSfnt(SfntMetrics())
        else if ilt(units, 16) orelse igt(units, 16384) then
            InvalidSfnt(SfntMetrics())
        else if not(ieq(fmt, 0) orelse ieq(fmt, 1)) then
            InvalidSfnt(SfntMetrics())
        else if ine(sfnt_s16(b, a.offset + 32), 0) then
            InvalidSfnt(SfntMetrics())
        else if not(maxp_version_ok(sfnt_u32(b, x.offset), outline)) then
            InvalidSfnt(SfntMetrics())
        else if count <= 0 then
            InvalidSfnt(SfntMetrics())
        else if count > glyphs then
            InvalidSfnt(SfntMetrics())
        else if 4 * count + 2 * (glyphs - count) > hm.length then
            InvalidSfnt(SfntMetrics())
        else let
            val lb = (fmt = 1)
            val lo = dir.loca
            val e = glyphs + 1
            val located = (
                case+ outline of
                | OutlineTrueType() =>
                    if lb then (
                        if 4 * e > lo.length then
                            false
                        else
                            loca_long_check(e, b, lo.offset, 0, 0, dir.glyf.length)
                    ) else (
                        if 2 * e > lo.length then
                            false
                        else
                            loca_short_check(e, b, lo.offset, 0, 0, dir.glyf.length)
                    )
                | OutlineCff() => cff_outline_valid{n,m}(b, len, dir, glyphs)
            ): bool
        in
            if not(located) then
                InvalidSfnt(SfntLocations())
            else
                face_info(
                    b,
                    len,
                    dir,
                    t,
                    outline,
                    units,
                    sfnt_s16(b, a.offset + 4),
                    sfnt_s16(b, a.offset + 6),
                    sfnt_s16(b, a.offset + 8),
                    glyphs,
                    count,
                    lb,
                    @{offset = hm.offset, length = hm.length}
                )
        end
    end
end

(* The face whose directory starts at d; table data starts at or past floor. *)
fun parse_face_at{n,m,d:nat | m <= n}(b: !BufN(n), len: int(m), d: int(d), floor: int): SfntParsed =
    if d + 4 > len then
        InvalidSfnt(SfntContainer())
    else let
        val ver = sfnt_u32(b, d)
    in
        if not(sfnt_container_valid(ver)) then
            InvalidSfnt(SfntContainer())
        else if d + 12 > len then let
            val () =
                println!("event=sfnt_parse status=rejected reason=directory_header_outside_file")
        in
            InvalidSfnt(SfntDirectory())
        end else let
            val t = sfnt_u16(b, d + 4)
        in
            if d + 12 + 16 * t > len then let
                val () = println!("event=sfnt_parse status=rejected reason=directory_invalid")
            in
                InvalidSfnt(SfntDirectory())
            end else let
                var dir = dir_empty{m}()
            in
                if directory_scan(b, len, d, t, floor, dir) then
                    parse_static(b, len, dir, t, outline_kind_of(ver))
                else let
                    val () = println!("event=sfnt_parse status=rejected reason=directory_invalid")
                in
                    InvalidSfnt(SfntDirectory())
                end
            end
        end
    end

#include "data_font/sfnt/private/ttc_parse.hats"

fun parse_indexed{n:nat}(b: !BufN(n)): SfntParsed = let
    val len = bufn_len(b)
in
    if len < 12 then
        InvalidSfnt(SfntDirectory())
    else if ieq(sfnt_u32(b, 0), table_tag("ttcf")) then
        parse_ttc(b, len)
    else if not(sfnt_container_valid(sfnt_u32(b, 0))) then
        InvalidSfnt(SfntContainer())
    else
        parse_face_at(b, len, 0, 12 + 16 * sfnt_u16(b, 4))
end

implement sfnt_parse(b) = let
    val () = buf_index_var(b)
    val parsed = parse_indexed(b)
    val () = buf_unindex_var(b)
in
    parsed
end

fun open_parsed(b0: Buf): SfntLoaded = let
    var b = b0
in
    case+ sfnt_parse(b) of
    | ~ValidSfnt(info) => LoadedSfnt(SfntFace(b, info))
    | ~InvalidSfnt(error) => let
            val () = buf_free(b)
        in
            RejectedSfnt(error)
        end
end

implement sfnt_open_buffer(b0) = let
    var b = b0
in
    case+ ttc_unpack_face0(b) of
    | ~Some_vt(standalone) => let
            val () = buf_free(b)
        in
            open_parsed(standalone)
        end
    | ~None_vt() => open_parsed(b)
end

implement sfnt_open_read(input) =
    case+ input of
    | ~TextFileError(code) => RejectedSfnt(SfntIo(code))
    | ~TextFile(b) => sfnt_open_buffer(b)

implement sfnt_dispose(face) = let
    val+ ~SfntFace(b, info) = face
in
    buf_free(b)
end

implement sfnt_info(face) = let
    val+ SfntFace(b, info) = face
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
        units = 0,
        ascender = 0,
        descender = 0,
        line_gap = 0,
        glyphs = 0,
        hmetrics = 0,
        long_loca = false,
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

fun slot_table{n:nat}(slot: SfntSlotOf(n)): SfntOptional =
    if slot.present then
        HasSfntTable(@{offset = slot.offset, length = slot.length})
    else
        NoSfntTable()

fun span_table(present: bool, offset: int, length: int): SfntOptional =
    if present then
        HasSfntTable(@{offset = offset, length = length})
    else
        NoSfntTable()

fun info_table{n:nat}(info: SfntInfoOf(n), table: SfntTable): SfntOptional =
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
        | TableLoca() => span_table(info.loca_entries > 0, info.loca.offset, info.loca.length)
        | TableGlyf() => span_table(info.loca_entries > 0, info.glyf.offset, info.glyf.length)
        | TableHmtx() => span_table(true, info.hmtx.offset, info.hmtx.length)
        | TableCff() => span_table(info.loca_entries = 0, info.cff.offset, info.cff.length)

implement sfnt_info_table(info, table) = info_table(info, table)

fun span_slot{n:nat}{o,l:nat | o + l <= n}(
    present: bool,
    offset: int(o),
    length: int(l)
): SfntSlotOf(n) = @{present = present, offset = offset, length = length}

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
        | TableLoca() => span_slot{m}(info.loca_entries > 0, info.loca.offset, info.loca.length)
        | TableGlyf() => span_slot{m}(info.loca_entries > 0, info.glyf.offset, info.glyf.length)
        | TableHmtx() => span_slot{m}(true, info.hmtx.offset, info.hmtx.length)
        | TableCff() => span_slot{m}(info.loca_entries = 0, info.cff.offset, info.cff.length)

fun hide_tables{n:nat}(info: SfntInfoOf(n)): SfntInfoOf(n) =
    @{
        image = info.image,
        tables = 0,
        units = info.units,
        ascender = info.ascender,
        descender = info.descender,
        line_gap = info.line_gap,
        glyphs = info.glyphs,
        hmetrics = info.hmetrics,
        long_loca = info.long_loca,
        loca_entries = info.loca_entries,
        outline = info.outline,
        glyf = info.glyf,
        loca = info.loca,
        cff = info.cff,
        hmtx = info.hmtx,
        cmap = info.cmap,
        head = info.head,
        hhea = info.hhea,
        maxp = info.maxp,
        cmap_table = info.cmap_table,
        kern = info.kern,
        gsub = info.gsub,
        gpos = info.gpos,
        gdef = info.gdef
    }

implement sfnt_info_hide_tables(info) = hide_tables(info)

(* ---- binding a face to the bytes it is read under ---- *)

fun info_bound{n,m:nat}(info: SfntInfoOf(n), m: int(m)): SfntInfoOf(m) =
    if info.image = m then
        info
    else let
        val () = println!(
            "event=sfnt_info_bind status=rejected reason=image_length_mismatch fallback=empty_face"
        )
    in
        sfnt_info_empty(m)
    end

implement sfnt_info_bind{m}(info, m) = info_bound(info, m)

(* ---- proven lookups ---- *)

fun midpoint{lo,hi:nat | lo < hi}(lo: int(lo), hi: int(hi)): [m:nat | lo <= m; m < hi] int(m) =
    lo + half(hi - lo)

fun word16_sum{a,b:nat | a <= 65535; b <= 65535}(
    a: int(a),
    b: int(b)
): [r:nat | r <= 65535] int(r) =
    if a + b >= WORD16_MODULUS then
        a + b - WORD16_MODULUS
    else
        a + b

(* The glyph of code c in segment i; the glyph word of a range segment is read after one
   check against the subtable (the parse proved every such word inside it). *)
fun cmap4_gid_n{n,o,l,s,i,c,st:nat | o + l <= n; 16 + 8 * s <= l; i < s; st <= c}(
    b: !BufN(n),
    o: int(o),
    l: int(l),
    s: int(s),
    i: int(i),
    c: int(c),
    start: int(st)
): [g:nat] int(g) = let
    val delta = sfnt_u16(b, o + 16 + 2 * (2 * s + i))
    val at = 16 + 2 * (3 * s + i)
    val range = sfnt_u16(b, o + at)
in
    if range = 0 then (
        if c <= WORD16_MAX_VALUE then
            word16_sum(c, delta)
        else
            0
    ) else let
        val rel = at + range + 2 * (c - start)
    in
        if rel + 2 > l then let
            val () = println!("event=sfnt_map status=rejected reason=glyph_word_outside_cmap")
        in
            0
        end else let
            val word = sfnt_u16(b, o + rel)
        in
            if word = 0 then 0 else word16_sum(word, delta)
        end
    end
end

fun cmap4_search_n{n,o,l,s,lo,hi,k,c:nat | o + l <= n; 16 + 8 * s <= l; lo <= hi; hi <= s} .<k>. (
    k: int(k),
    b: !BufN(n),
    o: int(o),
    l: int(l),
    s: int(s),
    c: int(c),
    lo: int(lo),
    hi: int(hi)
): [g:nat] int(g) =
    if lo >= hi then
        0
    else if k = 0 then
        0
    else let
        val mid = midpoint(lo, hi)
        val endcp = sfnt_u16(b, o + 14 + 2 * mid)
        val startcp = sfnt_u16(b, o + 16 + 2 * (s + mid))
    in
        if c > endcp then
            cmap4_search_n(k - 1, b, o, l, s, c, mid + 1, hi)
        else if c < startcp then
            cmap4_search_n(k - 1, b, o, l, s, c, lo, mid)
        else
            cmap4_gid_n(b, o, l, s, mid, c, startcp)
    end

fun cmap12_search_n{n,o,l,g,lo,hi,k,c:nat | o + l <= n; 16 + 12 * g <= l; lo <= hi; hi <= g} .<k>. (
    k: int(k),
    b: !BufN(n),
    o: int(o),
    l: int(l),
    g: int(g),
    c: int(c),
    lo: int(lo),
    hi: int(hi)
): [r:nat] int(r) =
    if lo >= hi then
        0
    else if k = 0 then
        0
    else let
        val mid = midpoint(lo, hi)
        val at = o + 16 + 12 * mid
        val start = sfnt_u32(b, at)
        val finish = sfnt_u32(b, at + 4)
    in
        if c < start then
            cmap12_search_n(k - 1, b, o, l, g, c, lo, mid)
        else if c > finish then
            cmap12_search_n(k - 1, b, o, l, g, c, mid + 1, hi)
        else let
            val gid = sfnt_u32(b, at + 8) + (c - start)
        in
            if gid >= 0 then
                gid
            else let
                val () = println!("event=sfnt_map status=rejected reason=negative_glyph_id")
            in
                0
            end
        end
    end

(* Glyph 0 is the face's missing glyph (.notdef): the answer for a code it does not map. *)
macdef NOTDEF_GLYPH = 0

fun is_scalar{c:int}(c: int(c)): bool(c >= 0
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

implement sfnt_map_n(b, info, cp) = let
    val c = airlock_int(cp)
    val map = info.cmap
in
    if not(is_scalar(c)) then
        NOTDEF_GLYPH
    else
        case+ map.kind of
        | CmapSegmented() =>
            if c > WORD16_MAX_VALUE then
                0
            else if map.segs = 0 then
                0
            else
                cmap4_search_n(map.segs + 1, b, map.offset, map.length, map.segs, c, 0, map.segs)
        | CmapGrouped() =>
            if map.groups = 0 then
                0
            else
                cmap12_search_n(
                    map.groups + 1,
                    b,
                    map.offset,
                    map.length,
                    map.groups,
                    c,
                    0,
                    map.groups
                )
end

(* Entry i of the direct map is the scalar i below 592 (U+0000..U+024F), else 1536 + i - 592 (U+0600..U+06FF). *)
fun direct_scalar(i: int): int = if i < 592 then i else 944 + i

fun direct_fill{n,m:nat | m <= n}{k,i:nat | i + k == 848} .<k>. (
    k: int(k),
    i: int(i),
    d: !BufN(3392),
    b: !BufN(n),
    info: SfntInfoOf(m)
): void =
    if k = 0 then
        ()
    else let
        val () = bufn_set32(d, i, sfnt_map_n(b, info, direct_scalar(i)))
    in
        direct_fill(k - 1, i + 1, d, b, info)
    end

implement sfnt_direct_fill_buf(d, b, info) = let
    val () = buf_index_borrow(b)
    val bound = sfnt_info_bind(info, bufn_len(b))
    val () = direct_fill(848, 0, d, b, bound)
    val () = buf_unindex_borrow(b)
in
    ()
end

fun direct_entry{n,m:nat | m <= n}{i:nat | i < 848}(
    d: !BufN(3392),
    b: !BufN(n),
    info: SfntInfoOf(m),
    i: int(i),
    cp: int
): [g:nat] int(g) = let
    val v = airlock_int(bufn_get32(d, i))
in
    if v >= 0 then v else sfnt_map_n(b, info, cp)
end

implement sfnt_map_direct(d, b, info, cp) = let
    val c = airlock_int(cp)
in
    if c < 0 then
        sfnt_map_n(b, info, cp)
    else if c < 592 then
        direct_entry(d, b, info, c, cp)
    else if c < 1536 then
        sfnt_map_n(b, info, cp)
    else if c < 1792 then
        direct_entry(d, b, info, c - 944, cp)
    else
        sfnt_map_n(b, info, cp)
end

(* Glyph k below g: its advance is long metric min(k, m-1), its bearing the long metric's
   or the trailing bearing k - m; hmtx holds both by the type of the face. *)
fun metrics_at{n,ho,g,m,k:nat | m <= g; m > 0; ho + 4 * m + 2 * (g - m) <= n; k < g}(
    b: !BufN(n),
    ho: int(ho),
    g: int(g),
    m: int(m),
    k: int(k)
): GlyphMetrics =
    if k < m then
        @{advance = sfnt_u16(b, ho + 4 * k), bearing = sfnt_s16(b, ho + 4 * k + 2)}
    else
        @{advance = sfnt_u16(b, ho + 4 * (m - 1)), bearing = sfnt_s16(b, ho + 4 * m + 2 * (k - m))}

implement sfnt_metrics_n(b, info, gid) = let
    val k = airlock_int(gid)
    val hm = info.hmtx
in
    if k < 0 then
        @{advance = 0, bearing = 0}
    else if k >= info.glyphs then
        @{advance = 0, bearing = 0}
    else
        metrics_at(b, hm.offset, info.glyphs, info.hmetrics, k)
end

fun glyph_span_rejected{m,go:nat | go <= m}(
    m: int(m),
    glyf: int(go),
    reason: string
): SfntSpanOf(m) = let
    val () =
        println!("event=sfnt_glyph_span status=rejected reason=", reason, " fallback=empty_glyph")
in
    @{offset = glyf, length = 0}
end

(* The loca pair is compared once: the glyph lies after the glyf start and inside the image,
   else it is rejected (logged) and empty. *)
fun glyph_span_between{m,go,s,f:int | go <= m; go >= 0; s >= ~1; f >= ~1}(
    m: int(m),
    glyf: int(go),
    start: int(s),
    finish: int(f)
): SfntSpanOf(m) =
    if start < 0 then
        glyph_span_rejected(m, glyf, "loca_entry_unreadable")
    else if finish < start then
        glyph_span_rejected(m, glyf, "loca_reversed")
    else if finish > m - glyf then
        glyph_span_rejected(m, glyf, "glyph_outside_image")
    else
        @{offset = glyf + start, length = finish - start}

(* Entry k and k+1 of loca, k below the glyph count (so k + 2 <= loca_entries). *)
fun glyph_span_at
    {n,m,lo,ll,e,k,go:nat;
        lb:bool |
        m <= n;
        lo + ll <= m;
        go <= m;
        (lb && 4 * e <= ll) || (~lb && 2 * e <= ll);
        k + 2 <= e
    }
(
    b: !BufN(n),
    m: int(m),
    lb: bool(lb),
    lo: int(lo),
    ll: int(ll),
    e: int(e),
    glyf: int(go),
    k: int(k)
): SfntSpanOf(m) =
    if lb then
        glyph_span_between(m, glyf, sfnt_u32(b, lo + 4 * k), sfnt_u32(b, lo + 4 * k + 4))
    else
        glyph_span_between(m, glyf, sfnt_u16(b, lo + 2 * k) * 2, sfnt_u16(b, lo + 2 * k + 2) * 2)

implement sfnt_glyph_span_n(b, info, gid) = let
    val lo = info.loca
    val gl = info.glyf
in
    if gid >= info.glyphs then
        @{offset = gl.offset, length = 0}
    else if info.loca_entries = 0 then
        @{offset = gl.offset, length = 0}
    else
        glyph_span_at(
            b,
            info.image,
            info.long_loca,
            lo.offset,
            lo.length,
            info.loca_entries,
            gl.offset,
            gid
        )
end

(* A face reads its own bytes: the bind is the one span check of the lookup. *)
implement sfnt_map_in(b, info, cp) = let
    val () = buf_index_var(b)
    val bound = sfnt_info_bind(info, bufn_len(b))
    val g = sfnt_map_n(b, bound, cp)
    val () = buf_unindex_var(b)
in
    g
end

implement sfnt_metrics_in(b, info, gid) = let
    val () = buf_index_var(b)
    val bound = sfnt_info_bind(info, bufn_len(b))
    val m = sfnt_metrics_n(b, bound, gid)
    val () = buf_unindex_var(b)
in
    m
end

implement sfnt_glyph_window_in(b, info, gid) = let
    val () = buf_index_var(b)
    val len = bufn_len(b)
    val bound = sfnt_info_bind(info, len)
    val span = sfnt_glyph_span_n(b, bound, gid)
    val () = buf_unindex_var(b)
in
    @{image = len, offset = span.offset, length = span.length}
end

(* The lookups over a borrowed image: indexed for the lookup, the face bound to it by one comparison. *)
implement sfnt_map(b, info, cp) = let
    val () = buf_index_borrow(b)
    val bound = sfnt_info_bind(info, bufn_len(b))
    val g = sfnt_map_n(b, bound, cp)
    val () = buf_unindex_borrow(b)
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
    | @SfntFace(b, info) => let
            val g = sfnt_map_in(b, info, cp)
        in
            fold@(face);
            g
        end

implement sfnt_glyph_metrics(face, gid) =
    case+ face of
    | @SfntFace(b, info) => let
            val m = sfnt_metrics_in(b, info, gid)
        in
            fold@(face);
            m
        end
