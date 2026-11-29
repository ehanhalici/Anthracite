(* The top frame sits in the last four words of the used bytes: bufn_len is a
   static index bounded by the capacity, so the frame words are proven. *)
fun stack_top_get{c:nat}{f:nat | f < 4}(stk: !BufN(c), fld: int(f), empty: int): int = let
    val [l:int] l = bufn_len(stk)
in
    if l < 16 then
        empty
    else
        bufn_get32(stk, l / 4 - 4 + fld)
end

fun stack_top_open{f:nat | f < 4}(stk: &Buf >> _, fld: int(f), empty: int): int = let
    val () = buf_index_var(stk)
    val v = stack_top_get(stk, fld, empty)
    val () = buf_unindex_var(stk)
in
    v
end

fun stack_top_line(stk: &Buf >> _): int = stack_top_open(stk, STACK_FLD_LINE, ~1)

fun stack_top_ind(stk: &Buf >> _): int = stack_top_open(stk, STACK_FLD_IND, ~1)

fun stack_top_rank(stk: &Buf >> _): int = stack_top_open(stk, STACK_FLD_RANK, 0)

fun stack_top_last(stk: &Buf >> _): int = stack_top_open(stk, STACK_FLD_LAST, ~1)

fun stack_set_top_last_in{c:nat}(stk: !BufN(c), last: int): void = let
    val [l:int] l = bufn_len(stk)
in
    if l < 16 then
        ()
    else
        bufn_set32(stk, l / 4 - 4 + STACK_FLD_LAST, last)
end

fun stack_set_top_last(stk: &Buf >> _, last: int): void = let
    val () = buf_index_var(stk)
    val () = stack_set_top_last_in(stk, last)
in
    buf_unindex_var(stk)
end

fun stack_extend_last(stk: &Buf >> _, line: int): void = let
    val last = stack_top_last(stk)
in
    stack_set_top_last(stk, imax(last, line))
end

fun stack_propagate_last(stk: &Buf >> _, last: int): void =
    if stack_is_empty(stk) then
        ()
    else
        stack_extend_last(stk, last)

(* The caller has seen a whole frame (len >= 16): dropping it keeps the length within the capacity. *)
fun stack_drop_open{n:nat}(stk: !BufN(n)): void = let
    val m = bufn_len(stk)
in
    if m >= 16 then bufn_set_len(stk, m - 16) else ()
end

fun stack_drop_frame(stk: &Buf >> _): void = let
    val () = buf_index_var(stk)
    val () = stack_drop_open(stk)
in
    buf_unindex_var(stk)
end

fun stack_pop_one{nD1,tD1:nat}(
    stk: &Buf >> _,
    regions: &Buf >> _,
    close_line: int,
    d: !DocOf(nD1, tD1)
): void = let
    val len = buf_len(stk)
in
    if ige(len, SIZEOF_STACKFRAME) then let
        val line = stack_top_line(stk)
        val rank = stack_top_rank(stk)
        val last = stack_top_last(stk)
        val () = stack_drop_frame(stk)
        val () = stack_propagate_last(stk, last)
    in
        if igt(rank, 0) then (
            if igt(close_line, iadd(line, 1)) then
                fold_region_append(regions, line, close_line, doc_line_start(d, line), FR_HEADING)
            else
                ()
        ) else if igt(last, line) then
            fold_region_append(regions, line, iadd(last, 1), doc_line_start(d, line), FR_PLAIN)
        else
            ()
    end else
        ()
end

(* left = frames on the stack; every recursive step pops exactly one frame. *)
fun stack_unwind_heading_left{nD1,tD1:nat}{k:nat} .<k>. (
    left: int(k),
    stk: &Buf >> _,
    regions: &Buf >> _,
    rank: int,
    cur_line: int,
    d: !DocOf(nD1, tD1)
): void =
    if left = 0 then
        ()
    else let
        val top_r = stack_top_rank(stk)
    in
        if igt(top_r, 0) andalso ilt(top_r, rank) then
            ()
        else let
            val () = stack_pop_one(stk, regions, cur_line, d)
        in
            stack_unwind_heading_left(left - 1, stk, regions, rank, cur_line, d)
        end
    end

fun stack_unwind_heading{nD1,tD1:nat}(
    stk: &Buf >> _,
    regions: &Buf >> _,
    rank: int,
    cur_line: int,
    d: !DocOf(nD1, tD1)
): void = stack_unwind_heading_left(stack_frame_count(stk), stk, regions, rank, cur_line, d)

fun stack_unwind_indent_left{nD1,tD1:nat}{k:nat} .<k>. (
    left: int(k),
    stk: &Buf >> _,
    regions: &Buf >> _,
    ind: int,
    cur_line: int,
    d: !DocOf(nD1, tD1)
): void =
    if left = 0 then
        ()
    else let
        val top_r = stack_top_rank(stk)
        val top_i = stack_top_ind(stk)
    in
        if igt(top_r, 0) orelse ilt(top_i, ind) then
            stack_extend_last(stk, cur_line)
        else let
            val () = stack_pop_one(stk, regions, cur_line, d)
        in
            stack_unwind_indent_left(left - 1, stk, regions, ind, cur_line, d)
        end
    end

fun stack_unwind_indent{nD1,tD1:nat}(
    stk: &Buf >> _,
    regions: &Buf >> _,
    ind: int,
    cur_line: int,
    d: !DocOf(nD1, tD1)
): void = stack_unwind_indent_left(stack_frame_count(stk), stk, regions, ind, cur_line, d)

fun stack_drain_all_left{nD1,tD1:nat}{k:nat} .<k>. (
    left: int(k),
    stk: &Buf >> _,
    regions: &Buf >> _,
    nlines: int,
    d: !DocOf(nD1, tD1)
): void =
    if left = 0 then
        ()
    else let
        val () = stack_pop_one(stk, regions, nlines, d)
    in
        stack_drain_all_left(left - 1, stk, regions, nlines, d)
    end

fun stack_drain_all{nD1,tD1:nat}(
    stk: &Buf >> _,
    regions: &Buf >> _,
    nlines: int,
    d: !DocOf(nD1, tD1)
): void = stack_drain_all_left(stack_frame_count(stk), stk, regions, nlines, d)

fun process_indented_line{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    line: int,
    start: int,
    finish: int,
    stk: &Buf >> _,
    regions: &Buf >> _
): void =
    if line_is_empty(d, start, finish) then
        ()
    else let
        val indent = line_visual_indent(d, start, finish)
        val () = stack_unwind_indent(stk, regions, indent, line, d)
    in
        stack_push(stk, line, indent, 0, line)
    end

fun process_one_line{nD1,tD1:nat}{c,i:nat | i < c}(
    d: !DocOf(nD1, tD1),
    line: int(i),
    stk: &Buf >> _,
    regions: &Buf >> _,
    delim_buf: !BufN(c),
    nlines: int
): void = let
    val is_delim = bufn_get(delim_buf, line)
in
    if ieq(is_delim, 1) then
        ()
    else let
        val st = doc_line_start(d, line)
        val en =
            if ilt(iadd(line, 1), nlines) then
                doc_line_start(d, iadd(line, 1))
            else
                doc_text_len(d)
        val rank = line_heading_rank(d, st, en)
    in
        if igt(rank, 0) then let
            val () = stack_unwind_heading(stk, regions, rank, line, d)
            val () = stack_push(stk, line, 0, rank, line)
        in
        end else
            process_indented_line(d, line, st, en, stk, regions)
    end
end

(* The delimiter table holds m lines (m <= its capacity): every line index of
   the scan is a static index below m, and the metric is the lines left. *)
fun scan_lines_left{nD1,tD1:nat}{c,m,i:nat | m <= c; i <= m} .<m-i>. (
    d: !DocOf(nD1, tD1),
    line: int(i),
    m: int(m),
    nlines: int,
    stk: &Buf >> _,
    regions: &Buf >> _,
    delim_buf: !BufN(c)
): void =
    if line < m then let
        val () = process_one_line(d, line, stk, regions, delim_buf, nlines)
    in
        scan_lines_left(d, line + 1, m, nlines, stk, regions, delim_buf)
    end else
        ()
