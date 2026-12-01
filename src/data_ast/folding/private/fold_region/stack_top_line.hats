(* The scan stack: one typed frame per open block of a document of L lines.
   A frame's line and furthest line are line indices (< L) and its rank a
   heading rank, so every value read back keeps the range it was written with
   and the region arithmetic below is proven without a run-time check. *)
typedef FoldLine(L:int) = [i:nat | i < L] int(i)
typedef FoldRank = [r:nat | r <= HEADING_MAX] int(r)

typedef FoldFrame(L:int) = @{
    line = FoldLine(L),
    ind = [k:nat] int(k),
    rank = FoldRank,
    last = FoldLine(L)
}

(* n frames in use of the c allocated (c stays a size, so growth by doubling
   is proven while c <= SZ_MAX / 2). The count is a field of its own range so a
   push or pop updates it in place; growth rebuilds the owner. *)
datavtype FoldStack(int) =
    {L:int}{c:nat | 1 <= c; c <= SZ_MAX}{l:addr} FoldStackOf(L) of (
        arrayptr(FoldFrame(L), l, c),
        int(c),
        [n:nat | n <= c] int(n)
    )

fun stack_make{L:pos}(seed: FoldFrame(L)): FoldStack(L) =
    FoldStackOf(
        arrayptr_make_elt<FoldFrame(L)>(i2sz(INITIAL_STACK_FRAMES), seed),
        INITIAL_STACK_FRAMES,
        0
    )

fun stack_free{L:int}(stk: FoldStack(L)): void = let
    val+ ~FoldStackOf(frames, c, n) = stk
in
    arrayptr_free(frames)
end

fun stack_count{L:int}(stk: !FoldStack(L)): [n:nat | n <= SZ_MAX] int(n) = let
    val+ FoldStackOf(frames, c, n) = stk
in
    n
end

fun copy_frames{L:int}{c1,c2,n,i:nat | n <= c1; n <= c2; n <= SZ_MAX; i <= n}{l1,l2:addr} .<n-i>. (
    source: !arrayptr(FoldFrame(L), l1, c1),
    target: !arrayptr(FoldFrame(L), l2, c2),
    i: int(i),
    n: int(n)
): void =
    if i < n then let
        val () = arrayptr_set_at<FoldFrame(L)>(
            target,
            i2sz(i),
            arrayptr_get_at<FoldFrame(L)>(source, i2sz(i))
        )
    in
        copy_frames{L}(source, target, i + 1, n)
    end else
        ()

fun stack_grow{L:int}(stk: &FoldStack(L) >> _, f: FoldFrame(L)): void = let
    val+ ~FoldStackOf(frames, c, n) = stk
in
    if c <= SZ_MAX_VALUE / 2 then let
        val grown = arrayptr_make_elt<FoldFrame(L)>(i2sz(2 * c), f)
        val () = copy_frames{L}(frames, grown, 0, n)
        val () = arrayptr_free(frames)
    in
        stk := FoldStackOf(grown, 2 * c, n + 1)
    end else let
        val () = fold_rejected("fold_stack", "too_many_frames", "line", f.line)
    in
        stk := FoldStackOf(frames, c, n)
    end
end

(* Push one frame; a full stack doubles. A stack of SZ_MAX frames cannot grow:
   the frame is rejected visibly (the scan keeps the frames it holds). *)
fun stack_push{L:int}(stk: &FoldStack(L) >> _, f: FoldFrame(L)): void =
    case+ stk of
    | @FoldStackOf(frames, c, n) =>
        if n < c then let
            val () = arrayptr_set_at<FoldFrame(L)>(frames, i2sz(n), f)
            val () = n := n + 1
            prval () = fold@(stk)
        in
        end else let
            prval () = fold@(stk)
        in
            stack_grow(stk, f)
        end

(* The rank / indent of the top frame, or 0 / ~1 when the stack is empty. *)
fun stack_top_rank{L:int}(stk: !FoldStack(L)): FoldRank = let
    val+ FoldStackOf(frames, c, n) = stk
in
    if n > 0 then
        (arrayptr_get_at<FoldFrame(L)>(frames, i2sz(n - 1))).rank
    else
        0
end

fun stack_top_ind{L:int}(stk: !FoldStack(L)): [k:int | k >= ~1] int(k) = let
    val+ FoldStackOf(frames, c, n) = stk
in
    if n > 0 then
        (arrayptr_get_at<FoldFrame(L)>(frames, i2sz(n - 1))).ind
    else
        ~1
end

(* The top frame's furthest line becomes at least line (no frame: nothing). *)
fun stack_extend_last{L:int}(stk: !FoldStack(L), line: FoldLine(L)): void = let
    val+ FoldStackOf(frames, c, n) = stk
in
    if n > 0 then let
        var top = arrayptr_get_at<FoldFrame(L)>(frames, i2sz(n - 1))
        val () = top.last := max(top.last, line)
    in
        arrayptr_set_at<FoldFrame(L)>(frames, i2sz(n - 1), top)
    end else
        ()
end

(* The region a closed frame owns: a heading runs to the closing line, an
   indented block to one past its furthest line. *)
fun frame_region{nD1,tD1:nat}{L:int | L <= SZ_MAX}{k:nat | k <= L}(
    f: FoldFrame(L),
    regions: &Buf >> _,
    close_line: int(k),
    d: !DocOf(nD1, tD1)
): void =
    if f.rank > 0 then
        fold_region_append(regions, f.line, close_line, doc_line_start(d, f.line), FR_HEADING)
    else if f.last > f.line then
        fold_region_append(regions, f.line, f.last + 1, doc_line_start(d, f.line), FR_PLAIN)
    else
        ()

(* Close the top frame: its furthest line carries to the frame below, and the
   region it owns is recorded. *)
fun stack_pop_one{nD1,tD1:nat}{L:int | L <= SZ_MAX}{k:nat | k <= L}(
    stk: &FoldStack(L) >> _,
    regions: &Buf >> _,
    close_line: int(k),
    d: !DocOf(nD1, tD1)
): void =
    case+ stk of
    | @FoldStackOf(frames, c, n) =>
        if n > 0 then let
            val f = arrayptr_get_at<FoldFrame(L)>(frames, i2sz(n - 1))
            val () = n := n - 1
            prval () = fold@(stk)
            val () = stack_extend_last(stk, f.last)
        in
            frame_region{nD1,tD1}{L}(f, regions, close_line, d)
        end else let
            prval () = fold@(stk)
        in
        end

(* left = frames on the stack; every recursive step pops exactly one frame. *)
fun stack_unwind_heading_left{nD1,tD1:nat}{L:int | L <= SZ_MAX}{k:nat}{i:nat | i < L} .<k>. (
    left: int(k),
    stk: &FoldStack(L) >> _,
    regions: &Buf >> _,
    rank: FoldRank,
    cur_line: int(i),
    d: !DocOf(nD1, tD1)
): void =
    if left = 0 then
        ()
    else let
        val top_r = stack_top_rank(stk)
    in
        if top_r > 0 andalso top_r < rank then
            ()
        else let
            val () = stack_pop_one(stk, regions, cur_line, d)
        in
            stack_unwind_heading_left(left - 1, stk, regions, rank, cur_line, d)
        end
    end

fun stack_unwind_indent_left{nD1,tD1:nat}{L:int | L <= SZ_MAX}{k:nat}{i:nat | i < L} .<k>. (
    left: int(k),
    stk: &FoldStack(L) >> _,
    regions: &Buf >> _,
    ind: [r:nat] int(r),
    cur_line: int(i),
    d: !DocOf(nD1, tD1)
): void =
    if left = 0 then
        ()
    else let
        val top_r = stack_top_rank(stk)
        val top_i = stack_top_ind(stk)
    in
        if top_r > 0 orelse top_i < ind then
            stack_extend_last(stk, cur_line)
        else let
            val () = stack_pop_one(stk, regions, cur_line, d)
        in
            stack_unwind_indent_left(left - 1, stk, regions, ind, cur_line, d)
        end
    end

fun stack_drain_all_left{nD1,tD1:nat}{L:nat | L <= SZ_MAX}{k:nat} .<k>. (
    left: int(k),
    stk: &FoldStack(L) >> _,
    regions: &Buf >> _,
    nlines: int(L),
    d: !DocOf(nD1, tD1)
): void =
    if left = 0 then
        ()
    else let
        val () = stack_pop_one(stk, regions, nlines, d)
    in
        stack_drain_all_left(left - 1, stk, regions, nlines, d)
    end

fun process_indented_line
    {nD1:nat}
    {tD1:nat | tD1 <= FOLD_TEXT_MAX}
    {L:int | L <= SZ_MAX}
    {i:nat | i < L}
    {p,e:nat}
(
    d: !DocOf(nD1, tD1),
    line: int(i),
    start: int(p),
    finish: int(e),
    stk: &FoldStack(L) >> _,
    regions: &Buf >> _
): void =
    if line_is_empty(d, start, finish) then
        ()
    else let
        val indent = line_visual_indent(d, start, finish)
        val () = stack_unwind_indent_left(stack_count(stk), stk, regions, indent, line, d)
    in
        stack_push(stk, @{line = line, ind = indent, rank = 0, last = line})
    end

fun process_one_line
    {nD1:nat}
    {tD1:nat | tD1 <= FOLD_TEXT_MAX}
    {c:nat}
    {L:int | L <= c; L <= SZ_MAX}
    {i:nat | i < L}
(
    d: !DocOf(nD1, tD1),
    line: int(i),
    stk: &FoldStack(L) >> _,
    regions: &Buf >> _,
    delim_buf: !BufN(c),
    nlines: int(L)
): void = let
    val is_delim = bufn_get(delim_buf, line)
in
    if is_delim = 1 then
        ()
    else let
        val st = doc_line_start(d, line)
        val en = (
            if line + 1 < nlines then
                doc_line_start(d, line + 1)
            else
                doc_text_len(d)
        ): [e:nat] int(e)
        val rank = line_heading_rank(d, st, en)
    in
        if rank > 0 then let
            val () = stack_unwind_heading_left(stack_count(stk), stk, regions, rank, line, d)
        in
            stack_push(stk, @{line = line, ind = 0, rank = rank, last = line})
        end else
            process_indented_line(d, line, st, en, stk, regions)
    end
end

(* The delimiter table holds L lines (L <= its capacity): every line index of
   the scan is a static index below L, and the metric is the lines left. *)
fun scan_lines_left
    {nD1:nat}
    {tD1:nat | tD1 <= FOLD_TEXT_MAX}
    {c:nat}
    {L:int | L <= c; L <= SZ_MAX}
    {i:nat | i <= L}
    .<L-i>.
(
    d: !DocOf(nD1, tD1),
    line: int(i),
    nlines: int(L),
    stk: &FoldStack(L) >> _,
    regions: &Buf >> _,
    delim_buf: !BufN(c)
): void =
    if line < nlines then let
        val () = process_one_line(d, line, stk, regions, delim_buf, nlines)
    in
        scan_lines_left(d, line + 1, nlines, stk, regions, delim_buf)
    end else
        ()
