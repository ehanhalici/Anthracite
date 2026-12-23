#include "data_ast/folding/private/fold_region/regions_merge_sort.hats"

(* A document of L lines and text within FOLD_TEXT_MAX: the delimiter table has
   max(16, L) bytes (zeroed by bufn_make), one flag per line. *)
fun fold_region_scan{nD1:nat}{tD1:nat | tD1 <= FOLD_TEXT_MAX}{L:nat | L <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    regions: &FoldTable >> _,
    rejected: &FoldRejections >> _,
    nlines: int(L)
):<1> void = let
    val delim_buf = bufn_make(max(INITIAL_BUF_BYTES, nlines))
    val () = bufn_set_len(delim_buf, nlines)
    val nodes = doc_node_count(d)
    val () = collect_delimited(d, nodes, nodes, regions, rejected, delim_buf, nlines)
    val () =
        if nlines > 0 then let
            var stk = stack_make(@{line = 0, ind = 0, rank = 0, last = 0})
            val () = scan_lines_left(d, 0, nlines, stk, regions, rejected, delim_buf)
            val () = stack_drain_all_left(stack_count(stk), stk, regions, rejected, nlines, d)
        in
            stack_free(stk)
        end else
            ()
in
    bufn_free(delim_buf)
end

(* The size the scan proves its counters against is checked once here: a
   document past it is rejected visibly and has no folds. *)
implement fold_region_build(d, regions) = let
    val () = fold_table_clear(regions)
    val t = doc_text_len(d)
    prval () = doc_bounds(d)
in
    if t > FOLD_TEXT_MAX_VALUE then
        FoldReasonsMore(FoldTextTooLarge, t, FoldReasonsEnd())
    else let
        var rejected: FoldRejections = FoldReasonsEnd()
        val () = fold_region_scan(d, regions, rejected, doc_nlines(d))
        val () = regions_sort(regions)
    in
        fold_rejections_in_order(rejected)
    end
end

implement fold_reason_event(r) =
    case+ r of
    | FoldTextTooLarge() => "fold_table"
    | FoldTooManyRegions() => "fold_table"
    | FoldTooManyFrames() => "fold_stack"

implement fold_reason_name(r) =
    case+ r of
    | FoldTextTooLarge() => "text_too_large"
    | FoldTooManyRegions() => "too_many_regions"
    | FoldTooManyFrames() => "too_many_frames"

implement fold_reason_key(r) =
    case+ r of
    | FoldTextTooLarge() => "bytes"
    | FoldTooManyRegions() => "owner"
    | FoldTooManyFrames() => "line"

(* Each step moves the latest of rest in front of the ones already turned. *)
fun rejections_turn{m,n:nat} .<m>. (
    rest: FoldRejectionsOf(m),
    turned: FoldRejectionsOf(n)
):<> FoldRejectionsOf(m + n) =
    case+ rest of
    | ~FoldReasonsEnd() => turned
    | ~FoldReasonsMore(r, v, earlier) => rejections_turn(earlier, FoldReasonsMore(r, v, turned))

implement fold_rejections_in_order(r) = rejections_turn(r, FoldReasonsEnd())

fun rejections_drop{n:nat} .<n>. (r: FoldRejectionsOf(n)):<> void =
    case+ r of
    | ~FoldReasonsEnd() => ()
    | ~FoldReasonsMore(_, _, earlier) => rejections_drop(earlier)

implement fold_rejections_free(r) = rejections_drop(r)

(* The furthest end of the folded regions so far: a line count, or ~1 before the first. *)
typedef CoverEnd = [c:int | c >= ~1] int(c)

(* The furthest end after a folded region: its lines after the owner are marked, in the table of the
   nlines lines. A region that ends past them marks nothing and leaves the cover as it was. *)
fun sweep_mark{c,L:nat | L <= c}(
    hidden: !BufN(c),
    nlines: int(L),
    region: DocRegion,
    cover: CoverEnd
):<1> CoverEnd =
    if region.fend <= nlines then let
        val () = mark_lines(hidden, region.owner + 1, region.fend)
    in
        max(cover, region.fend)
    end else
        cover

(* The regions [i, n), in the order of their owners: one that starts under a folded one adds
   nothing. The result is the furthest end. *)
fun sweep_regions{nD1,tD1:nat}{c,L:nat | L <= c}{n,i:nat | i <= n; n <= FR_RECORDS_MAX} .<n-i>. (
    d: !DocOf(nD1, tD1),
    regions: !FoldTableOf(n),
    n: int(n),
    i: int(i),
    hidden: !BufN(c),
    nlines: int(L),
    cover: CoverEnd
):<1> void =
    if i < n then let
        val region = fold_region_at(regions, i)
    in
        if region.owner < cover then
            sweep_regions(d, regions, n, i + 1, hidden, nlines, cover)
        else if fold_has(d, region.offset) then
            sweep_regions(
                d,
                regions,
                n,
                i + 1,
                hidden,
                nlines,
                sweep_mark(hidden, nlines, region, cover)
            )
        else
            sweep_regions(d, regions, n, i + 1, hidden, nlines, cover)
    end else
        ()

implement fold_regions_compute_hidden(d, regions, hidden) = let
    val nlines = doc_nlines(d)
    val () = buf_ensure(hidden, nlines)
    val () = buf_zero(hidden)
    val () = buf_extend(hidden, nlines)
    val () = buf_index_var(hidden)
    val () = bufn_reserve(hidden, nlines)
    val n = fold_region_count(regions)
    val () = sweep_regions(d, regions, n, 0, hidden, nlines, ~1)
in
    buf_unindex_var(hidden)
end

(* A byte of the table says one of two things: 0 is a line that shows, any other a hidden one. A line
   outside the table (~1 from buf_peek) is not hidden. *)
implement fold_region_line_hidden(hidden, line) = if buf_peek(hidden, line) > 0 then 1 else 0
