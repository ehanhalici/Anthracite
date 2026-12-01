#include "data_ast/folding/private/fold_region/regions_merge_sort.hats"

(* A document of L lines and text within FOLD_TEXT_MAX: the delimiter table has
   max(16, L) bytes (zeroed by bufn_make), one flag per line. *)
fun fold_region_scan{nD1:nat}{tD1:nat | tD1 <= FOLD_TEXT_MAX}{L:nat | L <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    regions: &Buf >> _,
    nlines: int(L)
): void = let
    val delim_buf = bufn_make(max(INITIAL_BUF_BYTES, nlines))
    val () = bufn_set_len(delim_buf, nlines)
    val nodes = doc_node_count(d)
    val () = collect_delimited(d, nodes, nodes, regions, delim_buf, nlines)
    val () =
        if nlines > 0 then let
            var stk = stack_make(@{line = 0, ind = 0, rank = 0, last = 0})
            val () = scan_lines_left(d, 0, nlines, stk, regions, delim_buf)
            val () = stack_drain_all_left(stack_count(stk), stk, regions, nlines, d)
        in
            stack_free(stk)
        end else
            ()
in
    bufn_free(delim_buf)
end

(* The two sizes the scan proves its counters against are checked once here: a
   document past them is rejected visibly and has no folds. *)
implement fold_region_build(d, regions) = let
    val () = buf_clear(regions)
    val t = doc_text_len(d)
    val nlines = doc_nlines(d)
in
    if t > FOLD_TEXT_MAX_VALUE then let
        val () = fold_rejected("fold_table", "text_too_large", "bytes", t)
    in
        0
    end else if nlines > SZ_MAX_VALUE then let
        val () = fold_rejected("fold_table", "too_many_lines", "lines", nlines)
    in
        0
    end else let
        val () = fold_region_scan(d, regions, nlines)
        val () = regions_sort_in_place(regions)
    in
        fold_region_count(regions)
    end
end

(* Lines (owner, fend) of a folded region: a stored word is a plain int, so it
   is lifted once here (a table with typed words removes this). *)
fun sweep_mark{c:nat}(hidden: !BufN(c), owner: int, fend: int): bool = let
    val [o:int] o = airlock_int(owner)
    val [e:int] e = airlock_int(fend)
in
    if o >= e then
        true
    else if e > SZ_MAX_VALUE then
        false
    else
        mark_hidden_lines(hidden, o + 1, e)
end

fun sweep_one_region
    {nD1,tD1:nat}
    {c,cr,m,r:nat | m <= cr; 16 * r + 16 <= m; m <= 16 * FR_RECORDS_MAX}
(
    d: !DocOf(nD1, tD1),
    regions: !BufN(cr),
    m: int(m),
    r: int(r),
    hidden: !BufN(c),
    cover_end: &int >> _
): void = let
    val owner = region_at(regions, m, r, 0)
    val fend = region_at(regions, m, r, 1)
    val off = region_at(regions, m, r, 2)
in
    if ilt(owner, cover_end) then
        ()
    else if fold_has(d, off) then let
        val marked = sweep_mark(hidden, owner, fend)
        val () =
            if marked then
                cover_end := imax(cover_end, fend)
            else
                ()
    in
    end else
        ()
end

(* Every record of the table, under 16*r + 16 <= m: the metric is the bytes left. *)
fun sweep_regions_left
    {nD1,tD1:nat}
    {c,cr,m,r:nat | m <= cr; 16 * r <= m; m <= 16 * FR_RECORDS_MAX}
    .<m-16*r>.
(
    d: !DocOf(nD1, tD1),
    regions: !BufN(cr),
    m: int(m),
    r: int(r),
    hidden: !BufN(c),
    cover_end: &int >> _
): void =
    if 16 * r + 16 <= m then let
        val () = sweep_one_region(d, regions, m, r, hidden, cover_end)
    in
        sweep_regions_left(d, regions, m, r + 1, hidden, cover_end)
    end else
        ()

fun sweep_table{nD1,tD1:nat}{c,cr:nat}(
    d: !DocOf(nD1, tD1),
    regions: !BufN(cr),
    hidden: !BufN(c),
    cover_end: &int >> _
): void = let
    val m = region_table_len(regions)
in
    if m >= 0 then
        sweep_regions_left(d, regions, m, 0, hidden, cover_end)
    else
        ()
end

implement fold_regions_compute_hidden(d, regions, hidden) = let
    val nlines = doc_nlines(d)
    val () = buf_ensure(hidden, nlines)
    val () = buf_zero(hidden)
    val () = buf_extend(hidden, nlines)
    var cover_end: int = ~1
    val () = buf_index_var(hidden)
    val () = buf_index_var(regions)
    val () = sweep_table(d, regions, hidden, cover_end)
    val () = buf_unindex_var(regions)
in
    buf_unindex_var(hidden)
end

(* buf_peek reports a line outside the table as ~1: such a line is not hidden. *)
implement fold_region_line_hidden(hidden, line) = let
    val v = buf_peek(hidden, line)
in
    if v < 0 then 0 else v
end
