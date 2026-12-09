(* merge3.sats: lines compared by their bytes, each side diffed against the base with
   Myers' O(ND) algorithm (after the common first and last lines), and the two hunk lists
   merged into chunks (as diff3 does: hunks that touch belong to one chunk).

   Every table is a typed array of a range-typed element: a line is a span inside its text,
   a diff link is a line of the other text or ~1, a hunk holds line coordinates of the two
   texts, a Myers row holds points, a chunk holds coordinates parsed against the three line
   counts. A value read back keeps the range it was written with, so every sum below is
   proven and no index is tested. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "foundation/arith.sats"
staload "ui_workspace/merge/merge3.sats"
#include "mem_array.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* Beyond this many edits between a side and the base, the differing middle is one change. *)
stadef EDITS = 4000

macdef MAX_EDITS = 4000
macdef LINES_MAX = 8388607

(* ---- Lines of a text --------------------------------------------------------------- *)

(* The first newline of text[i, len), or ~1. *)
fun find_newline{n,len,i:nat | len <= n; n <= SZ_MAX; i <= len} .<len-i>. (
    text: !BufN(n),
    len: int(len),
    i: int(i)
): [r:int | r >= ~1; r < len; r < 0 || i <= r] int(r) =
    if i >= len then
        ~1
    else if bufn_get(text, i) = 10 then
        i
    else
        find_newline(text, len, i + 1)

(* The end of the line that starts at i: just after its newline, or the end of the text. *)
fun line_end{n,len,i:nat | len <= n; n <= SZ_MAX; i < len}(
    text: !BufN(n),
    len: int(len),
    i: int(i)
): [e:nat | i < e; e <= len] int(e) = let
    val nl = find_newline(text, len, i)
in
    if nl >= 0 then nl + 1 else len
end

(* The number of lines, at most LINES_MAX: the last line the table can hold keeps the rest of
   the text. *)
fun count_lines{n,len,i,c:nat | len <= n; n <= SZ_MAX; i <= len; c < MERGE_LINES} .<len-i>. (
    text: !BufN(n),
    len: int(len),
    i: int(i),
    c: int(c)
): [r:nat | r <= MERGE_LINES] int(r) =
    if i >= len then
        c
    else if c + 1 >= LINES_MAX then
        c + 1
    else
        count_lines(text, len, line_end(text, len, i), c + 1)

fun fill_spans
    {n,len,L,i,p:nat | len <= n; n <= SZ_MAX; p <= len; i <= L; L <= MERGE_LINES}
    {l:addr}
    .<L-i>.
(
    text: !BufN(n),
    len: int(len),
    spans: !arrayptr(Span(n), l, L),
    L: int(L),
    i: int(i),
    p: int(p)
): void =
    if i >= L then
        ()
    else let
        val e = (
            if i + 1 >= L then
                len
            else if p < len then
                line_end(text, len, p)
            else
                len
        ): [e:nat | p <= e; e <= len] int(e)
        val () = arrayptr_set_at<Span(n)>(spans, i2sz(i), @{off = p, len = e - p})
    in
        fill_spans(text, len, spans, L, i + 1, e)
    end

fun text_open(b: Buf): [n,L:nat | TEXT_OK(n,L)] TextOf(n, L) = let
    val [n:int] bn = buf_index_open(b)
    val len = bufn_len(bn)
    val count = count_lines(bn, len, 0, 0)
    val spans = mem_array_make_elt<Span(n)>(i2sz(count), @{off = 0, len = 0})
    val () = fill_spans(bn, len, spans, count, 0, 0)
in
    TextOf(bn, spans, count)
end

fun text_free{n,L:nat}(t: TextOf(n, L)): void = let
    val+ ~TextOf(b, spans, count) = t
    val () = bufn_free(b)
in
    mem_array_free<Span(n)>(spans, i2sz(count))
end

fun bytes_equal{na,nb,s,t,k:nat | s + k <= na; t + k <= nb; na <= SZ_MAX; nb <= SZ_MAX} .<k>. (
    a: !BufN(na),
    s: int(s),
    b: !BufN(nb),
    t: int(t),
    k: int(k)
): bool =
    if k = 0 then
        true
    else if bufn_get(a, s) = bufn_get(b, t) then
        bytes_equal(a, s + 1, b, t + 1, k - 1)
    else
        false

fun line_eq{na,La,nb,Lb,i,j:nat | TEXT_OK(na,La); TEXT_OK(nb,Lb); i < La; j < Lb}(
    a: !TextOf(na, La),
    i: int(i),
    b: !TextOf(nb, Lb),
    j: int(j)
): bool = let
    val+ TextOf(ba, sa, _) = a
    val+ TextOf(bb, sb, _) = b
    val x = arrayptr_get_at<Span(na)>(sa, i2sz(i))
    val y = arrayptr_get_at<Span(nb)>(sb, i2sz(j))
in
    if x.len = y.len then
        bytes_equal(ba, x.off, bb, y.off, x.len)
    else
        false
end

(* ---- Diff: map[i] is the line of b matched to line i of a, or ~1 --------------------- *)

typedef Link(m:int) = [v:int | ~1 <= v; v < m] int(v)

fun common_prefix
    {na,La,nb,Lb,p:nat | TEXT_OK(na,La); TEXT_OK(nb,Lb); p <= La; p <= Lb}
    {lm:addr}
    .<La-p>.
(
    a: !TextOf(na, La),
    La: int(La),
    b: !TextOf(nb, Lb),
    Lb: int(Lb),
    map: !arrayptr(Link(Lb), lm, La),
    p: int(p)
): [q:nat | p <= q; q <= La; q <= Lb] int(q) =
    if p >= La then
        p
    else if p >= Lb then
        p
    else if not(line_eq(a, p, b, p)) then
        p
    else let
        val () = arrayptr_set_at<Link(Lb)>(map, i2sz(p), p)
    in
        common_prefix(a, La, b, Lb, map, p + 1)
    end

fun common_suffix
    {na,La,nb,Lb,pre,s:nat | TEXT_OK(na,La); TEXT_OK(nb,Lb); pre + s <= La; pre + s <= Lb}
    {lm:addr}
    .<La-pre-s>.
(
    a: !TextOf(na, La),
    La: int(La),
    b: !TextOf(nb, Lb),
    Lb: int(Lb),
    map: !arrayptr(Link(Lb), lm, La),
    pre: int(pre),
    s: int(s)
): [r:nat | s <= r; pre + r <= La; pre + r <= Lb] int(r) =
    if pre + s >= La then
        s
    else if pre + s >= Lb then
        s
    else let
        val i = (La - 1) - s
        val j = (Lb - 1) - s
    in
        if not(line_eq(a, i, b, j)) then
            s
        else let
            val () = arrayptr_set_at<Link(Lb)>(map, i2sz(i), j)
        in
            common_suffix(a, La, b, Lb, map, pre, s + 1)
        end
    end

(* ---- Myers: the points of every edit distance ---------------------------------------

   Row d holds d + 1 points, one per diagonal k = 2t - d; the point of a diagonal is the
   furthest (x, y) of that edit distance, x - y = k. Each row is made from the one below it
   (a step down from diagonal k + 1 or right from k - 1), then extended along equal lines.
   Points stay inside LINES + d: a step moves one coordinate by one, a run of equal lines
   ends at the middle part's size. *)
typedef Pt(b:int) = [x,y:nat | x <= b; y <= b] @{
    x = int(x),
    y = int(y)
}

datavtype Trace(int) =
    | {l:addr} TraceFirst(0) of (arrayptr(Pt(MERGE_LINES), l, 1))
    | {d:pos | d <= EDITS}{l:addr} TraceNext(d) of (
          arrayptr(Pt(MERGE_LINES + d), l, d + 1),
          Trace(d - 1)
      )

(* The rows 0..d, and the point of the last row that reached the end (~1 when none did). *)
datavtype Extended(int) =
    | {d:nat | d <= EDITS}{t:int | ~1 <= t; t <= d} ExtendedOf(d) of (Trace(d), int(t))

datavtype Reach(int) =
    | {d:nat | d <= EDITS}{t:nat | t <= d} Reached(d) of (Trace(d), int(d), int(t))
    | {d:nat | d <= EDITS} Missed(d) of (Trace(d), int(d))

datatype Step =
    | StepDown
    | StepRight

fun trace_free{d:nat | d <= EDITS} .<d>. (tr: Trace(d), d: int(d)): void =
    case+ tr of
    | ~TraceFirst(row) => mem_array_free<Pt(MERGE_LINES)>(row, i2sz(1))
    | ~TraceNext(row, rest) => let
            val () = mem_array_free<Pt(MERGE_LINES+d)>(row, i2sz(d + 1))
        in
            trace_free(rest, d - 1)
        end

(* Point i of the newest row. *)
fun newest_point{d,i:nat | d <= EDITS; i <= d}(tr: !Trace(d), i: int(i)): Pt(MERGE_LINES + d) =
    case+ tr of
    | TraceFirst(row) => arrayptr_get_at<Pt(MERGE_LINES)>(row, i2sz(i))
    | TraceNext(row, _) => arrayptr_get_at<Pt(MERGE_LINES+d)>(row, i2sz(i))

(* Where point t of row d came from, in the row below: down from the same index at the
   first diagonal, right from the one before at the last, and in between from the diagonal
   whose point is further. *)
fun came_from{d,t:nat | d <= EDITS; 1 <= d; t <= d}(
    below: !Trace(d - 1),
    d: int(d),
    t: int(t)
): [u:nat | u <= d - 1] @(Step, int(u)) =
    if t = 0 then
        @(StepDown, 0)
    else if t = d then
        @(StepRight, t - 1)
    else let
        val before = newest_point(below, t - 1)
        val after = newest_point(below, t)
    in
        if before.x < after.x then
            @(StepDown, t)
        else
            @(StepRight, t - 1)
    end

fun origin{d:nat | d <= EDITS}(step: Step, p: Pt(MERGE_LINES + d)): Pt(MERGE_LINES + d + 1) =
    case+ step of
    | StepDown() => @{x = p.x, y = p.y + 1}
    | StepRight() => @{x = p.x + 1, y = p.y}

(* The equal lines from (x, y) in the middle part: the end of the run. Lines pre + x and
   pre + y are inside the texts while x < n and y < m. *)
fun snake
    {na,La,nb,Lb,pre,n,m,x,y:nat |
        TEXT_OK(na,La);
        TEXT_OK(nb,Lb);
        pre + n <= La;
        pre + m <= Lb;
        x <= n
    }
    .<n-x>.
(
    a: !TextOf(na, La),
    b: !TextOf(nb, Lb),
    pre: int(pre),
    n: int(n),
    m: int(m),
    x: int(x),
    y: int(y)
): [x2,y2:nat | x2 - x == y2 - y; x <= x2; x2 == x || (x2 <= n && y2 <= m)] @(int(x2), int(y2)) =
    if x >= n then
        @(x, y)
    else if y >= m then
        @(x, y)
    else if not(line_eq(a, pre + x, b, pre + y)) then
        @(x, y)
    else
        snake(a, b, pre, n, m, x + 1, y + 1)

fun snake_from
    {na,La,nb,Lb,pre,n,m,x,y:nat | TEXT_OK(na,La); TEXT_OK(nb,Lb); pre + n <= La; pre + m <= Lb}
(
    a: !TextOf(na, La),
    b: !TextOf(nb, Lb),
    pre: int(pre),
    n: int(n),
    m: int(m),
    x: int(x),
    y: int(y)
): [x2,y2:nat | x2 == x || (x2 <= n && y2 <= m); x2 != x || y2 == y] @(int(x2), int(y2)) =
    if x >= n then
        @(x, y)
    else
        snake(a, b, pre, n, m, x, y)

fun first_row
    {na,La,nb,Lb,pre,n,m:nat | TEXT_OK(na,La); TEXT_OK(nb,Lb); pre + n <= La; pre + m <= Lb}
(a: !TextOf(na, La), b: !TextOf(nb, Lb), pre: int(pre), n: int(n), m: int(m)): Extended(0) = let
    val @(x, y) = snake_from(a, b, pre, n, m, 0, 0)
    val row = mem_array_make_elt<Pt(MERGE_LINES)>(i2sz(1), @{x = x, y = y})
in
    if x >= n then (
        if y >= m then
            ExtendedOf(TraceFirst(row), 0)
        else
            ExtendedOf(TraceFirst(row), ~1)
    ) else
        ExtendedOf(TraceFirst(row), ~1)
end

(* Row d + 1 from the newest row d, from point t on; the first point that reaches the end
   (x = n and y = m or beyond), or ~1. *)
fun fill_row
    {na,La,nb,Lb,pre,n,m,d,t:nat |
        TEXT_OK(na,La);
        TEXT_OK(nb,Lb);
        pre + n <= La;
        pre + m <= Lb;
        d < EDITS;
        t <= d + 1
    }
    {lr:addr}
    .<d+1-t>.
(
    a: !TextOf(na, La),
    b: !TextOf(nb, Lb),
    pre: int(pre),
    n: int(n),
    m: int(m),
    below: !Trace(d),
    row: !arrayptr(Pt(MERGE_LINES + d + 1), lr, d + 2),
    d: int(d),
    t: int(t)
): [h:int | ~1 <= h; h <= d + 1] int(h) = let
    val @(step, u) = came_from(below, d + 1, t)
    val p = newest_point(below, u)
    val o = origin{d}(step, p)
    val ox = o.x
    val oy = o.y
    val @(x, y) = snake_from(a, b, pre, n, m, ox, oy)
    val () = arrayptr_set_at<Pt(MERGE_LINES+d+1)>(row, i2sz(t), @{x = x, y = y})
    val reached = (
        if x >= n then
            (if y >= m then true else false)
        else
            false
    ): bool
in
    if reached then
        t
    else if t >= d + 1 then
        ~1
    else
        fill_row(a, b, pre, n, m, below, row, d, t + 1)
end

fun extend
    {na,La,nb,Lb,pre,n,m,d:nat |
        TEXT_OK(na,La);
        TEXT_OK(nb,Lb);
        pre + n <= La;
        pre + m <= Lb;
        d < EDITS
    }
(
    a: !TextOf(na, La),
    b: !TextOf(nb, Lb),
    pre: int(pre),
    n: int(n),
    m: int(m),
    tr: Trace(d),
    d: int(d)
): Extended(d + 1) = let
    val row = mem_array_make_elt<Pt(MERGE_LINES+d+1)>(i2sz(d + 2), @{x = 0, y = 0})
    val h = fill_row(a, b, pre, n, m, tr, row, d, 0)
in
    ExtendedOf(TraceNext(row, tr), h)
end

(* Rows are added until one reaches the end or the edit limit is spent. *)
fun search
    {na,La,nb,Lb,pre,n,m,d,lim:nat |
        TEXT_OK(na,La);
        TEXT_OK(nb,Lb);
        pre + n <= La;
        pre + m <= Lb;
        d <= lim;
        lim <= EDITS
    }
    {h:int | ~1 <= h; h <= d}
    .<lim-d>.
(
    a: !TextOf(na, La),
    b: !TextOf(nb, Lb),
    pre: int(pre),
    n: int(n),
    m: int(m),
    tr: Trace(d),
    h: int(h),
    d: int(d),
    lim: int(lim)
): [d2:nat] Reach(d2) =
    if h >= 0 then
        Reached(tr, d, h)
    else if d >= lim then
        Missed(tr, d)
    else let
        val+ ~ExtendedOf(tr2, h2) = extend(a, b, pre, n, m, tr, d)
    in
        search(a, b, pre, n, m, tr2, h2, d + 1, lim)
    end

(* Matches the equal lines from (x, y) back to (sx, sy). A point of the path outside the two
   texts matches nothing: that the path stays inside the middle part is the one fact the
   types do not carry. *)
fun match_back
    {La,Lb,pre,x,y,sx,sy:nat |
        La <= MERGE_LINES;
        Lb <= MERGE_LINES;
        pre <= La;
        pre <= Lb;
        x <= MERGE_LINES + EDITS;
        y <= MERGE_LINES + EDITS
    }
    {lm:addr}
    .<x>.
(
    map: !arrayptr(Link(Lb), lm, La),
    La: int(La),
    Lb: int(Lb),
    pre: int(pre),
    x: int(x),
    y: int(y),
    sx: int(sx),
    sy: int(sy)
): void =
    if x > sx then (
        if y > sy then let
            val i = pre + (x - 1)
            val j = pre + (y - 1)
            val () = (
                if i < La then (
                    if j < Lb then
                        arrayptr_set_at<Link(Lb)>(map, i2sz(i), j)
                    else
                        ()
                ) else
                    ()
            )
        in
            match_back(map, La, Lb, pre, x - 1, y - 1, sx, sy)
        end else
            ()
    ) else
        ()

(* The path back from the end point: each row names the point of the row below it. *)
fun backtrack
    {La,Lb,pre,d,t,x,y:nat |
        La <= MERGE_LINES;
        Lb <= MERGE_LINES;
        pre <= La;
        pre <= Lb;
        d <= EDITS;
        t <= d;
        x <= MERGE_LINES + d;
        y <= MERGE_LINES + d
    }
    {lm:addr}
    .<d>.
(
    map: !arrayptr(Link(Lb), lm, La),
    La: int(La),
    Lb: int(Lb),
    pre: int(pre),
    tr: !Trace(d),
    d: int(d),
    t: int(t),
    x: int(x),
    y: int(y)
): void =
    case+ tr of
    | TraceFirst(_) => match_back(map, La, Lb, pre, x, y, 0, 0)
    | TraceNext(_, rest) => let
            val @(step, u) = came_from(rest, d, t)
            val p = newest_point(rest, u)
            val s = origin{d - 1}(step, p)
            val sx = s.x
            val sy = s.y
            val () = match_back(map, La, Lb, pre, x, y, sx, sy)
        in
            backtrack(map, La, Lb, pre, rest, d - 1, u, p.x, p.y)
        end

fun myers
    {na,La,nb,Lb,n,m,pre:nat | TEXT_OK(na,La); TEXT_OK(nb,Lb); pre + n <= La; pre + m <= Lb}
    {lm:addr}
(
    a: !TextOf(na, La),
    La: int(La),
    b: !TextOf(nb, Lb),
    Lb: int(Lb),
    map: !arrayptr(Link(Lb), lm, La),
    pre: int(pre),
    n: int(n),
    m: int(m)
): void = let
    val limit = (if n + m < MAX_EDITS then n + m else MAX_EDITS): [k:nat | k <= EDITS] int(k)
    val+ ~ExtendedOf(first, h) = first_row(a, b, pre, n, m)
in
    case+ search(a, b, pre, n, m, first, h, 0, limit) of
    | ~Reached(tr, d, t) => let
            val () = backtrack(map, La, Lb, pre, tr, d, t, n, m)
        in
            trace_free(tr, d)
        end
    | ~Missed(tr, d) => trace_free(tr, d)
end

fun diff{na,La,nb,Lb:nat | TEXT_OK(na,La); TEXT_OK(nb,Lb)}{lm:addr}(
    a: !TextOf(na, La),
    La: int(La),
    b: !TextOf(nb, Lb),
    Lb: int(Lb),
    map: !arrayptr(Link(Lb), lm, La)
): void = let
    val pre = common_prefix(a, La, b, Lb, map, 0)
    val suf = common_suffix(a, La, b, Lb, map, pre, 0)
    val n = (La - pre) - suf
    val m = (Lb - pre) - suf
in
    if n > 0 then (
        if m > 0 then
            myers(a, La, b, Lb, map, pre, n, m)
        else
            ()
    ) else
        ()
end

(* ---- Hunks: the unmatched runs of a map, in order ---------------------------------- *)

typedef Hunk(La:int,Lb:int) = @{
    alo = natLte(La),
    ahi = natLte(La),
    blo = natLte(Lb),
    bhi = natLte(Lb)
}

(* The hunks of one side: La lines of the base against Lb lines of the side, cnt hunks in a
   table that holds at most one per step of the walk below. *)
datavtype HunksOf(int,int,int) =
    | {La,Lb,cap,cnt:nat | cnt <= cap; cap <= La + Lb + 1}{l:addr} HunksOf(La, Lb, cnt) of (
          arrayptr(Hunk(La, Lb), l, cap),
          int(cap),
          int(cnt)
      )

(* The first matched line at or after i and the line of b it is matched to; (La, Lb) when
   every line left is unmatched. *)
fun skip_unmatched{La,Lb,i:nat | La <= MERGE_LINES; i <= La}{lm:addr} .<La-i>. (
    map: !arrayptr(Link(Lb), lm, La),
    La: int(La),
    Lb: int(Lb),
    i: int(i)
): [i1,j1:nat | i <= i1; i1 <= La; j1 <= Lb] @(int(i1), int(j1)) =
    if i >= La then
        @(i, Lb)
    else let
        val v = arrayptr_get_at<Link(Lb)>(map, i2sz(i))
    in
        if v < 0 then
            skip_unmatched(map, La, Lb, i + 1)
        else
            @(i, v)
    end

fun hunks
    {La,Lb,cap,c,r,i,j:nat |
        La <= MERGE_LINES;
        Lb <= MERGE_LINES;
        cap <= La + Lb + 1;
        c + r <= cap;
        i <= La;
        j <= Lb
    }
    {lm,lh:addr}
    .<r,1>.
(
    map: !arrayptr(Link(Lb), lm, La),
    out: !arrayptr(Hunk(La, Lb), lh, cap),
    La: int(La),
    Lb: int(Lb),
    left: int(r),
    c: int(c),
    i: int(i),
    j: int(j)
): [c2:nat | c2 <= cap] int(c2) =
    if left = 0 then
        c
    else if i >= La then (
        if j >= Lb then
            c
        else
            open_hunk(map, out, La, Lb, left, c, i, j)
    ) else let
        val v = arrayptr_get_at<Link(Lb)>(map, i2sz(i))
    in
        if v = j then
            hunks(map, out, La, Lb, left - 1, c, i + 1, j + 1)
        else
            open_hunk(map, out, La, Lb, left, c, i, j)
    end

(* The unmatched run that starts at (i, j): one hunk, then the walk goes on after it. *)
and open_hunk
    {La,Lb,cap,c,r,i,j:nat |
        La <= MERGE_LINES;
        Lb <= MERGE_LINES;
        cap <= La + Lb + 1;
        c + r <= cap;
        1 <= r;
        i <= La;
        j <= Lb
    }
    {lm,lh:addr}
    .<r,0>.
(
    map: !arrayptr(Link(Lb), lm, La),
    out: !arrayptr(Hunk(La, Lb), lh, cap),
    La: int(La),
    Lb: int(Lb),
    left: int(r),
    c: int(c),
    i: int(i),
    j: int(j)
): [c2:nat | c2 <= cap] int(c2) = let
    val @(i1, j1) = skip_unmatched(map, La, Lb, i)
    val () = arrayptr_set_at<Hunk(La,Lb)>(out, i2sz(c), @{alo = i, ahi = i1, blo = j, bhi = j1})
in
    hunks(map, out, La, Lb, left - 1, c + 1, i1, j1)
end

(* The hunks that turn the base a into the side b. *)
fun side_hunks{na,La,nb,Lb:nat | TEXT_OK(na,La); TEXT_OK(nb,Lb)}(
    a: !TextOf(na, La),
    La: int(La),
    b: !TextOf(nb, Lb),
    Lb: int(Lb)
): [cnt:nat] HunksOf(La, Lb, cnt) = let
    val map = mem_array_make_elt<Link(Lb)>(i2sz(La), ~1)
    val () = diff(a, La, b, Lb, map)
    val cap = (La + Lb) + 1
    val out = mem_array_make_elt<Hunk(La,Lb)>(i2sz(cap), @{alo = 0, ahi = 0, blo = 0, bhi = 0})
    val count = hunks(map, out, La, Lb, cap, 0, 0, 0)
    val () = mem_array_free<Link(Lb)>(map, i2sz(La))
in
    HunksOf(out, cap, count)
end

fun text_lines{n,L:nat}(t: !TextOf(n, L)): int(L) = let
    val+ TextOf(_, _, count) = t
in
    count
end

fun hunk_count{La,Lb,cnt:nat}(
    h: !HunksOf(La, Lb, cnt)
): [c:nat | c == cnt; c <= La + Lb + 1] int(c) = let
    val+ HunksOf(_, _, count) = h
in
    count
end

fun hunks_free{La,Lb,cnt:nat}(h: HunksOf(La, Lb, cnt)): void = let
    val+ ~HunksOf(out, cap, _) = h
in
    mem_array_free<Hunk(La,Lb)>(out, i2sz(cap))
end

fun hunk_at{La,Lb,cnt,k:nat | k < cnt}(h: !HunksOf(La, Lb, cnt), k: int(k)): Hunk(La, Lb) = let
    val+ HunksOf(out, _, _) = h
in
    arrayptr_get_at<Hunk(La,Lb)>(out, i2sz(k))
end

(* ---- Chunks ------------------------------------------------------------------------ *)

(* A coordinate that no line of the text has is ~1. The coordinates of a chunk follow from
   the hunks (the lines between two hunks are the same on both sides), which the types do not
   carry: each is parsed against its text's line count when the chunk is made. *)
fun edge{L:nat}{v:int}(L: int(L), v: int(v)): Edge(L) =
    if v < 0 then ~1 else if v > L then ~1 else v

(* The coordinate in the other text of base line p, past a hunk that ended at base line bp
   and the other text's line op. *)
fun at_side{LX,bp,ox,p:nat | LX <= MERGE_LINES; bp <= MERGE_LINES; ox <= LX; p <= MERGE_LINES}(
    LX: int(LX),
    bp: int(bp),
    ox: int(ox),
    p: int(p)
): Edge(LX) = edge(LX, ox + (p - bp))

fun nat_max{a,b:nat}(a: int(a), b: int(b)): [c:nat | a <= c; b <= c; c == a || c == b] int(c) =
    if a >= b then a else b

fun next_start{LB,LX,cnt,a:nat | LB <= MERGE_LINES; a <= cnt}(
    h: !HunksOf(LB, LX, cnt),
    LB: int(LB),
    cnt: int(cnt),
    a: int(a)
): [s:nat | s <= LB + 1] int(s) =
    if a < cnt then let
        val hk = hunk_at(h, a)
        val alo = hk.alo
    in
        alo
    end else
        LB + 1

(* Takes every hunk of one side that starts at or before the group's end hi; the side's hunks
   taken so far end at base line bp and at line ox of its text. *)
fun absorb
    {LB,LX,cnt,a,bp,ox,hi:nat |
        LB <= MERGE_LINES;
        LX <= MERGE_LINES;
        cnt <= LB + LX + 1;
        a <= cnt;
        bp <= LB;
        ox <= LX;
        hi <= LB
    }
    .<cnt-a>.
(
    h: !HunksOf(LB, LX, cnt),
    cnt: int(cnt),
    a: int(a),
    bp: int(bp),
    ox: int(ox),
    hi: int(hi)
): [a2,bp2,op2,hi2:nat | a <= a2; a2 <= cnt; bp2 <= LB; op2 <= LX; hi <= hi2; hi2 <= LB] @(
    int(a2),
    int(bp2),
    int(op2),
    int(hi2)
) =
    if a >= cnt then
        @(a, bp, ox, hi)
    else let
        val hk = hunk_at(h, a)
        val alo = hk.alo
        val ahi = hk.ahi
        val bhi = hk.bhi
    in
        if alo > hi then
            @(a, bp, ox, hi)
        else
            absorb(h, cnt, a + 1, ahi, bhi, nat_max(hi, ahi))
    end

(* Grows the group while either side has a hunk touching it. *)
fun grow
    {LB,LO,LT,cno,cnt,ao,bo,po,at,bt,pt,hi:nat |
        LB <= MERGE_LINES;
        LO <= MERGE_LINES;
        LT <= MERGE_LINES;
        cno <= LB + LO + 1;
        cnt <= LB + LT + 1;
        ao <= cno;
        at <= cnt;
        bo <= LB;
        po <= LO;
        bt <= LB;
        pt <= LT;
        hi <= LB
    }
    .<(cno-ao)+(cnt-at)>.
(
    ho: !HunksOf(LB, LO, cno),
    cno: int(cno),
    hs: !HunksOf(LB, LT, cnt),
    cnt: int(cnt),
    ao: int(ao),
    bo: int(bo),
    po: int(po),
    at: int(at),
    bt: int(bt),
    pt: int(pt),
    hi: int(hi)
): [ao2,bo2,po2,at2,bt2,pt2,hi2:nat |
    ao2 <= cno;
    bo2 <= LB;
    po2 <= LO;
    at2 <= cnt;
    bt2 <= LB;
    pt2 <= LT;
    hi2 <= LB
] @(int(ao2), int(bo2), int(po2), int(at2), int(bt2), int(pt2), int(hi2)) = let
    val @(ao2, bo2, po2, hi1) = absorb(ho, cno, ao, bo, po, hi)
    val @(at2, bt2, pt2, hi2) = absorb(hs, cnt, at, bt, pt, hi1)
in
    if ao2 > ao then
        grow(ho, cno, hs, cnt, ao2, bo2, po2, at2, bt2, pt2, hi2)
    else if at2 > at then
        grow(ho, cno, hs, cnt, ao2, bo2, po2, at2, bt2, pt2, hi2)
    else
        @(ao2, bo2, po2, at2, bt2, pt2, hi2)
end

datatype GroupSides =
    | GroupOurs
    | GroupTheirs
    | GroupBoth

(* Whether ours [i, i + k) and theirs [j, j + k) are the same lines. *)
fun same_run
    {na,La,nb,Lb,i,j,k:nat | TEXT_OK(na,La); TEXT_OK(nb,Lb); i + k <= La; j + k <= Lb}
    .<k>.
(a: !TextOf(na, La), i: int(i), b: !TextOf(nb, Lb), j: int(j), k: int(k)): bool =
    if k = 0 then
        true
    else if not(line_eq(a, i, b, j)) then
        false
    else
        same_run(a, i + 1, b, j + 1, k - 1)

(* A change one side made is that side's; a change both made is agreed when the two ranges
   hold the same lines, a conflict when they do not. *)
fun group_kind{co,LO,ct,LT:nat | TEXT_OK(co,LO); TEXT_OK(ct,LT)}(
    ours: !TextOf(co, LO),
    theirs: !TextOf(ct, LT),
    who: GroupSides,
    olo: Edge(LO),
    ohi: Edge(LO),
    tlo: Edge(LT),
    thi: Edge(LT)
): ChunkKind =
    case+ who of
    | GroupOurs() => ChunkOurs()
    | GroupTheirs() => ChunkTheirs()
    | GroupBoth() =>
        if olo < 0 then
            ChunkConflict()
        else if tlo < 0 then
            ChunkConflict()
        else if ohi < olo then
            ChunkConflict()
        else if ohi - olo != thi - tlo then
            ChunkConflict()
        else if same_run(ours, olo, theirs, tlo, ohi - olo) then
            ChunkAgreed()
        else
            ChunkConflict()

fun chunk_put{lb,lo,lt:nat}{cc,k:nat | k < cc}{l:addr}(
    chunks: !arrayptr(Chunk(lb, lo, lt), l, cc),
    k: int(k),
    ch: Chunk(lb, lo, lt)
): void = arrayptr_set_at<Chunk(lb,lo,lt)>(chunks, i2sz(k), ch)

fun chunk_at{lb,lo,lt:nat}{cc,k:nat | k < cc}{l:addr}(
    chunks: !arrayptr(Chunk(lb, lo, lt), l, cc),
    k: int(k)
): Chunk(lb, lo, lt) = arrayptr_get_at<Chunk(lb,lo,lt)>(chunks, i2sz(k))

(* A chunk of the base lines [blo, bhi) with nothing decided. *)
fun new_chunk{lb,lo,lt:nat | lb <= MERGE_LINES; lo <= MERGE_LINES; lt <= MERGE_LINES}(
    LO: int(lo),
    LT: int(lt),
    kind: ChunkKind,
    blo: natLte(lb),
    bhi: natLte(lb),
    olo: Edge(lo),
    ohi: Edge(lo),
    tlo: Edge(lt),
    thi: Edge(lt)
): Chunk(lb, lo, lt) =
    @{
        kind = kind,
        blo = blo,
        bhi = bhi,
        olo = olo,
        ohi = ohi,
        tlo = tlo,
        thi = thi,
        oc = ChoicePending(),
        tc = ChoicePending()
    }

(* The unchanged base lines [lo, hi), when there are any, with the lines of the two texts
   that match them (the sides' hunks so far end at bo/po and bt/pt). *)
fun same_chunk
    {lb,lo,lt:nat | lb <= MERGE_LINES; lo <= MERGE_LINES; lt <= MERGE_LINES}
    {cc,c,l,h,bo,po,bt,pt:nat | c < cc; bo <= lb; po <= lo; bt <= lb; pt <= lt; l <= lb; h <= lb}
    {ll:addr}
(
    chunks: !arrayptr(Chunk(lb, lo, lt), ll, cc),
    LO: int(lo),
    LT: int(lt),
    c: int(c),
    blo: int(l),
    bhi: int(h),
    bo: int(bo),
    po: int(po),
    bt: int(bt),
    pt: int(pt)
): void = let
    val ch = new_chunk{lb,lo,lt}(
        LO,
        LT,
        ChunkSame(),
        blo,
        bhi,
        at_side(LO, bo, po, blo),
        at_side(LO, bo, po, bhi),
        at_side(LT, bt, pt, blo),
        at_side(LT, bt, pt, bhi)
    )
in
    chunk_put{lb,lo,lt}(chunks, c, ch)
end

fun nat_min{a,b:nat}(a: int(a), b: int(b)): [c:nat | c <= a; c <= b; c == a || c == b] int(c) =
    if a <= b then a else b

(* The base lines [lo1, hi) are unchanged on both sides when lo1 is past the end of the last
   group. *)
fun gap_chunk
    {lb,lo,lt:nat | lb <= MERGE_LINES; lo <= MERGE_LINES; lt <= MERGE_LINES}
    {cc,c,bpos,lo1,bo,po,bt,pt:nat |
        cc <= MERGE_CHUNKS;
        c < cc;
        bpos <= lb;
        lo1 <= lb;
        bo <= lb;
        po <= lo;
        bt <= lb;
        pt <= lt
    }
    {ll:addr}
(
    chunks: !arrayptr(Chunk(lb, lo, lt), ll, cc),
    LO: int(lo),
    LT: int(lt),
    c: int(c),
    bpos: int(bpos),
    lo1: int(lo1),
    bo: int(bo),
    po: int(po),
    bt: int(bt),
    pt: int(pt)
): [c2:nat | c <= c2; c2 <= c + 1; c2 <= cc] int(c2) =
    if lo1 > bpos then let
        val () = same_chunk{lb,lo,lt}(chunks, LO, LT, c, bpos, lo1, bo, po, bt, pt)
    in
        c + 1
    end else
        c

(* The unchanged lines after the last change. *)
fun tail_chunk
    {lb,lo,lt:nat | lb <= MERGE_LINES; lo <= MERGE_LINES; lt <= MERGE_LINES}
    {cc,c,bpos,bo,po,bt,pt:nat |
        cc <= MERGE_CHUNKS;
        c < cc;
        bpos <= lb;
        bo <= lb;
        po <= lo;
        bt <= lb;
        pt <= lt
    }
    {ll:addr}
(
    chunks: !arrayptr(Chunk(lb, lo, lt), ll, cc),
    LB: int(lb),
    LO: int(lo),
    LT: int(lt),
    c: int(c),
    bpos: int(bpos),
    bo: int(bo),
    po: int(po),
    bt: int(bt),
    pt: int(pt)
): [c2:nat | c <= c2; c2 <= c + 1; c2 <= cc] int(c2) =
    if bpos < LB then let
        val () = same_chunk{lb,lo,lt}(chunks, LO, LT, c, bpos, LB, bo, po, bt, pt)
    in
        c + 1
    end else
        c

fun group_sides{a,a2,b,b2:nat}(ao: int(a), ao2: int(a2), at: int(b), at2: int(b2)): GroupSides =
    if ao2 > ao then
        (if at2 > at then GroupBoth() else GroupOurs())
    else
        (if at2 > at then GroupTheirs() else GroupBoth())

(* The chunks from base line bpos on: the unchanged lines before each group of touching
   hunks, then the group. The sides' hunks taken so far end at base line bo/bt and at line
   po/pt of their texts. Each step takes one group; at most two chunks come out of it. *)
fun chunks_from
    {lb,lo,lt,co,ct,cno,cnt,cc,c,r,bpos,ao,bo,po,at,bt,pt:nat |
        lb <= MERGE_LINES;
        TEXT_OK(co,lo);
        TEXT_OK(ct,lt);
        cno <= lb + lo + 1;
        cnt <= lb + lt + 1;
        ao <= cno;
        at <= cnt;
        bo <= lb;
        po <= lo;
        bt <= lb;
        pt <= lt;
        bpos <= lb;
        cc <= MERGE_CHUNKS;
        c + 2 * r + 1 <= cc
    }
    {ll:addr}
    .<r>.
(
    ours: !TextOf(co, lo),
    theirs: !TextOf(ct, lt),
    ho: !HunksOf(lb, lo, cno),
    cno: int(cno),
    hs: !HunksOf(lb, lt, cnt),
    cnt: int(cnt),
    chunks: !arrayptr(Chunk(lb, lo, lt), ll, cc),
    LB: int(lb),
    LO: int(lo),
    LT: int(lt),
    left: int(r),
    c: int(c),
    bpos: int(bpos),
    ao: int(ao),
    bo: int(bo),
    po: int(po),
    at: int(at),
    bt: int(bt),
    pt: int(pt)
): [c2:nat | c2 <= cc] int(c2) =
    if left = 0 then
        tail_chunk{lb,lo,lt}(chunks, LB, LO, LT, c, bpos, bo, po, bt, pt)
    else let
        val first = nat_min(next_start(ho, LB, cno, ao), next_start(hs, LB, cnt, at))
    in
        if first > LB then
            tail_chunk{lb,lo,lt}(chunks, LB, LO, LT, c, bpos, bo, po, bt, pt)
        else let
            val c1 = gap_chunk{lb,lo,lt}(chunks, LO, LT, c, bpos, first, bo, po, bt, pt)
            val @(ao2, bo2, po2, at2, bt2, pt2, hi) =
                grow(ho, cno, hs, cnt, ao, bo, po, at, bt, pt, first)
            val olo = at_side(LO, bo, po, first)
            val ohi = at_side(LO, bo2, po2, hi)
            val tlo = at_side(LT, bt, pt, first)
            val thi = at_side(LT, bt2, pt2, hi)
            val kind = group_kind(ours, theirs, group_sides(ao, ao2, at, at2), olo, ohi, tlo, thi)
            val ch = new_chunk{lb,lo,lt}(LO, LT, kind, first, hi, olo, ohi, tlo, thi)
            val () = chunk_put{lb,lo,lt}(chunks, c1, ch)
        in
            chunks_from(
                ours,
                theirs,
                ho,
                cno,
                hs,
                cnt,
                chunks,
                LB,
                LO,
                LT,
                left - 1,
                c1 + 1,
                hi,
                ao2,
                bo2,
                po2,
                at2,
                bt2,
                pt2
            )
        end
    end

(* The chunk table: capacity, then the chunks in use. *)
datavtype Built(int,int,int) =
    | {lb,lo,lt,cc,cn:nat | cn <= cc; cc <= MERGE_CHUNKS}{l:addr} Built(lb, lo, lt) of (
          arrayptr(Chunk(lb, lo, lt), l, cc),
          int(cc),
          int(cn)
      )

fun build_chunks{cb,co,ct,lb,lo,lt:nat | TEXT_OK(cb,lb); TEXT_OK(co,lo); TEXT_OK(ct,lt)}(
    base: !TextOf(cb, lb),
    ours: !TextOf(co, lo),
    theirs: !TextOf(ct, lt)
): Built(lb, lo, lt) = let
    val LB = text_lines(base)
    val LO = text_lines(ours)
    val LT = text_lines(theirs)
    val oh = side_hunks(base, LB, ours, LO)
    val th = side_hunks(base, LB, theirs, LT)
    val cno = hunk_count(oh)
    val cnt = hunk_count(th)
    val r = (cno + cnt) + 1
    val cc = 2 * r + 1
    val seed = new_chunk{lb,lo,lt}(LO, LT, ChunkSame(), 0, 0, 0, 0, 0, 0)
    val chunks = mem_array_make_elt<Chunk(lb,lo,lt)>(i2sz(cc), seed)
    val count =
        chunks_from(ours, theirs, oh, cno, th, cnt, chunks, LB, LO, LT, r, 0, 0, 0, 0, 0, 0, 0, 0)
    val () = hunks_free(oh)
    val () = hunks_free(th)
in
    Built(chunks, cc, count)
end

(* ---- The merge --------------------------------------------------------------------- *)

implement merge_open(base, ours, theirs) = let
    val tb = text_open(base)
    val to = text_open(ours)
    val tt = text_open(theirs)
    val+ ~Built(chunks, cc, cn) = build_chunks(tb, to, tt)
in
    MergeOf(tb, to, tt, chunks, cc, cn)
end

fun chunks_free{lb,lo,lt:nat}{cc:nat}{l:addr}(
    chunks: arrayptr(Chunk(lb, lo, lt), l, cc),
    cc: int(cc)
): void = mem_array_free<Chunk(lb,lo,lt)>(chunks, i2sz(cc))

implement merge_free(m) = let
    val+ ~MergeOf{cb,co,ct,lb,lo,lt}{cc,cn}{l}(tb, to, tt, chunks, cc, _) = m
    val () = text_free(tb)
    val () = text_free(to)
    val () = text_free(tt)
in
    chunks_free{lb,lo,lt}(chunks, cc)
end

implement merge_chunks(m) = let
    val+ MergeOf(_, _, _, _, _, cn) = m
in
    cn
end

(* A chunk or line number parsed against the count of them: the one gate of the public faces
   (a negative or too large number names none, ~1). *)
fun below{n:nat}(n: int(n), v: int): [k:int | ~1 <= k; k < n] int(k) = let
    val [j:int] j = airlock_int(v)
in
    if j >= 0 then (if j < n then j else ~1) else ~1
end

fun chunk_face{lb,lo,lt:nat}(ch: Chunk(lb, lo, lt)): MergeChunk =
    @{
        kind = ch.kind,
        blo = ch.blo,
        bhi = ch.bhi,
        olo = ch.olo,
        ohi = ch.ohi,
        tlo = ch.tlo,
        thi = ch.thi
    }

implement merge_chunk(m, c) = let
    val+ @MergeOf{cb,co,ct,lb,lo,lt}{cc,cn}{l}(_, _, _, chunks, _, count) = m
    val k = below(count, c)
in
    if k >= 0 then let
        val face = chunk_face{lb,lo,lt}(chunk_at{lb,lo,lt}(chunks, k))
        prval () = fold@(m)
    in
        face
    end else let
        prval () = fold@(m)
    in
        @{kind = ChunkSame(), blo = 0, bhi = 0, olo = 0, ohi = 0, tlo = 0, thi = 0}
    end
end

fun choice_of{lb,lo,lt:nat}(ch: Chunk(lb, lo, lt), side: MergeSide): MergeChoice =
    case+ side of
    | MergeBase() => ChoicePending()
    | MergeOurs() => ch.oc
    | MergeTheirs() => ch.tc

implement merge_choice(m, c, side) = let
    val+ @MergeOf{cb,co,ct,lb,lo,lt}{cc,cn}{l}(_, _, _, chunks, _, count) = m
    val k = below(count, c)
in
    if k >= 0 then let
        val v = choice_of{lb,lo,lt}(chunk_at{lb,lo,lt}(chunks, k), side)
        prval () = fold@(m)
    in
        v
    end else let
        prval () = fold@(m)
    in
        ChoicePending()
    end
end

(* The chunk with its sides' choices replaced. *)
fun with_choices{lb,lo,lt:nat}(
    ch: Chunk(lb, lo, lt),
    oc: MergeChoice,
    tc: MergeChoice
): Chunk(lb, lo, lt) =
    @{
        kind = ch.kind,
        blo = ch.blo,
        bhi = ch.bhi,
        olo = ch.olo,
        ohi = ch.ohi,
        tlo = ch.tlo,
        thi = ch.thi,
        oc = oc,
        tc = tc
    }

fun with_ours{lb,lo,lt:nat}(ch: Chunk(lb, lo, lt), v: MergeChoice): Chunk(lb, lo, lt) =
    with_choices{lb,lo,lt}(ch, v, ch.tc)

fun with_theirs{lb,lo,lt:nat}(ch: Chunk(lb, lo, lt), v: MergeChoice): Chunk(lb, lo, lt) =
    with_choices{lb,lo,lt}(ch, ch.oc, v)

fun with_both{lb,lo,lt:nat}(ch: Chunk(lb, lo, lt), v: MergeChoice): Chunk(lb, lo, lt) =
    with_choices{lb,lo,lt}(ch, v, v)

(* The chunk after side's choice is made: a side the chunk did not change is left alone, a
   change both sides made alike is decided for both at once. *)
fun decided{lb,lo,lt:nat}(
    ch: Chunk(lb, lo, lt),
    side: MergeSide,
    v: MergeChoice
): Chunk(lb, lo, lt) =
    case+ ch.kind of
    | ChunkSame() => ch
    | ChunkAgreed() => (
            case+ side of
            | MergeBase() => ch
            | MergeOurs() => with_both{lb,lo,lt}(ch, v)
            | MergeTheirs() => with_both{lb,lo,lt}(ch, v)
        )
    | ChunkOurs() => (
            case+ side of
            | MergeBase() => ch
            | MergeOurs() => with_ours{lb,lo,lt}(ch, v)
            | MergeTheirs() => ch
        )
    | ChunkTheirs() => (
            case+ side of
            | MergeBase() => ch
            | MergeOurs() => ch
            | MergeTheirs() => with_theirs{lb,lo,lt}(ch, v)
        )
    | ChunkConflict() => (
            case+ side of
            | MergeBase() => ch
            | MergeOurs() => with_ours{lb,lo,lt}(ch, v)
            | MergeTheirs() => with_theirs{lb,lo,lt}(ch, v)
        )

implement merge_choose(m, c, side, take) = let
    val+ @MergeOf{cb,co,ct,lb,lo,lt}{cc,cn}{l}(_, _, _, chunks, _, count) = m
    val k = below(count, c)
in
    if k >= 0 then let
        val v = (
            if is_on(take) then
                ChoiceTaken()
            else
                ChoiceRejected()
        ): MergeChoice
        val ch = decided{lb,lo,lt}(chunk_at{lb,lo,lt}(chunks, k), side, v)
        val () = chunk_put{lb,lo,lt}(chunks, k, ch)
        prval () = fold@(m)
    in
    end else let
        prval () = fold@(m)
    in
    end
end

(* The sides of a chunk still to decide. *)
fun pending_choice{a:nat | a <= 2 * MERGE_CHUNKS + 1}(
    c: MergeChoice,
    acc: int(a)
): [b:nat | a <= b; b <= a + 1] int(b) =
    case+ c of
    | ChoicePending() => acc + 1
    | ChoiceTaken() => acc
    | ChoiceRejected() => acc

fun pending_of{lb,lo,lt:nat}{a:nat | a <= 2 * MERGE_CHUNKS}(
    ch: Chunk(lb, lo, lt),
    acc: int(a)
): [b:nat | a <= b; b <= a + 2] int(b) =
    case+ ch.kind of
    | ChunkSame() => acc
    | ChunkOurs() => pending_choice(ch.oc, acc)
    | ChunkTheirs() => pending_choice(ch.tc, acc)
    | ChunkAgreed() => pending_choice(ch.oc, acc)
    | ChunkConflict() => pending_choice(ch.tc, pending_choice(ch.oc, acc))

fun pending_from
    {lb,lo,lt:nat}
    {cc,cn,i,a:nat | cn <= cc; cc <= MERGE_CHUNKS; i <= cn; a <= 2 * i}
    {l:addr}
    .<cn-i>.
(chunks: !arrayptr(Chunk(lb, lo, lt), l, cc), cn: int(cn), i: int(i), acc: int(a)): [s:nat] int(s) =
    if i >= cn then
        acc
    else
        pending_from{lb,lo,lt}(
            chunks,
            cn,
            i + 1,
            pending_of{lb,lo,lt}(chunk_at{lb,lo,lt}(chunks, i), acc)
        )

implement merge_pending(m) = let
    val+ @MergeOf{cb,co,ct,lb,lo,lt}{cc,cn}{l}(_, _, _, chunks, _, count) = m
    val sum = pending_from{lb,lo,lt}(chunks, count, 0, 0)
    prval () = fold@(m)
in
    sum
end

(* The change a pending side makes is taken. *)
fun clean_taken{lb,lo,lt:nat}(ch: Chunk(lb, lo, lt)): Chunk(lb, lo, lt) =
    case+ ch.kind of
    | ChunkSame() => ch
    | ChunkConflict() => ch
    | ChunkOurs() => (
            case+ ch.oc of
            | ChoicePending() => with_ours{lb,lo,lt}(ch, ChoiceTaken())
            | ChoiceTaken() => ch
            | ChoiceRejected() => ch
        )
    | ChunkTheirs() => (
            case+ ch.tc of
            | ChoicePending() => with_theirs{lb,lo,lt}(ch, ChoiceTaken())
            | ChoiceTaken() => ch
            | ChoiceRejected() => ch
        )
    | ChunkAgreed() => (
            case+ ch.oc of
            | ChoicePending() => with_both{lb,lo,lt}(ch, ChoiceTaken())
            | ChoiceTaken() => ch
            | ChoiceRejected() => ch
        )

fun take_clean_from
    {lb,lo,lt:nat}
    {cc,cn,i:nat | cn <= cc; cc <= MERGE_CHUNKS; i <= cn}
    {l:addr}
    .<cn-i>.
(chunks: !arrayptr(Chunk(lb, lo, lt), l, cc), cn: int(cn), i: int(i)): void =
    if i >= cn then
        ()
    else let
        val ch = clean_taken{lb,lo,lt}(chunk_at{lb,lo,lt}(chunks, i))
        val () = chunk_put{lb,lo,lt}(chunks, i, ch)
    in
        take_clean_from{lb,lo,lt}(chunks, cn, i + 1)
    end

implement merge_take_clean(m) = let
    val+ @MergeOf{cb,co,ct,lb,lo,lt}{cc,cn}{l}(_, _, _, chunks, _, count) = m
    val () = take_clean_from{lb,lo,lt}(chunks, count, 0)
    prval () = fold@(m)
in
end

(* ---- Text out ---------------------------------------------------------------------- *)

(* The line without its newline: the span's bytes before a final newline. *)
fun bare_len{n,s,k:nat | n <= SZ_MAX; s + k <= n}(
    text: !BufN(n),
    s: int(s),
    k: int(k)
): [r:nat | r <= k] int(r) =
    if k > 0 then (
        if bufn_get(text, s + (k - 1)) = 10 then
            k - 1
        else
            k
    ) else
        0

fun line_bare{n,L:nat}(t: !TextOf(n, L), line: int, dst: &Buf >> _): void = let
    val+ TextOf(b, spans, count) = t
    val k = below(count, line)
in
    if k >= 0 then let
        val sp = arrayptr_get_at<Span(n)>(spans, i2sz(k))
        val r = bare_len(b, sp.off, sp.len)
    in
        buf_append_range(dst, b, sp.off, r)
    end else
        ()
end

implement merge_line(m, side, line, dst) = let
    val+ MergeOf(tb, to, tt, _, _, _) = m
in
    case+ side of
    | MergeBase() => line_bare(tb, line, dst)
    | MergeOurs() => line_bare(to, line, dst)
    | MergeTheirs() => line_bare(tt, line, dst)
end

fun end_line(dst: &Buf >> _): void = let
    val n = buf_len(dst)
in
    if n > 0 then (
        if buf_byte_is(dst, n - 1, 10) then
            ()
        else
            buf_push(dst, 10)
    ) else
        ()
end

(* The k lines from line i, each on a line of its own, newline kept. *)
fun append_run{n,L,i,k:nat | i + k <= L} .<k>. (
    t: !TextOf(n, L),
    i: int(i),
    k: int(k),
    dst: &Buf >> _
): void =
    if k = 0 then
        ()
    else let
        val+ TextOf(b, spans, _) = t
        val sp = arrayptr_get_at<Span(n)>(spans, i2sz(i))
        val () = end_line(dst)
        val () = buf_append_range(dst, b, sp.off, sp.len)
    in
        append_run(t, i + 1, k - 1, dst)
    end

(* The lines [lo, hi) of a text; a range that names no line of it appends nothing. *)
fun append_lines{n,L:nat}(t: !TextOf(n, L), lo: Edge(L), hi: Edge(L), dst: &Buf >> _): void =
    if lo >= 0 then (
        if hi > lo then
            append_run(t, lo, hi - lo, dst)
        else
            ()
    ) else
        ()

fun is_taken(c: MergeChoice): Toggle =
    case+ c of
    | ChoiceTaken() => On()
    | ChoicePending() => Off()
    | ChoiceRejected() => Off()

fun chunk_result{cb,co,ct,lb,lo,lt:nat}(
    tb: !TextOf(cb, lb),
    to: !TextOf(co, lo),
    tt: !TextOf(ct, lt),
    ch: Chunk(lb, lo, lt),
    dst: &Buf >> _
): void = let
    val blo = ch.blo
    val bhi = ch.bhi
    val olo = ch.olo
    val ohi = ch.ohi
    val tlo = ch.tlo
    val thi = ch.thi
in
    case+ ch.kind of
    | ChunkSame() => append_lines(tb, blo, bhi, dst)
    | ChunkAgreed() => (
            case+ ch.oc of
            | ChoiceTaken() => append_lines(to, olo, ohi, dst)
            | ChoicePending() => append_lines(tb, blo, bhi, dst)
            | ChoiceRejected() => append_lines(tb, blo, bhi, dst)
        )
    | ChunkOurs() => (
            case+ ch.oc of
            | ChoiceTaken() => append_lines(to, olo, ohi, dst)
            | ChoicePending() => append_lines(tb, blo, bhi, dst)
            | ChoiceRejected() => append_lines(tb, blo, bhi, dst)
        )
    | ChunkTheirs() => (
            case+ ch.tc of
            | ChoiceTaken() => append_lines(tt, tlo, thi, dst)
            | ChoicePending() => append_lines(tb, blo, bhi, dst)
            | ChoiceRejected() => append_lines(tb, blo, bhi, dst)
        )
    | ChunkConflict() => (
            case+ (is_taken(ch.oc), is_taken(ch.tc)) of
            | (On(), On()) => let
                    val () = append_lines(to, olo, ohi, dst)
                in
                    append_lines(tt, tlo, thi, dst)
                end
            | (On(), Off()) => append_lines(to, olo, ohi, dst)
            | (Off(), On()) => append_lines(tt, tlo, thi, dst)
            | (Off(), Off()) => append_lines(tb, blo, bhi, dst)
        )
end

fun result_from
    {cb,co,ct,lb,lo,lt:nat}
    {cc,cn,i:nat | cn <= cc; cc <= MERGE_CHUNKS; i <= cn}
    {l:addr}
    .<cn-i>.
(
    tb: !TextOf(cb, lb),
    to: !TextOf(co, lo),
    tt: !TextOf(ct, lt),
    chunks: !arrayptr(Chunk(lb, lo, lt), l, cc),
    cn: int(cn),
    i: int(i),
    dst: &Buf >> _
): void =
    if i >= cn then
        ()
    else let
        val () = chunk_result(tb, to, tt, chunk_at{lb,lo,lt}(chunks, i), dst)
    in
        result_from{cb,co,ct,lb,lo,lt}(tb, to, tt, chunks, cn, i + 1, dst)
    end

implement merge_result(m, dst) = let
    val () = buf_clear(dst)
    val+ @MergeOf{cb,co,ct,lb,lo,lt}{cc,cn}{l}(tb, to, tt, chunks, _, count) = m
    val () = result_from{cb,co,ct,lb,lo,lt}(tb, to, tt, chunks, count, 0, dst)
    prval () = fold@(m)
in
end
