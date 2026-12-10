fun ensure_layout_capacity{nD1,tD1:nat}(d: !DocOf(nD1, tD1), need: int): void =
    case+ d of
    | @DOC(s) => let
            val cap = buf_cap(s.lay)
        in
            if ige(cap, need) then
                fold@(d)
            else let
                val want = imax(need, arith_mul(cap, 2))
                val fresh = buf_make(want)
                val () = copy_bytes_forward(s.lay, 0, fresh, 0, cap)
                val old = s.lay
                val () = s.lay := fresh
                val () = fold@(d)
            in
                buf_free(old)
            end
        end

(* The start of line i. A line that is not in the table (i < 0 or i >= the line
   count, which is the table's logical length / 4) has no start: 0, as the
   interface documents. The word is read under 4*i + 4 <= the logical length,
   which the owner type bounds by the capacity. *)
fun line_word_in{c:nat}(lines: !BufN(c), i: int): [s:nat] int(s) = let
    val m = bufn_len(lines)
    val [k:int] k = airlock_int(i)
in
    if k >= 0 then (
        if 4 * k + 4 <= m then
            stored_nat("line_start", bufn_get32(lines, k))
        else
            0
    ) else
        0
end

implement doc_line_start(d, i) =
    case+ d of
    | @DOC(s) => let
            val () = buf_index_var(s.lines)
            val v = line_word_in(s.lines, i)
            val () = buf_unindex_var(s.lines)
        in
            fold@(d);
            v
        end

fun line_put{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, y: int, step: int): void = let
    val () = ensure_layout_capacity(d, layout_line_need(i))
    val nl = d_nlines(d)
in
    case+ d of
    | @DOC(s) => let
            val () = layout_line_put(s.lay, i, y, step, nl)
        in
            fold@(d)
        end
end

implement doc_layout_store_line(d, line, y, step) = line_put(d, line, y, step)

implement doc_layout_store_line_px(d, line, y, step) = let
    val () = ensure_layout_capacity(d, layout_line_need(line))
    val nl = d_nlines(d)
in
    case+ d of
    | @DOC(s) => let
            val () = layout_line_store(s.lay, line, y, step, nl)
        in
            fold@(d)
        end
end

implement doc_line_y(d, i) =
    case+ d of
    | @DOC(s) => let
            val v = layout_line_y(s.lay, i, arith_ndiv(buf_len(s.lines), 4))
        in
            fold@(d);
            v
        end

implement doc_line_step(d, i) =
    case+ d of
    | @DOC(s) => let
            val v = layout_line_step(s.lay, i, arith_ndiv(buf_len(s.lines), 4))
        in
            fold@(d);
            v
        end

implement doc_line_top(d, i) =
    case+ d of
    | @DOC(s) => let
            val v = layout_line_top(s.lay, i, arith_ndiv(buf_len(s.lines), 4))
        in
            fold@(d);
            v
        end

implement doc_line_extent(d, i) =
    case+ d of
    | @DOC(s) => let
            val v = layout_line_extent(s.lay, i, arith_ndiv(buf_len(s.lines), 4))
        in
            fold@(d);
            v
        end

(* Line start words: word_store grows the table to hold word ln (a no-op when it
   already does) and rejects a negative ln visibly. *)
fun lines_put(lines: &Buf >> Buf, ln: int, off: int): void = word_store(lines, ln, off)

fun store_line_start(lines: &Buf >> Buf, ln: int, off: int): void = let
    val need = imul(iadd(ln, 1), 4)
    val () =
        if buf_cap(lines) < need then
            buf_resize(lines, imax(imul(need, 2), 4096))
        else
            ()
    val () = lines_put(lines, ln, off)
in
end

(* Line starts of the physical byte range [from, to) of the gap buffer: each
   newline at physical position r starts a line at logical position
   r + base + 1. buf_find_byte is the total scan (its result is ~1 or an index
   inside the range), so no byte offset is checked here. Every hit moves from past
   itself, so the range still to scan is the measure; the line count grows by at most
   one per byte scanned, so ln + (to - from) bounds every count (at most a size + 1),
   and r + base + 1 is a logical position (from and base are sizes in magnitude). *)
fun rebuild_phys_left
    {f,e,b,ln:int |
        0 <= f;
        f <= e;
        e <= SZ_MAX;
        ~SZ_MAX <= b;
        b <= SZ_MAX;
        0 <= ln;
        ln + e - f <= SZ_MAX + 1
    }
    .<e-f>.
(
    lines: &Buf >> Buf,
    gap: !Buf,
    from: int(f),
    to: int(e),
    base: int(b),
    ln: int(ln)
): [r:nat | r <= ln + e - f] int(r) = let
    val r = buf_find_byte(gap, from, to, 10)
in
    if r < 0 then
        ln
    else let
        val () = store_line_start(lines, ln, arith_add(arith_add(r, base), 1))
    in
        rebuild_phys_left(lines, gap, arith_add(r, 1), to, base, arith_add(ln, 1))
    end
end

(* The bytes before the gap are [0, lo), those after it [hi, hi + t - lo) (lo <= hi,
   lo <= t, t + hi - lo is within the capacity, a size: the owner's type). *)
fun rebuild_scan{lo,hi,t:nat | lo <= hi; lo <= t; t + hi - lo <= SZ_MAX}(
    lines: &Buf >> Buf,
    gap: !Buf,
    lo: int(lo),
    hi: int(hi),
    n: int(t)
): int = let
    val ln1 = rebuild_phys_left(lines, gap, 0, lo, 0, 1)
    val after = arith_add(hi, arith_sub(n, lo))
in
    rebuild_phys_left(lines, gap, hi, after, arith_sub(lo, hi), ln1)
end

fun gap_rebuild_scan{t,lo:nat}(lines: &Buf >> _, g: !GapOf(t, lo)): int =
    case+ g of
    | @GAP(b, lo, hi, len) => let
            val () = buf_unindex_var(b)
            val ln = rebuild_scan(lines, b, lo, hi, len)
            val () = bn_back(b, len + hi - lo)
        in
            fold@(g);
            ln
        end

fun rebuild_lines{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): void =
    case+ d of
    | @DOC(s) => let
            val () =
                if buf_cap(s.lines) < 4096 then
                    buf_resize(s.lines, 4096)
                else
                    ()
            val () = lines_put(s.lines, 0, 0)
            val ln = gap_rebuild_scan(s.lines, s.gap)
        in
            lines_len_set(s.lines, ln);
            fold@(d)
        end

(* A binary search over the lines [lo, hi] (inside the table, so below DOC_LINE_MAX): mid lies
   in [lo, hi], and the range shrinks by one at least per step, so its width is the measure. The
   best line so far is 0 or below lo, so the answer is 0 or at most hi. *)
fun line_bsearch_left
    {nD1,tD1:nat}
    {lo,b:nat | b == 0 || b < lo}
    {hi:int | hi + 1 >= lo; hi < DOC_LINE_MAX}
    .<hi+1-lo>.
(
    d: !DocOf(nD1, tD1),
    off: int,
    lo: int(lo),
    hi: int(hi),
    best: int(b)
): [r:nat | r == 0 || r <= hi] int(r) =
    if lo > hi then
        best
    else let
        val mid = arith_add(lo, arith_ndiv(arith_sub(hi, lo), 2))
        val st = doc_line_start(d, mid)
    in
        if ile(st, off) then
            line_bsearch_left(d, off, arith_add(mid, 1), hi, mid)
        else
            line_bsearch_left(d, off, lo, arith_sub(mid, 1), best)
    end

(* The line of n lines holding off: the search range [0, n - 1] holds them, so the answer is a
   line of the table (0 when it has none). *)
fun line_of_n{nD1,tD1:nat}{nl:nat | nl <= DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    n: int(nl),
    off: int
): [l:nat | l == 0 || l < nl] int(l) =
    if n <= 1 then
        0
    else if ile(off, 0) then
        0
    else
        line_bsearch_left(d, off, 0, arith_sub(n, 1), 0)

implement doc_line_of(d, off) = line_of_n(d, d_nlines(d), off)

(* Lines line + 1 .. n - 1 remain to be passed; the start of `line` is at most off. *)
fun line_forward{nD1,tD1:nat}{l,nl:nat | l < nl; nl <= DOC_LINE_MAX} .<nl-l>. (
    d: !DocOf(nD1, tD1),
    n: int(nl),
    line: int(l),
    off: int
): [r:nat] int(r) = let
    val next = arith_add(line, 1)
in
    if next >= n then
        line
    else if igt(doc_line_start(d, next), off) then
        line
    else
        line_forward(d, n, next, off)
end

implement doc_line_from(d, line, off) = let
    val n = d_nlines(d)
    val [l:int] l = airlock_int(line)
in
    if n <= 1 then
        0
    else if ile(off, 0) then
        0
    else if l < 0 then
        doc_line_of(d, off)
    else if l >= n then
        doc_line_of(d, off)
    else if igt(doc_line_start(d, l), off) then
        doc_line_of(d, off)
    else
        line_forward(d, n, l, off)
end

fun d_line_set{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, off: int): void =
    case+ d of
    | @DOC(s) => let
            val () = word_store(s.lines, i, off)
        in
            fold@(d)
        end

fun d_lines_replace{nD1,tD1:nat}(d: !DocOf(nD1, tD1), b: Buf): void =
    case+ d of
    | @DOC(s) => let
            val () = buf_free(s.lines)
            val () = s.lines := b
        in
            fold@(d)
        end

(* The first line in [cur, n) that starts after at, or n: the lines left are the measure. *)
fun find_keep_lines{nD1,tD1:nat}{c,nl:nat | c <= nl; nl <= DOC_LINE_MAX} .<nl-c>. (
    d: !DocOf(nD1, tD1),
    at: int,
    cur: int(c),
    n: int(nl)
): [r:nat | r <= nl] int(r) =
    if cur >= n then
        n
    else if ile(doc_line_start(d, cur), at) then
        find_keep_lines(d, at, arith_add(cur, 1), n)
    else
        cur

(* The first line in [cur, n) that starts after max_del, or n: at least cur. *)
fun find_tail_line{nD1,tD1:nat}{c,nl:nat | c <= nl; nl <= DOC_LINE_MAX} .<nl-c>. (
    d: !DocOf(nD1, tD1),
    max_del: int,
    cur: int(c),
    n: int(nl)
): [r:nat | c <= r; r <= nl] int(r) =
    if cur >= n then
        n
    else if ile(doc_line_start(d, cur), max_del) then
        find_tail_line(d, max_del, arith_add(cur, 1), n)
    else
        cur
