(* merge3.sats: lines compared by their bytes, each side diffed against the base with
   Myers' O(ND) algorithm (after the common first and last lines), and the two hunk lists
   merged into chunks (as diff3 does: hunks that touch belong to one chunk). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "ui_workspace/merge/merge3.sats"

(* Beyond this many edits between a side and the base, the differing middle is one change. *)
macdef MAX_EDITS = 4000
macdef CHUNK_WORDS = 9
macdef HUNK_WORDS = 4

(* ---- Word tables ----------------------------------------------------------------- *)

fun wget(t: &Buf >> _, i: int): int = let
    val k = airlock_int(i)
in
    if k >= 0 then let
        val () = buf_index_var(t)
        val () = bufn_reserve(t, 4 * k + 4)
        val v = bufn_get32(t, k)
        val () = buf_unindex_var(t)
    in
        v
    end else
        0
end

fun wset(t: &Buf >> _, i: int, v: int): void = let
    val k = airlock_int(i)
in
    if k >= 0 then let
        val () = buf_index_var(t)
        val () = bufn_reserve(t, 4 * k + 4)
        val () = bufn_set32(t, k, v)
    in
        buf_unindex_var(t)
    end else
        ()
end

(* ---- Lines ------------------------------------------------------------------------ *)

(* Line starts from i on, then the end of the text: n lines give n + 1 words. *)
fun scan_lines{k:nat} .<k>. (left: int(k), text: !Buf, starts: &Buf >> _, i: int, n: int): int =
    if left = 0 then
        n
    else let
        val len = buf_len(text)
    in
        if ige(i, len) then
            n
        else let
            val nl = buf_find_byte(text, airlock_int(i), airlock_int(len), 10)
            val next = (if ige(nl, 0) then iadd(nl, 1) else len): int
            val () = wset(starts, iadd(n, 1), next)
        in
            scan_lines(left - 1, text, starts, next, iadd(n, 1))
        end
    end

(* The line starts of a text (word 0 is 0); the number of lines. *)
fun lines_of(text: !Buf, starts: &Buf >> _): int = let
    val () = wset(starts, 0, 0)
    val len = airlock_int(buf_len(text))
in
    if len >= 0 then
        scan_lines(len, text, starts, 0, 0)
    else
        0
end

fun line_eq(a: !Buf, al: &Buf >> _, i: int, b: !Buf, bl: &Buf >> _, j: int): bool = let
    val s = wget(al, i)
    val t = wget(bl, j)
    val n = isub(wget(al, iadd(i, 1)), s)
in
    ieq(n, isub(wget(bl, iadd(j, 1)), t)) andalso buf_range_eq(a, s, b, t, n)
end

(* ---- Diff: map[i] is the line of b matched to line i of a, or ~1 -------------------- *)

fun fill{k:nat} .<k>. (left: int(k), map: &Buf >> _, i: int, v: int): void =
    if left = 0 then
        ()
    else let
        val () = wset(map, i, v)
    in
        fill(left - 1, map, iadd(i, 1), v)
    end

fun common_prefix{k:nat} .<k>. (
    left: int(k),
    a: !Buf,
    al: &Buf >> _,
    na: int,
    b: !Buf,
    bl: &Buf >> _,
    nb: int,
    map: &Buf >> _,
    p: int
): int =
    if left = 0 then
        p
    else if ige(p, na) orelse ige(p, nb) then
        p
    else if not(line_eq(a, al, p, b, bl, p)) then
        p
    else let
        val () = wset(map, p, p)
    in
        common_prefix(left - 1, a, al, na, b, bl, nb, map, iadd(p, 1))
    end

fun common_suffix{k:nat} .<k>. (
    left: int(k),
    a: !Buf,
    al: &Buf >> _,
    na: int,
    b: !Buf,
    bl: &Buf >> _,
    nb: int,
    map: &Buf >> _,
    pre: int,
    s: int
): int =
    if left = 0 then
        s
    else let
        val i = isub(isub(na, 1), s)
        val j = isub(isub(nb, 1), s)
    in
        if ilt(i, pre) orelse ilt(j, pre) then
            s
        else if not(line_eq(a, al, i, b, bl, j)) then
            s
        else let
            val () = wset(map, i, j)
        in
            common_suffix(left - 1, a, al, na, b, bl, nb, map, pre, iadd(s, 1))
        end
    end

(* The furthest x on diagonal k of edit distance d is trace word row(d) + (k + d) / 2. *)
fun row_start(d: int): int = idiv(imul(d, iadd(d, 1)), 2)

fun trace_at(trace: &Buf >> _, d: int, k: int): int =
    wget(trace, iadd(row_start(d), idiv(iadd(k, d), 2)))

(* Whether diagonal k of step d came from diagonal k+1 (a line of b inserted). *)
fun from_above(trace: &Buf >> _, d: int, k: int): bool =
    if ieq(k, isub(0, d)) then
        true
    else if ieq(k, d) then
        false
    else
        ilt(trace_at(trace, isub(d, 1), isub(k, 1)), trace_at(trace, isub(d, 1), iadd(k, 1)))

(* The end of the run of equal lines from (x, y) in the middle part. *)
fun snake{r:nat} .<r>. (
    left: int(r),
    a: !Buf,
    al: &Buf >> _,
    b: !Buf,
    bl: &Buf >> _,
    pre: int,
    n: int,
    m: int,
    x: int,
    y: int
): int =
    if left = 0 then
        x
    else if ige(x, n) orelse ige(y, m) then
        x
    else if not(line_eq(a, al, iadd(pre, x), b, bl, iadd(pre, y))) then
        x
    else
        snake(left - 1, a, al, b, bl, pre, n, m, iadd(x, 1), iadd(y, 1))

(* One step d: every diagonal; the result is true once (n, m) is reached. *)
fun diagonals{r:nat} .<r>. (
    left: int(r),
    a: !Buf,
    al: &Buf >> _,
    b: !Buf,
    bl: &Buf >> _,
    pre: int,
    n: int,
    m: int,
    trace: &Buf >> _,
    d: int,
    k: int
): bool =
    if left = 0 then
        false
    else if igt(k, d) then
        false
    else let
        val x0 = (
            if ieq(d, 0) then
                0
            else if from_above(trace, d, k) then
                trace_at(trace, isub(d, 1), iadd(k, 1))
            else
                iadd(trace_at(trace, isub(d, 1), isub(k, 1)), 1)
        ): int
        val bound = airlock_int(iadd(n, 1))
        val x = (
            if bound >= 0 then
                snake(bound, a, al, b, bl, pre, n, m, x0, isub(x0, k))
            else
                x0
        ): int
        val () = wset(trace, iadd(row_start(d), idiv(iadd(k, d), 2)), x)
    in
        if ige(x, n) andalso ige(isub(x, k), m) then
            true
        else
            diagonals(left - 1, a, al, b, bl, pre, n, m, trace, d, iadd(k, 2))
    end

(* The first edit distance that reaches the end, or ~1 beyond the limit. *)
fun search{r:nat} .<r>. (
    left: int(r),
    a: !Buf,
    al: &Buf >> _,
    b: !Buf,
    bl: &Buf >> _,
    pre: int,
    n: int,
    m: int,
    trace: &Buf >> _,
    d: int
): int =
    if left = 0 then
        ~1
    else let
        val count = airlock_int(iadd(d, 1))
        val reached = (
            if count >= 0 then
                diagonals(count, a, al, b, bl, pre, n, m, trace, d, isub(0, d))
            else
                false
        ): bool
    in
        if reached then
            d
        else
            search(left - 1, a, al, b, bl, pre, n, m, trace, iadd(d, 1))
    end

(* Matches the equal lines from (x, y) back to (sx, sy). *)
fun match_back{r:nat} .<r>. (
    left: int(r),
    map: &Buf >> _,
    pre: int,
    x: int,
    y: int,
    sx: int,
    sy: int
): void =
    if left = 0 then
        ()
    else if igt(x, sx) andalso igt(y, sy) then let
        val () = wset(map, iadd(pre, isub(x, 1)), iadd(pre, isub(y, 1)))
    in
        match_back(left - 1, map, pre, isub(x, 1), isub(y, 1), sx, sy)
    end else
        ()

fun backtrack{r:nat} .<r>. (
    left: int(r),
    trace: &Buf >> _,
    map: &Buf >> _,
    pre: int,
    d: int,
    x: int,
    y: int
): void =
    if left = 0 then
        ()
    else if ile(d, 0) then let
        val steps = airlock_int(x)
    in
        if steps >= 0 then
            match_back(steps, map, pre, x, y, 0, 0)
        else
            ()
    end else let
        val k = isub(x, y)
        val above = from_above(trace, d, k)
        val pk = (if above then iadd(k, 1) else isub(k, 1)): int
        val px = trace_at(trace, isub(d, 1), pk)
        val py = isub(px, pk)
        val sx = (if above then px else iadd(px, 1)): int
        val sy = (if above then iadd(py, 1) else py): int
        val steps = airlock_int(x)
        val () =
            if steps >= 0 then
                match_back(steps, map, pre, x, y, sx, sy)
            else
                ()
    in
        backtrack(left - 1, trace, map, pre, isub(d, 1), px, py)
    end

fun myers(
    a: !Buf,
    al: &Buf >> _,
    b: !Buf,
    bl: &Buf >> _,
    map: &Buf >> _,
    pre: int,
    n: int,
    m: int
): void = let
    var trace: Buf = buf_make(64)
    val limit = airlock_int(imin(MAX_EDITS, iadd(n, m)))
    val d = (
        if limit >= 0 then
            search(limit + 1, a, al, b, bl, pre, n, m, trace, 0)
        else
            ~1
    ): int
    val steps = airlock_int(iadd(d, 1))
    val () =
        if steps > 0 then
            backtrack(steps, trace, map, pre, d, n, m)
        else
            ()
in
    buf_free(trace)
end

fun diff(
    a: !Buf,
    al: &Buf >> _,
    na: int,
    b: !Buf,
    bl: &Buf >> _,
    nb: int,
    map: &Buf >> _
): void = let
    val count = airlock_int(na)
    val () = if count >= 0 then fill(count, map, 0, ~1) else ()
    val fuel = airlock_int(iadd(imin(na, nb), 1))
in
    if fuel >= 0 then let
        val pre = common_prefix(fuel, a, al, na, b, bl, nb, map, 0)
        val suf = common_suffix(fuel, a, al, na, b, bl, nb, map, pre, 0)
        val n = isub(isub(na, pre), suf)
        val m = isub(isub(nb, pre), suf)
    in
        if igt(n, 0) andalso igt(m, 0) then
            myers(a, al, b, bl, map, pre, n, m)
        else
            ()
    end else
        ()
end

(* The hunks (blo, bhi, olo, ohi) of a map: the unmatched runs, in order. *)
fun skip_unmatched{r:nat} .<r>. (left: int(r), map: &Buf >> _, i: int, na: int): int =
    if left = 0 then
        i
    else if ige(i, na) then
        i
    else if ilt(wget(map, i), 0) then
        skip_unmatched(left - 1, map, iadd(i, 1), na)
    else
        i

fun hunks{r:nat} .<r>. (
    left: int(r),
    map: &Buf >> _,
    na: int,
    nb: int,
    out: &Buf >> _,
    count: int,
    i: int,
    j: int
): int =
    if left = 0 then
        count
    else if ige(i, na) andalso ige(j, nb) then
        count
    else if ilt(i, na) andalso ieq(wget(map, i), j) then
        hunks(left - 1, map, na, nb, out, count, iadd(i, 1), iadd(j, 1))
    else let
        val bound = airlock_int(iadd(na, 1))
        val i1 = (
            if bound >= 0 then
                skip_unmatched(bound, map, i, na)
            else
                i
        ): int
        val j1 = (if ilt(i1, na) then wget(map, i1) else nb): int
        val () = wset(out, imul(count, HUNK_WORDS), i)
        val () = wset(out, iadd(imul(count, HUNK_WORDS), 1), i1)
        val () = wset(out, iadd(imul(count, HUNK_WORDS), 2), j)
        val () = wset(out, iadd(imul(count, HUNK_WORDS), 3), j1)
    in
        hunks(left - 1, map, na, nb, out, iadd(count, 1), i1, j1)
    end

fun side_hunks(
    a: !Buf,
    al: &Buf >> _,
    na: int,
    b: !Buf,
    bl: &Buf >> _,
    nb: int,
    out: &Buf >> _
): int = let
    var map: Buf = buf_make(iadd(imul(na, 4), 4))
    val () = diff(a, al, na, b, bl, nb, map)
    val fuel = airlock_int(iadd(iadd(na, nb), 1))
    val n = (
        if fuel >= 0 then
            hunks(fuel, map, na, nb, out, 0, 0, 0)
        else
            0
    ): int
    val () = buf_free(map)
in
    n
end

(* ---- Chunks ------------------------------------------------------------------------ *)

fun kind_code(k: ChunkKind): int =
    case+ k of
    | ChunkSame() => 0
    | ChunkOurs() => 1
    | ChunkTheirs() => 2
    | ChunkAgreed() => 3
    | ChunkConflict() => 4

fun kind_of_code(c: int): ChunkKind =
    if ieq(c, 1) then
        ChunkOurs
    else if ieq(c, 2) then
        ChunkTheirs
    else if ieq(c, 3) then
        ChunkAgreed
    else if ieq(c, 4) then
        ChunkConflict
    else
        ChunkSame

fun put_chunk(
    chunks: &Buf >> _,
    c: int,
    kind: ChunkKind,
    blo: int,
    bhi: int,
    olo: int,
    ohi: int,
    tlo: int,
    thi: int
): void = let
    val at = imul(c, CHUNK_WORDS)
    val () = wset(chunks, at, kind_code(kind))
    val () = wset(chunks, iadd(at, 1), blo)
    val () = wset(chunks, iadd(at, 2), bhi)
    val () = wset(chunks, iadd(at, 3), olo)
    val () = wset(chunks, iadd(at, 4), ohi)
    val () = wset(chunks, iadd(at, 5), tlo)
    val () = wset(chunks, iadd(at, 6), thi)
    val () = wset(chunks, iadd(at, 7), 0)
in
    wset(chunks, iadd(at, 8), 0)
end

(* Whether ours [olo, ohi) and theirs [tlo, thi) are the same lines. *)
fun same_run{r:nat} .<r>. (
    left: int(r),
    a: !Buf,
    al: &Buf >> _,
    i: int,
    b: !Buf,
    bl: &Buf >> _,
    j: int
): bool =
    if left = 0 then
        true
    else if not(line_eq(a, al, i, b, bl, j)) then
        false
    else
        same_run(left - 1, a, al, iadd(i, 1), b, bl, iadd(j, 1))

(* A side's position in its hunk list: the next hunk, and lines gained so far. *)
typedef Side = @{
    at = int,
    gain = int
}

fun next_start(h: &Buf >> _, n: int, s: Side): int =
    if ilt(s.at, n) then
        wget(h, imul(s.at, HUNK_WORDS))
    else
        2000000000

(* Takes every hunk of one side that starts at or before the group's end. *)
fun absorb{r:nat} .<r>. (left: int(r), h: &Buf >> _, n: int, s: Side, hi: int): @(Side, int) =
    if left = 0 then
        @(s, hi)
    else if ige(s.at, n) then
        @(s, hi)
    else if igt(next_start(h, n, s), hi) then
        @(s, hi)
    else let
        val at = imul(s.at, HUNK_WORDS)
        val blo = wget(h, at)
        val bhi = wget(h, iadd(at, 1))
        val gain =
            iadd(s.gain, isub(isub(wget(h, iadd(at, 3)), wget(h, iadd(at, 2))), isub(bhi, blo)))
    in
        absorb(left - 1, h, n, @{at = iadd(s.at, 1), gain = gain}, imax(hi, bhi))
    end

(* Grows the group while either side has a hunk touching it. *)
fun grow{r:nat} .<r>. (
    left: int(r),
    oh: &Buf >> _,
    no: int,
    th: &Buf >> _,
    nt: int,
    o: Side,
    t: Side,
    hi: int
): @(Side, Side, int) =
    if left = 0 then
        @(o, t, hi)
    else let
        val fo = airlock_int(iadd(no, 1))
        val ft = airlock_int(iadd(nt, 1))
    in
        if fo < 0 then
            @(o, t, hi)
        else if ft < 0 then
            @(o, t, hi)
        else let
            val @(o1, hi1) = absorb(fo, oh, no, o, hi)
            val @(t1, hi2) = absorb(ft, th, nt, t, hi1)
        in
            if ieq(o1.at, o.at) andalso ieq(t1.at, t.at) then
                @(o1, t1, hi2)
            else
                grow(left - 1, oh, no, th, nt, o1, t1, hi2)
        end
    end

fun group_kind(
    ours: !Buf,
    ol: &Buf >> _,
    theirs: !Buf,
    tl: &Buf >> _,
    has_o: bool,
    has_t: bool,
    olo: int,
    ohi: int,
    tlo: int,
    thi: int
): ChunkKind =
    if has_o andalso not(has_t) then
        ChunkOurs
    else if has_t andalso not(has_o) then
        ChunkTheirs
    else let
        val n = airlock_int(isub(ohi, olo))
    in
        if n < 0 then
            ChunkConflict
        else if ine(isub(ohi, olo), isub(thi, tlo)) then
            ChunkConflict
        else if same_run(n, ours, ol, olo, theirs, tl, tlo) then
            ChunkAgreed
        else
            ChunkConflict
    end

(* The unchanged lines after the last change. *)
fun tail_chunk(chunks: &Buf >> _, count: int, bpos: int, nbase: int, o: Side, t: Side): int =
    if ilt(bpos, nbase) then let
        val () = put_chunk(
            chunks,
            count,
            ChunkSame,
            bpos,
            nbase,
            iadd(bpos, o.gain),
            iadd(nbase, o.gain),
            iadd(bpos, t.gain),
            iadd(nbase, t.gain)
        )
    in
        iadd(count, 1)
    end else
        count

(* The unchanged lines before a group at lo, when there are any. *)
fun gap_chunk(chunks: &Buf >> _, count: int, bpos: int, lo: int, o: Side, t: Side): int =
    if igt(lo, bpos) then let
        val () = put_chunk(
            chunks,
            count,
            ChunkSame,
            bpos,
            lo,
            iadd(bpos, o.gain),
            iadd(lo, o.gain),
            iadd(bpos, t.gain),
            iadd(lo, t.gain)
        )
    in
        iadd(count, 1)
    end else
        count

fun chunks_from{r:nat} .<r>. (
    left: int(r),
    ours: !Buf,
    ol: &Buf >> _,
    theirs: !Buf,
    tl: &Buf >> _,
    nbase: int,
    oh: &Buf >> _,
    no: int,
    th: &Buf >> _,
    nt: int,
    chunks: &Buf >> _,
    count: int,
    bpos: int,
    o: Side,
    t: Side
): int =
    if left = 0 then
        tail_chunk(chunks, count, bpos, nbase, o, t)
    else if ige(o.at, no) andalso ige(t.at, nt) then
        tail_chunk(chunks, count, bpos, nbase, o, t)
    else let
        val lo = imin(next_start(oh, no, o), next_start(th, nt, t))
        val count1 = gap_chunk(chunks, count, bpos, lo, o, t)
        val fuel = airlock_int(iadd(iadd(no, nt), 1))
    in
        if fuel < 0 then
            count1
        else let
            val @(o1, t1, hi) = grow(fuel, oh, no, th, nt, o, t, lo)
            val olo = iadd(lo, o.gain)
            and ohi = iadd(hi, o1.gain)
            val tlo = iadd(lo, t.gain)
            and thi = iadd(hi, t1.gain)
            val kind = group_kind(
                ours,
                ol,
                theirs,
                tl,
                igt(o1.at, o.at),
                igt(t1.at, t.at),
                olo,
                ohi,
                tlo,
                thi
            )
            val () = put_chunk(chunks, count1, kind, lo, hi, olo, ohi, tlo, thi)
        in
            chunks_from(
                left - 1,
                ours,
                ol,
                theirs,
                tl,
                nbase,
                oh,
                no,
                th,
                nt,
                chunks,
                iadd(count1, 1),
                hi,
                o1,
                t1
            )
        end
    end

implement merge_open(base, ours, theirs) = let
    var bl: Buf = buf_make(64)
    var ol: Buf = buf_make(64)
    var tl: Buf = buf_make(64)
    val nb = lines_of(base, bl)
    val no = lines_of(ours, ol)
    val nt = lines_of(theirs, tl)
    var oh: Buf = buf_make(64)
    var th: Buf = buf_make(64)
    val on = side_hunks(base, bl, nb, ours, ol, no, oh)
    val tn = side_hunks(base, bl, nb, theirs, tl, nt, th)
    var chunks: Buf = buf_make(64)
    val fuel = airlock_int(iadd(iadd(on, tn), 1))
    val count = (
        if fuel >= 0 then
            chunks_from(
                fuel,
                ours,
                ol,
                theirs,
                tl,
                nb,
                oh,
                on,
                th,
                tn,
                chunks,
                0,
                0,
                @{at = 0, gain = 0},
                @{at = 0, gain = 0}
            )
        else
            0
    ): int
    val () = buf_free(oh)
    val () = buf_free(th)
in
    MergeOf(base, ours, theirs, bl, ol, tl, chunks, count)
end

implement merge_free(m) = let
    val+ ~MergeOf(b, o, t, bl, ol, tl, chunks, _) = m
    val () = buf_free(b)
    val () = buf_free(o)
    val () = buf_free(t)
    val () = buf_free(bl)
    val () = buf_free(ol)
    val () = buf_free(tl)
in
    buf_free(chunks)
end

implement merge_chunks(m) = let
    val+ MergeOf(_, _, _, _, _, _, _, count) = m
    val n = airlock_int(count)
in
    if n >= 0 then n else 0
end

implement merge_chunk(m, c) = let
    val+ @MergeOf(_, _, _, _, _, _, chunks, _) = m
    val at = imul(c, CHUNK_WORDS)
    val r = @{
        kind = kind_of_code(wget(chunks, at)),
        blo = wget(chunks, iadd(at, 1)),
        bhi = wget(chunks, iadd(at, 2)),
        olo = wget(chunks, iadd(at, 3)),
        ohi = wget(chunks, iadd(at, 4)),
        tlo = wget(chunks, iadd(at, 5)),
        thi = wget(chunks, iadd(at, 6))
    }
    prval () = fold@(m)
in
    r
end

fun choice_code(side: MergeSide): int =
    case+ side of
      MergeBase() => 0
    | MergeOurs() => 7
    | MergeTheirs() => 8

fun choice_of(v: int): MergeChoice =
    if ieq(v, 1) then
        ChoiceTaken
    else if ieq(v, 2) then
        ChoiceRejected
    else
        ChoicePending

fun word_of_choice(m: !Merge >> _, at: int): int = let
    val+ @MergeOf(_, _, _, _, _, _, chunks, _) = m
    val v = wget(chunks, at)
    prval () = fold@(m)
in
    v
end

fun set_word(m: !Merge >> _, at: int, v: int): void = let
    val+ @MergeOf(_, _, _, _, _, _, chunks, _) = m
    val () = wset(chunks, at, v)
    prval () = fold@(m)
in
end

implement merge_choice(m, c, side) =
    case+ side of
    | MergeBase() => ChoicePending
    | MergeOurs() => choice_of(word_of_choice(m, iadd(imul(c, CHUNK_WORDS), choice_code(side))))
    | MergeTheirs() => choice_of(word_of_choice(m, iadd(imul(c, CHUNK_WORDS), choice_code(side))))

fun changes_side(kind: ChunkKind, side: MergeSide): bool =
    case+ kind of
    | ChunkSame() => false
    | ChunkOurs() => (
            case+ side of
              MergeOurs() => true
            | MergeTheirs() => false
            | MergeBase() => false
        )
    | ChunkTheirs() => (
            case+ side of
              MergeTheirs() => true
            | MergeOurs() => false
            | MergeBase() => false
        )
    | ChunkAgreed() => (
            case+ side of
              MergeBase() => false
            | MergeOurs() => true
            | MergeTheirs() => true
        )
    | ChunkConflict() => (
            case+ side of
              MergeBase() => false
            | MergeOurs() => true
            | MergeTheirs() => true
        )

implement merge_choose(m, c, side, take) = let
    val chunk = merge_chunk(m, c)
    val v = (if take then 1 else 2): int
    val at = imul(c, CHUNK_WORDS)
in
    if not(changes_side(chunk.kind, side)) then
        ()
    else
        case+ chunk.kind of
        | ChunkAgreed() => (set_word(m, iadd(at, 7), v); set_word(m, iadd(at, 8), v))
        | ChunkSame() => ()
        | ChunkOurs() => set_word(m, iadd(at, choice_code(side)), v)
        | ChunkTheirs() => set_word(m, iadd(at, choice_code(side)), v)
        | ChunkConflict() => set_word(m, iadd(at, choice_code(side)), v)
end

fun undecided(m: !Merge >> _, c: int, side: MergeSide): int =
    case+ merge_choice(m, c, side) of
      ChoicePending() => 1
    | ChoiceTaken() => 0
    | ChoiceRejected() => 0

fun pending_of(m: !Merge >> _, c: int): int = let
    val chunk = merge_chunk(m, c)
in
    case+ chunk.kind of
    | ChunkSame() => 0
    | ChunkOurs() => undecided(m, c, MergeOurs)
    | ChunkTheirs() => undecided(m, c, MergeTheirs)
    | ChunkAgreed() => undecided(m, c, MergeOurs)
    | ChunkConflict() => iadd(undecided(m, c, MergeOurs), undecided(m, c, MergeTheirs))
end

fun pending_from{r:nat} .<r>. (left: int(r), m: !Merge >> _, c: int, sum: int): int =
    if left = 0 then
        sum
    else
        pending_from(left - 1, m, iadd(c, 1), iadd(sum, pending_of(m, c)))

implement merge_pending(m) = let
    val n = merge_chunks(m)
    val sum = airlock_int(pending_from(n, m, 0, 0))
in
    if sum >= 0 then sum else 0
end

fun take_if_pending(m: !Merge >> _, c: int, side: MergeSide): void =
    if ieq(undecided(m, c, side), 1) then
        merge_choose(m, c, side, true)
    else
        ()

fun take_clean_from{r:nat} .<r>. (left: int(r), m: !Merge >> _, c: int): void =
    if left = 0 then
        ()
    else let
        val chunk = merge_chunk(m, c)
        val () = (
            case+ chunk.kind of
            | ChunkSame() => ()
            | ChunkConflict() => ()
            | ChunkOurs() => take_if_pending(m, c, MergeOurs)
            | ChunkTheirs() => take_if_pending(m, c, MergeTheirs)
            | ChunkAgreed() => take_if_pending(m, c, MergeOurs)
        )
    in
        take_clean_from(left - 1, m, iadd(c, 1))
    end

implement merge_take_clean(m) = let
    val n = airlock_int(merge_chunks(m))
in
    if n >= 0 then take_clean_from(n, m, 0) else ()
end

fun append_line(
    text: !Buf,
    starts: &Buf >> _,
    line: int,
    dst: &Buf >> _,
    keep_newline: bool
): void = let
    val s = wget(starts, line)
    val e = wget(starts, iadd(line, 1))
    val cut = (
        if not(keep_newline) andalso igt(e, s) andalso buf_byte_is(text, isub(e, 1), 10) then
            isub(e, 1)
        else
            e
    ): int
in
    if igt(cut, s) then
        buf_append_at(dst, text, s, isub(cut, s))
    else
        ()
end

implement merge_line(m, side, line, dst) = let
    val+ @MergeOf(b, o, t, bl, ol, tl, _, _) = m
    val () = (
        case+ side of
        | MergeBase() => append_line(b, bl, line, dst, false)
        | MergeOurs() => append_line(o, ol, line, dst, false)
        | MergeTheirs() => append_line(t, tl, line, dst, false)
    )
    prval () = fold@(m)
in
end

fun end_line(dst: &Buf >> _): void = let
    val n = buf_len(dst)
in
    if igt(n, 0) andalso not(buf_byte_is(dst, isub(n, 1), 10)) then
        buf_push(dst, 10)
    else
        ()
end

fun append_run{r:nat} .<r>. (
    left: int(r),
    text: !Buf,
    starts: &Buf >> _,
    line: int,
    dst: &Buf >> _
): void =
    if left = 0 then
        ()
    else let
        val () = end_line(dst)
        val () = append_line(text, starts, line, dst, true)
    in
        append_run(left - 1, text, starts, iadd(line, 1), dst)
    end

fun append_lines(m: !Merge >> _, side: MergeSide, lo: int, hi: int, dst: &Buf >> _): void = let
    val n = airlock_int(isub(hi, lo))
in
    if n > 0 then let
        val+ @MergeOf(b, o, t, bl, ol, tl, _, _) = m
        val () = (
            case+ side of
            | MergeBase() => append_run(n, b, bl, lo, dst)
            | MergeOurs() => append_run(n, o, ol, lo, dst)
            | MergeTheirs() => append_run(n, t, tl, lo, dst)
        )
        prval () = fold@(m)
    in
    end else
        ()
end

fun taken(m: !Merge >> _, c: int, side: MergeSide): bool =
    case+ merge_choice(m, c, side) of
      ChoiceTaken() => true
    | ChoicePending() => false
    | ChoiceRejected() => false

fun chunk_result(m: !Merge >> _, c: int, dst: &Buf >> _): void = let
    val k = merge_chunk(m, c)
    val ours = taken(m, c, MergeOurs)
    val theirs = taken(m, c, MergeTheirs)
in
    case+ k.kind of
    | ChunkSame() => append_lines(m, MergeBase, k.blo, k.bhi, dst)
    | ChunkAgreed() =>
        if ours then
            append_lines(m, MergeOurs, k.olo, k.ohi, dst)
        else
            append_lines(m, MergeBase, k.blo, k.bhi, dst)
    | ChunkOurs() =>
        if ours then
            append_lines(m, MergeOurs, k.olo, k.ohi, dst)
        else
            append_lines(m, MergeBase, k.blo, k.bhi, dst)
    | ChunkTheirs() =>
        if theirs then
            append_lines(m, MergeTheirs, k.tlo, k.thi, dst)
        else
            append_lines(m, MergeBase, k.blo, k.bhi, dst)
    | ChunkConflict() =>
        if not(ours) andalso not(theirs) then
            append_lines(m, MergeBase, k.blo, k.bhi, dst)
        else let
            val () =
                if ours then
                    append_lines(m, MergeOurs, k.olo, k.ohi, dst)
                else
                    ()
        in
            if theirs then
                append_lines(m, MergeTheirs, k.tlo, k.thi, dst)
            else
                ()
        end
end

fun result_from{r:nat} .<r>. (left: int(r), m: !Merge >> _, c: int, dst: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = chunk_result(m, c, dst)
    in
        result_from(left - 1, m, iadd(c, 1), dst)
    end

implement merge_result(m, dst) = let
    val () = buf_clear(dst)
    val n = airlock_int(merge_chunks(m))
in
    if n >= 0 then result_from(n, m, 0, dst) else ()
end
