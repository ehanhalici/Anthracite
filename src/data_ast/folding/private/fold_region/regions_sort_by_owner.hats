#include "data_ast/folding/private/fold_region/regions_merge_sort.hats"

implement fold_region_build(d, regions) = let
    val () = buf_clear(regions)
    val nlines = doc_nlines(d)
    var delim_buf = buf_make(imax(INITIAL_BUF_BYTES, nlines))
    val () = buf_ensure(delim_buf, nlines)
    val () = buf_zero(delim_buf)
    val () = buf_index_var(delim_buf)
    val () = bufn_reserve(delim_buf, nlines)
    val () = bufn_set_len(delim_buf, nlines)
    val () = collect_delimited(d, doc_node_count(d), 0, regions, delim_buf)
    var stk = buf_make(INITIAL_STACK_BYTES)
    val () = scan_lines_left(d, 0, bufn_len(delim_buf), nlines, stk, regions, delim_buf)
    val () = stack_drain_all(stk, regions, nlines, d)
    val () = buf_free(stk)
    val () = buf_unindex_var(delim_buf)
    val () = buf_free(delim_buf)
    val () = regions_sort_in_place(regions)
in
    fold_region_count(regions)
end

fun sweep_one_region{nD1,tD1:nat}{c,cr,m,r:nat | m <= cr; 16 * r + 16 <= m}(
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
        val marked = mark_hidden_lines(hidden, iadd(owner, 1), fend)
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
fun sweep_regions_left{nD1,tD1:nat}{c,cr,m,r:nat | m <= cr; 16 * r <= m} .<m-16*r>. (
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

implement fold_regions_compute_hidden(d, regions, hidden) = let
    val nlines = doc_nlines(d)
    val () = buf_ensure(hidden, nlines)
    val () = buf_zero(hidden)
    val () = buf_extend(hidden, nlines)
    var cover_end: int = ~1
    val () = buf_index_var(hidden)
    val () = buf_index_var(regions)
    val m = bufn_len(regions)
    val () = sweep_regions_left(d, regions, m, 0, hidden, cover_end)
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
