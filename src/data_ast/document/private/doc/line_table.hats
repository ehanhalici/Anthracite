(* The line table of the document: the start of each line of the text, a typed array with room for
   c >= n starts of a table of n lines, so a stored start is a size by its type and is read with
   no check. An edit moves the starts after it; a start moved out of the sizes is met where it is
   moved (line_moved), once, and is reported there. *)
datavtype LineTableOf(int,int) =
    | {n,c:nat | n <= c; c <= DOC_LINE_MAX}{l:addr} LINES(n, c) of (
          arrayptr(Sz, l, c),
          int(c),
          int(n)
      )

vtypedef LineTable = [n,c:nat | n <= c; c <= DOC_LINE_MAX] LineTableOf(n, c)

macdef LINES_ROOM_INITIAL = 64
(* The room a whole text is scanned into. *)
macdef LINES_ROOM_TEXT = 1024

(* The table of an empty text: one line, at 0. *)
fun lines_make():<1> LineTable =
    LINES(mem_array_make_elt<Sz>(i2sz(LINES_ROOM_INITIAL), 0), LINES_ROOM_INITIAL, 1)

fun lines_free(lines: LineTable):<1> void = let
    val+ ~LINES(starts, room, _) = lines
in
    mem_array_free<Sz>(starts, i2sz(room))
end

fn lines_count{n,c:nat}(lines: !LineTableOf(n, c)):<> [n <= DOC_LINE_MAX] int(n) = let
    val+ LINES(_, _, n) = lines
in
    n
end

(* The start of line i. A line past the table has no start: 0, as the interface documents. *)
fn lines_start{n,c:nat}(lines: !LineTableOf(n, c), i: Nat):<!ntm> Sz = let
    val+ LINES(starts, _, n) = lines
in
    if i < n then
        arrayptr_get_at_gint<Sz>(starts, i)
    else
        0
end

(* Room for k lines: a table with less at least doubles, up to every line there may be. *)
fun lines_widen{n,c,k:nat | k <= DOC_LINE_MAX}(
    lines: &LineTableOf(n, c) >> LineTableOf(n, c2),
    k: int(k)
):<1> #[c2:nat | k <= c2; c <= c2; c2 <= DOC_LINE_MAX] void = let
    val+ @LINES(starts, room, _) = lines
    val held = room
in
    if k <= held then let
        prval () = fold@(lines)
    in
    end else let
        val wider = max(k, min(arith_mul(held, 2), DOC_LINE_LIMIT))
        val () = starts := mem_array_grow<Sz>(starts, i2sz(held), i2sz(wider), 0)
        val () = room := wider
        prval () = fold@(lines)
    in
    end
end

(* One more line, at `start`. The table of more lines than DOC_LINE_MAX is past SZ_MAX bytes: mem
   refuses the request and ends the process. *)
fun lines_push(lines: &LineTable >> _, start: Sz):<1> void = let
    val more = arith_add(lines_count(lines), 1)
in
    if line_count_fits(more) then let
        val () = lines_widen(lines, more)
        val+ @LINES(starts, _, n) = lines
        val () = arrayptr_set_at_gint<Sz>(starts, n, start)
        val () = n := more
    in
        fold@(lines)
    end else
        mem_array_admit(i2sz(arith_add(SZ_MAX_VALUE, 1)))
end

(* The table left with the first line alone, its room kept. *)
fun lines_restart(lines: &LineTable >> _):<1> void = let
    val () = lines_widen(lines, 1)
    val+ @LINES(starts, _, n) = lines
    val () = arrayptr_set_at_gint<Sz>(starts, 0, 0)
    val () = n := 1
in
    fold@(lines)
end

(* ---- the lines of a whole text ---- *)

(* Line starts of the physical byte range [from, to) of the gap buffer: each newline at physical
   position r starts a line at logical position r + base + 1. buf_find_byte is the total scan (its
   result is ~1 or an index inside the range), so no byte offset is checked here. Every hit moves
   from past itself, so the range still to scan is the measure. The range is [from + base,
   to + base) of the text, so r + base + 1 is a position of it. *)
fun lines_scan{f,e,b:int | 0 <= f; f <= e; e <= SZ_MAX; ~SZ_MAX <= b; b <= 0; 0 <= f + b} .<e-f>. (
    lines: &LineTable >> _,
    gap: !Buf,
    from: int(f),
    to: int(e),
    base: int(b)
):<1> void = let
    val r = buf_find_byte(gap, from, to, 10)
in
    if r < 0 then
        ()
    else let
        val () = lines_push(lines, arith_add(arith_add(r, base), 1))
    in
        lines_scan(lines, gap, arith_add(r, 1), to, base)
    end
end

(* The bytes before the gap are [0, lo), those after it [hi, hi + t - lo) (lo <= hi, lo <= t,
   t + hi - lo is within the capacity, a size: the owner's type). *)
fun lines_of_text{t,lo:nat}(lines: &LineTable >> _, g: !GapOf(t, lo)):<1> void =
    case+ g of
    | @GAP(b, lo, hi, len) => let
            val () = buf_unindex_var(b)
            val () = lines_restart(lines)
            val () = lines_widen(lines, LINES_ROOM_TEXT)
            val () = lines_scan(lines, b, 0, lo, 0)
            val () = lines_scan(lines, b, hi, arith_add(hi, arith_sub(len, lo)), arith_sub(lo, hi))
            val () = bn_back(b, len + hi - lo)
        in
            fold@(g)
        end

(* ---- the line of an offset ---- *)

(* A binary search over the lines [lo, hi] of the table: mid lies in [lo, hi], and the range shrinks
   by one at least per step, so its width is the measure. The best line so far is 0 or below lo, so
   the answer is 0 or at most hi. *)
fun lines_search
    {n,c:nat | n <= DOC_LINE_MAX}
    {lo,b:nat | b == 0 || b < lo}
    {hi:int | hi + 1 >= lo; hi < n}
    .<hi+1-lo>.
(
    lines: !LineTableOf(n, c),
    off: Sz,
    lo: int(lo),
    hi: int(hi),
    best: int(b)
):<!ntm> [r:nat | r == 0 || r <= hi] int(r) =
    if lo > hi then
        best
    else let
        val mid = arith_add(lo, arith_ndiv(arith_sub(hi, lo), 2))
    in
        if lines_start(lines, mid) <= off then
            lines_search(lines, off, arith_add(mid, 1), hi, mid)
        else
            lines_search(lines, off, lo, arith_sub(mid, 1), best)
    end

(* The line holding off: the search range [0, n - 1] holds them, so the answer is a line of the
   table (0 when it has none). *)
fun lines_holding{n,c:nat | n <= DOC_LINE_MAX}(
    lines: !LineTableOf(n, c),
    off: Sz
):<!ntm> [l:nat | l == 0 || l < n] int(l) = let
    val n = lines_count(lines)
in
    if n <= 1 then
        0
    else if off = 0 then
        0
    else
        lines_search(lines, off, 0, arith_sub(n, 1), 0)
end

(* The line holding off, walking on from `line`, which starts at off or before it: the lines after
   it are the measure. *)
fun lines_walk_to{n,c:nat | n <= DOC_LINE_MAX}{l:nat | l < n} .<n-l>. (
    lines: !LineTableOf(n, c),
    n: int(n),
    line: int(l),
    off: Sz
):<!ntm> [r:nat | r < n] int(r) = let
    val next = arith_add(line, 1)
in
    if next >= n then
        line
    else if lines_start(lines, next) > off then
        line
    else
        lines_walk_to(lines, n, next, off)
end

(* The first line in [cur, n) that starts after off, or n: the lines left are the measure. *)
fun lines_first_after{n,c:nat | n <= DOC_LINE_MAX}{k:nat | k <= n} .<n-k>. (
    lines: !LineTableOf(n, c),
    n: int(n),
    cur: int(k),
    off: Nat
):<!ntm> [r:nat | k <= r; r <= n] int(r) =
    if cur >= n then
        n
    else if lines_start(lines, cur) <= off then
        lines_first_after(lines, n, arith_add(cur, 1), off)
    else
        cur

(* ---- the lines after an edit ---- *)

(* A line start moved by the length change of an edit. The lines after an edit start after the bytes
   it removed, so the moved start is a place of the new text; the table does not prove that its
   lines are in order, so one moved out of the sizes is reported here and stored as 0. *)
fun line_moved(reports: &WorkReports >> _, start: Sz, delta: DocDelta):<!ntm,!wrt> Sz = let
    val v = arith_add(start, delta)
in
    if v < 0 then let
        val () = work_reports_add(reports, ReportStoredValue("negative", "line_start", v))
    in
        0
    end else if v > SZ_MAX_VALUE then let
        val () = work_reports_add(reports, ReportStoredValue("beyond_size", "line_start", v))
    in
        0
    end else
        v
end

(* The starts [i, n) moved, each to the place g before its own. *)
fun lines_move_back{l:addr}{c,n,i,g:nat | g <= i; i <= n; n <= c; c <= DOC_LINE_MAX} .<n-i>. (
    starts: !arrayptr(Sz, l, c),
    reports: &WorkReports >> _,
    i: int(i),
    n: int(n),
    g: int(g),
    delta: DocDelta
):<!ntm,!wrt> void =
    if i < n then let
        val moved = line_moved(reports, arrayptr_get_at_gint<Sz>(starts, i), delta)
        val () = arrayptr_set_at_gint<Sz>(starts, arith_sub(i, g), moved)
    in
        lines_move_back(starts, reports, arith_add(i, 1), n, g, delta)
    end else
        ()

(* The starts [first, i) moved, each to the place g after its own, the last one first. *)
fun lines_move_on{l:addr}{c,f,i,g:nat | f <= i; i + g <= c; c <= DOC_LINE_MAX} .<i-f>. (
    starts: !arrayptr(Sz, l, c),
    reports: &WorkReports >> _,
    first: int(f),
    i: int(i),
    g: int(g),
    delta: DocDelta
):<!ntm,!wrt> void =
    if i > first then let
        val j = arith_sub(i, 1)
        val moved = line_moved(reports, arrayptr_get_at_gint<Sz>(starts, j), delta)
        val () = arrayptr_set_at_gint<Sz>(starts, arith_add(j, g), moved)
    in
        lines_move_on(starts, reports, first, j, g, delta)
    end else
        ()

(* Every newline at j in [j, e) starts a line at j + 1: its start goes to place k, and to the ones
   after it for the next, for the `left` newlines counted in the same range (newlines_in). *)
fun lines_put_newlines
    {t,lo,e,j:nat | j <= e; e <= t; t <= SZ_MAX}
    {l:addr}
    {c,k,a:nat | k + a <= c; c <= DOC_LINE_MAX}
    .<e-j>.
(
    starts: !arrayptr(Sz, l, c),
    gap: !GapOf(t, lo),
    j: int(j),
    e: int(e),
    k: int(k),
    left: int(a)
):<!ntm,!wrt> void =
    if j >= e then
        ()
    else if left = 0 then
        ()
    else let
        val next = arith_add(j, 1)
    in
        if gap_byte(gap, j) = 10 then let
            val () = arrayptr_set_at_gint<Sz>(starts, k, next)
        in
            lines_put_newlines(starts, gap, next, e, arith_add(k, 1), arith_sub(left, 1))
        end else
            lines_put_newlines(starts, gap, next, e, k, left)
    end

(* The lines [keep, tail) give way to the `added` ones the new bytes [at, e) start; the lines after
   them move by delta. More lines than a table holds are reported and the table is kept. *)
fun lines_splice
    {t,lo,a,e:nat | a <= e; e <= t; t <= SZ_MAX}
    {n,c,k,l:nat | k <= l; l <= n; n <= c; c <= DOC_LINE_MAX}
    {ad:nat | ad <= SZ_MAX}
(
    lines: &LineTableOf(n, c) >> LineTable,
    gap: !GapOf(t, lo),
    reports: &WorkReports >> _,
    keep: int(k),
    tail: int(l),
    added: int(ad),
    delta: DocDelta,
    at: int(a),
    e: int(e)
):<1> void = let
    val n = lines_count(lines)
    val deleted = arith_sub(tail, keep)
    val total = arith_sub(arith_add(n, added), deleted)
in
    if line_count_fits(total) then let
        val () = lines_widen(lines, total)
        val+ @LINES(starts, _, count) = lines
        val () =
            if added > deleted then
                lines_move_on(starts, reports, tail, n, arith_sub(added, deleted), delta)
            else
                lines_move_back(starts, reports, tail, n, arith_sub(deleted, added), delta)
        val () = lines_put_newlines(starts, gap, at, e, keep, added)
        val () = count := total
    in
        fold@(lines)
    end else
        work_reports_add(reports, ReportLinesOutsideCapacity())
end

(* The newlines in [j, e), added to cnt: the bytes left are the measure, and the count is at most the
   bytes passed. *)
fun newlines_in{t,lo,e,j,c:nat | c <= j; j <= e; e <= t; t <= SZ_MAX} .<e-j>. (
    gap: !GapOf(t, lo),
    j: int(j),
    e: int(e),
    cnt: int(c)
):<> [r:nat | r <= e] int(r) =
    if j >= e then
        cnt
    else if gap_byte(gap, j) = 10 then
        newlines_in(gap, arith_add(j, 1), e, arith_add(cnt, 1))
    else
        newlines_in(gap, arith_add(j, 1), e, cnt)

(* The table after newlen bytes at `at`, all in the text, replaced oldlen bytes: the lines that began
   after `at` and by the end of the removed bytes go, those the new bytes start come, and the ones
   after them move. *)
fun lines_follow_edit{t,lo,a,w:nat | a + w <= t; t <= SZ_MAX}{n,c:nat | n <= c; c <= DOC_LINE_MAX}(
    lines: &LineTableOf(n, c) >> LineTable,
    gap: !GapOf(t, lo),
    reports: &WorkReports >> _,
    at: int(a),
    oldlen: Sz,
    newlen: int(w)
):<1> void = let
    val n = lines_count(lines)
    val holding = lines_holding(lines, at)
    val keep = lines_first_after(lines, n, holding, at)
    val tail = lines_first_after(lines, n, keep, arith_add(at, oldlen))
    val e = arith_add(at, newlen)
    val added = newlines_in(gap, at, e, 0)
in
    lines_splice(lines, gap, reports, keep, tail, added, arith_sub(newlen, oldlen), at, e)
end
