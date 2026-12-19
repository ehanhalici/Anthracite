#include "data_ast/folding/private/fold_region/regions_merge_sort.hats"

(* A document of L lines and text within FOLD_TEXT_MAX: the delimiter table has
   max(16, L) bytes (zeroed by bufn_make), one flag per line. *)
fun fold_region_scan{nD1:nat}{tD1:nat | tD1 <= FOLD_TEXT_MAX}{L:nat | L <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    regions: &Buf >> _,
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

(* The two sizes the scan proves its counters against are checked once here: a
   document past them is rejected visibly and has no folds. *)
implement fold_region_build(d, regions) = let
    val () = buf_clear(regions)
    val t = doc_text_len(d)
    val nlines = doc_nlines(d)
in
    if t > FOLD_TEXT_MAX_VALUE then
        @{count = 0, rejected = FoldReasonsMore(FoldTextTooLarge, t, FoldReasonsEnd())}
    else if nlines > SZ_MAX_VALUE then
        @{count = 0, rejected = FoldReasonsMore(FoldTooManyLines, nlines, FoldReasonsEnd())}
    else let
        var rejected: FoldRejections = FoldReasonsEnd()
        val () = fold_region_scan(d, regions, rejected, nlines)
        val () = regions_sort_in_place(regions)
    in
        @{count = fold_region_count(regions), rejected = fold_rejections_in_order(rejected)}
    end
end

implement fold_reason_event(r) =
    case+ r of
    | FoldTextTooLarge() => "fold_table"
    | FoldTooManyLines() => "fold_table"
    | FoldTooManyRegions() => "fold_table"
    | FoldTooManyFrames() => "fold_stack"

implement fold_reason_name(r) =
    case+ r of
    | FoldTextTooLarge() => "text_too_large"
    | FoldTooManyLines() => "too_many_lines"
    | FoldTooManyRegions() => "too_many_regions"
    | FoldTooManyFrames() => "too_many_frames"

implement fold_reason_key(r) =
    case+ r of
    | FoldTextTooLarge() => "bytes"
    | FoldTooManyLines() => "lines"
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

(* Mark the lines after owner up to e (e within the hidden table). The owner is a stored word:
   a record is written only with 0 <= owner < fend, so the one gate parses it against e. *)
fun sweep_mark_to{c,e:nat | e <= c; e <= SZ_MAX}(
    hidden: !BufN(c),
    owner: int,
    e: int(e),
    cover: CoverEnd
):<1> CoverEnd =
    if ige(owner, e) then
        max(cover, e)
    else
        case+ node_ix(e, owner) of
        | @{found = true, at = o} => let
                val () = mark_lines(hidden, o + 1, e)
            in
                max(cover, e)
            end
        | @{found = false, at = _} =>
            if ieq(owner, ~1) then let
                val () = mark_lines(hidden, 0, e)
            in
                max(cover, e)
            end else
                cover

(* The furthest end after the record (owner, fend): the end is parsed once against the table
   (a record ending past it marks nothing and leaves the cover as it was). *)
fun sweep_mark{c:nat}(hidden: !BufN(c), owner: int, fend: int, cover: CoverEnd):<1> CoverEnd = let
    val cap = bufn_capacity(hidden)
in
    case+ text_ix(cap + 1, fend) of
    | @{found = true, at = e} => sweep_mark_to(hidden, owner, e, cover)
    | @{found = false, at = _} => cover
end

fun sweep_one_region{nD1,tD1:nat}{c,cr,m,r:nat | m <= cr; 16 * r + 16 <= m; m <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    regions: !BufN(cr),
    m: int(m),
    r: int(r),
    hidden: !BufN(c),
    cover_end: &CoverEnd >> CoverEnd
):<1> void = let
    val owner = region_at(regions, m, r, 0)
    val fend = region_at(regions, m, r, 1)
    val off = region_at(regions, m, r, 2)
    val cover = cover_end
in
    if ilt(owner, cover) then
        ()
    else if fold_has(d, off) then
        cover_end := sweep_mark(hidden, owner, fend, cover)
    else
        ()
end

(* Every record of the table, under 16*r + 16 <= m: the metric is the bytes left. *)
fun sweep_regions_left{nD1,tD1:nat}{c,cr,m,r:nat | m <= cr; 16 * r <= m; m <= SZ_MAX} .<m-16*r>. (
    d: !DocOf(nD1, tD1),
    regions: !BufN(cr),
    m: int(m),
    r: int(r),
    hidden: !BufN(c),
    cover_end: &CoverEnd >> CoverEnd
):<1> void =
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
    cover_end: &CoverEnd >> CoverEnd
):<1> void = let
    val m = bufn_len(regions)
in
    sweep_regions_left(d, regions, m, 0, hidden, cover_end)
end

implement fold_regions_compute_hidden(d, regions, hidden) = let
    val nlines = doc_nlines(d)
    val () = buf_ensure(hidden, nlines)
    val () = buf_zero(hidden)
    val () = buf_extend(hidden, nlines)
    var cover_end: CoverEnd = ~1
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
