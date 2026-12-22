(* A buffer of at least want bytes that begins with the bytes of the layout table. *)
fun layout_grown{k:pos}(lay: &Buf >> Buf, want: int(k)):<1> Buf = let
    var fresh = buf_make(want)
    val () = buf_index_var(lay)
    val () = buf_index_var(fresh)
    val used = bufn_capacity(lay)
    val () = bufn_reserve(fresh, used)
    val () = bufn_copy(fresh, 0, lay, 0, used)
    val () = buf_unindex_var(fresh)
    val () = buf_unindex_var(lay)
in
    fresh
end

fun ensure_layout_capacity{nD1,tD1:nat}{k:nat}(d: !DocOf(nD1, tD1), need: int(k)):<1> void =
    case+ d of
    | @DOC(s) => let
            val cap = buf_cap(s.lay)
        in
            if cap >= need then
                fold@(d)
            else let
                val want = max(need, arith_mul(cap, 2))
                val fresh = layout_grown(s.lay, want)
                val old = s.lay
                val () = s.lay := fresh
                val () = fold@(d)
            in
                buf_free(old)
            end
        end

(* The start of line i. A line past the table (i >= the line count, which is the table's logical
   length / 4) has no start: 0, as the interface documents. The word is read under 4*i + 4 <= the
   logical length, which the owner type bounds by the capacity. *)
fun line_word_in{c:nat}(lines: !BufN(c), i: Nat):<1> Sz =
    if i < bufn_len(lines) / 4 then
        stored_size("line_start", bufn_get32(lines, i))
    else
        0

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

(* The lines of the table: four bytes a line start, in a Buf (at most SZ_MAX bytes). *)
fn lines_held(lines: !Buf):<> DocLineCount = buf_len(lines) / 4

implement doc_layout_store_line_px(d, line, y, step) = let
    val () = ensure_layout_capacity(d, layout_line_need(line))
in
    case+ d of
    | @DOC(s) => let
            val () = layout_line_store(s.lay, line, y, step)
        in
            fold@(d)
        end
end

implement doc_line_top(d, i) =
    case+ d of
    | @DOC(s) => let
            val v = (
                if i < lines_held(s.lines) then
                    layout_line_top(s.lay, i)
                else
                    0LL
            ): DocPx
        in
            fold@(d);
            v
        end

implement doc_line_extent(d, i) =
    case+ d of
    | @DOC(s) => let
            val v = (
                if i < lines_held(s.lines) then
                    layout_line_extent(s.lay, i)
                else
                    0LL
            ): DocPx
        in
            fold@(d);
            v
        end

(* Room for word ln of the line table: a full table grows to twice what it needs. *)
fun room_for_line{c,l:nat | c <= SZ_MAX; l < DOC_LINE_MAX}(
    lines: &BufN(c) >> BufN(c2),
    ln: int(l)
):<1> #[c2:nat | c <= c2; 4 * l + 4 <= c2; c2 <= SZ_MAX] void = let
    val need = arith_mul(arith_add(ln, 1), 4)
in
    if bufn_capacity(lines) < need then
        bufn_reserve(lines, max(arith_mul(need, 2), 4096))
    else
        ()
end

fun store_line_start{c,l:nat | c <= SZ_MAX}(
    lines: &BufN(c) >> BufN(c2),
    ln: int(l),
    off: DocPos
):<1> #[c2:nat | c <= c2; 4 * l + 4 <= c2; c2 <= SZ_MAX] void =
    if ln < DOC_LINE_LIMIT then let
        val () = room_for_line(lines, ln)
    in
        line_word_set(lines, ln, off)
    end else
        (* The table of that many lines is past SZ_MAX bytes: mem refuses the request and ends
           the process. *)
        bufn_reserve(lines, 1073741824)

(* Line starts of the physical byte range [from, to) of the gap buffer: each
   newline at physical position r starts a line at logical position
   r + base + 1. buf_find_byte is the total scan (its result is ~1 or an index
   inside the range), so no byte offset is checked here. Every hit moves from past
   itself, so the range still to scan is the measure; the line count grows by at most
   one per byte scanned, so ln + (to - from) bounds every count (at most a size + 1). The range is
   [from + base, to + base) of the text, so r + base + 1 is a position of it. The table holds a word
   for every line counted. *)
fun rebuild_phys_left
    {c:nat | c <= SZ_MAX}
    {f,e,b,ln:int |
        4 * ln <= c;
        0 <= f;
        f <= e;
        e <= SZ_MAX;
        ~SZ_MAX <= b;
        b <= 0;
        0 <= f + b;
        0 <= ln;
        ln + e - f <= SZ_MAX + 1
    }
    .<e-f>.
(
    lines: &BufN(c) >> BufN(c2),
    gap: !Buf,
    from: int(f),
    to: int(e),
    base: int(b),
    ln: int(ln)
):<1> #[c2:nat | c2 <= SZ_MAX] [r:nat | r <= ln + e - f; 4 * r <= c2] int(r) = let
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
fun rebuild_scan
    {c:nat | 4 <= c; c <= SZ_MAX}
    {lo,hi,t:nat | lo <= hi; lo <= t; t + hi - lo <= SZ_MAX}
(
    lines: &BufN(c) >> BufN(c2),
    gap: !Buf,
    lo: int(lo),
    hi: int(hi),
    n: int(t)
):<1> #[c2:nat | c2 <= SZ_MAX] [r:nat | r <= SZ_MAX + 1; 4 * r <= c2] int(r) = let
    val ln1 = rebuild_phys_left(lines, gap, 0, lo, 0, 1)
    val after = arith_add(hi, arith_sub(n, lo))
in
    rebuild_phys_left(lines, gap, hi, after, arith_sub(lo, hi), ln1)
end

fun gap_rebuild_scan{c:nat | 4 <= c; c <= SZ_MAX}{t,lo:nat}(
    lines: &BufN(c) >> BufN(c2),
    g: !GapOf(t, lo)
):<1> #[c2:nat | c2 <= SZ_MAX] [r:nat | r <= SZ_MAX + 1; 4 * r <= c2] int(r) =
    case+ g of
    | @GAP(b, lo, hi, len) => let
            val () = buf_unindex_var(b)
            val ln = rebuild_scan(lines, b, lo, hi, len)
            val () = bn_back(b, len + hi - lo)
        in
            fold@(g);
            ln
        end

fun rebuild_lines{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = buf_index_var(s.lines)
            val () = bufn_reserve(s.lines, 4096)
            val () = line_word_set(s.lines, 0, 0)
            val ln = gap_rebuild_scan(s.lines, s.gap)
            val () = bufn_set_len(s.lines, arith_mul(ln, 4))
            val () = buf_unindex_var(s.lines)
        in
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
    off: DocPos,
    lo: int(lo),
    hi: int(hi),
    best: int(b)
):<1> [r:nat | r == 0 || r <= hi] int(r) =
    if lo > hi then
        best
    else let
        val mid = arith_add(lo, arith_ndiv(arith_sub(hi, lo), 2))
        val st = doc_line_start(d, mid)
    in
        if st <= off then
            line_bsearch_left(d, off, arith_add(mid, 1), hi, mid)
        else
            line_bsearch_left(d, off, lo, arith_sub(mid, 1), best)
    end

(* The line of n lines holding off: the search range [0, n - 1] holds them, so the answer is a
   line of the table (0 when it has none). *)
fun line_of_n{nD1,tD1:nat}{nl:nat | nl <= DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    n: int(nl),
    off: DocPos
):<1> [l:nat | l == 0 || l < nl] int(l) =
    if n <= 1 then
        0
    else if off = 0 then
        0
    else
        line_bsearch_left(d, off, 0, arith_sub(n, 1), 0)

implement doc_line_of(d, off) = line_of_n(d, d_nlines(d), off)

(* Lines line + 1 .. n - 1 remain to be passed; the start of `line` is at most off. *)
fun line_forward{nD1,tD1:nat}{l,nl:nat | l < nl; nl <= DOC_LINE_MAX} .<nl-l>. (
    d: !DocOf(nD1, tD1),
    n: int(nl),
    line: int(l),
    off: DocPos
):<1> [r:nat | r < nl] int(r) = let
    val next = arith_add(line, 1)
in
    if next >= n then
        line
    else if doc_line_start(d, next) > off then
        line
    else
        line_forward(d, n, next, off)
end

implement doc_line_from(d, line, off) = let
    val n = d_nlines(d)
in
    if n <= 1 then
        0
    else if off = 0 then
        0
    else if line >= n then
        doc_line_of(d, off)
    else if doc_line_start(d, line) > off then
        doc_line_of(d, off)
    else
        line_forward(d, n, line, off)
end

fun d_line_set{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: DocLine, off: LineWord):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = word_store(s.lines, i, off)
        in
            fold@(d)
        end

fun d_lines_replace{nD1,tD1:nat}(d: !DocOf(nD1, tD1), b: Buf):<1> void =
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
    at: Sz,
    cur: int(c),
    n: int(nl)
):<1> [r:nat | r <= nl] int(r) =
    if cur >= n then
        n
    else if doc_line_start(d, cur) <= at then
        find_keep_lines(d, at, arith_add(cur, 1), n)
    else
        cur

(* The first line in [cur, n) that starts after max_del, or n: at least cur. *)
fun find_tail_line{nD1,tD1:nat}{c,nl:nat | c <= nl; nl <= DOC_LINE_MAX} .<nl-c>. (
    d: !DocOf(nD1, tD1),
    max_del: Nat,
    cur: int(c),
    n: int(nl)
):<1> [r:nat | c <= r; r <= nl] int(r) =
    if cur >= n then
        n
    else if doc_line_start(d, cur) <= max_del then
        find_tail_line(d, max_del, arith_add(cur, 1), n)
    else
        cur
