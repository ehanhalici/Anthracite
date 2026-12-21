#include "data_ast/folding/private/fold_region/fold_bounds.hats"

(* Stable bottom-up merge sort of the regions by their owner line. Every pass
   merges adjacent runs of width w from one array into the other; the run
   bounds, the cursor of each run and the output position are static indices
   (i <= mid <= k <= hi <= n, output i + k - mid < hi), so every record access
   is proven by the type checker and the only run-time tests are the
   comparisons that drive the merge. The termination metrics are the records
   left to merge (merge_run), the records left to visit (merge_pass) and the
   width gap n - w (sort_pair). Equal owners keep their original order: the
   left run wins a tie. *)

fn region_owner{l:addr}{c,r:nat | r < c}(b: !arrayptr(DocRegion, l, c), r: int(r)):<!ntm> Sz = let
    val row = arrayptr_get_at<DocRegion>(b, i2sz(r))
in
    row.owner
end

fn copy_record{l1,l2:addr}{c1,c2:nat}{i,j:nat | i < c1; j < c2}(
    source: !arrayptr(DocRegion, l1, c1),
    target: !arrayptr(DocRegion, l2, c2),
    i: int(i),
    j: int(j)
):<!ntm,!wrt> void = let
    val row = arrayptr_get_at<DocRegion>(source, i2sz(i))
in
    arrayptr_set_at<DocRegion>(target, i2sz(j), row)
end

(* Merge [i, mid) and [k, hi) of source into target at i + k - mid. *)
fun merge_run
    {l1,l2:addr}
    {c1,c2,n,mid,hi,i,k:nat |
        n <= c1;
        n <= c2;
        n <= FR_RECORDS_MAX;
        i <= mid;
        mid <= k;
        k <= hi;
        hi <= n
    }
    .<(mid-i)+(hi-k)>.
(
    source: !arrayptr(DocRegion, l1, c1),
    target: !arrayptr(DocRegion, l2, c2),
    count: int(n),
    mid: int(mid),
    hi: int(hi),
    i: int(i),
    k: int(k)
):<!ntm,!wrt> void =
    if i < mid then (
        if k < hi then (
            if region_owner(source, k) < region_owner(source, i) then let
                val () = copy_record(source, target, k, i + k - mid)
            in
                merge_run(source, target, count, mid, hi, i, k + 1)
            end else let
                val () = copy_record(source, target, i, i + k - mid)
            in
                merge_run(source, target, count, mid, hi, i + 1, k)
            end
        ) else let
            val () = copy_record(source, target, i, i + k - mid)
        in
            merge_run(source, target, count, mid, hi, i + 1, k)
        end
    ) else if k < hi then let
        val () = copy_record(source, target, k, i + k - mid)
    in
        merge_run(source, target, count, mid, hi, i, k + 1)
    end else
        ()

(* Merge the block of two runs of width w that starts at lo; the result is the
   start of the next block. *)
fun merge_block
    {l1,l2:addr}
    {c1,c2,n,w,lo:nat | n <= c1; n <= c2; n <= FR_RECORDS_MAX; w >= 1; w < n; lo < n}
(
    source: !arrayptr(DocRegion, l1, c1),
    target: !arrayptr(DocRegion, l2, c2),
    count: int(n),
    w: int(w),
    lo: int(lo)
):<!ntm,!wrt> [h:nat | lo < h; h <= n] int(h) =
    if lo + w < count then (
        if lo + 2 * w < count then let
            val () = merge_run(source, target, count, lo + w, lo + 2 * w, lo, lo + w)
        in
            lo + 2 * w
        end else let
            val () = merge_run(source, target, count, lo + w, count, lo, lo + w)
        in
            count
        end
    ) else let
        val () = merge_run(source, target, count, count, count, lo, count)
    in
        count
    end

fun merge_pass
    {l1,l2:addr}
    {c1,c2,n,w,lo:nat | n <= c1; n <= c2; n <= FR_RECORDS_MAX; w >= 1; w < n; lo <= n}
    .<n-lo>.
(
    source: !arrayptr(DocRegion, l1, c1),
    target: !arrayptr(DocRegion, l2, c2),
    count: int(n),
    w: int(w),
    lo: int(lo)
):<!ntm,!wrt> void =
    if lo < count then let
        val next = merge_block(source, target, count, w, lo)
    in
        merge_pass(source, target, count, w, next)
    end else
        ()

fun copy_all{l1,l2:addr}{c1,c2,n,i:nat | n <= c1; n <= c2; n <= FR_RECORDS_MAX; i <= n} .<n-i>. (
    source: !arrayptr(DocRegion, l1, c1),
    target: !arrayptr(DocRegion, l2, c2),
    count: int(n),
    i: int(i)
):<!ntm,!wrt> void =
    if i < count then let
        val () = copy_record(source, target, i, i)
    in
        copy_all(source, target, count, i + 1)
    end else
        ()

(* The sorted runs of width w are in a; on return a is sorted. *)
fun sort_pair
    {l1,l2:addr}
    {c1,c2,n,w:nat | n <= c1; n <= c2; n <= FR_RECORDS_MAX; w >= 1; w < n}
    .<n-w>.
(
    a: !arrayptr(DocRegion, l1, c1),
    b: !arrayptr(DocRegion, l2, c2),
    count: int(n),
    w: int(w)
):<!ntm,!wrt> void = let
    val () = merge_pass(a, b, count, w, 0)
in
    if 2 * w < count then let
        val () = merge_pass(b, a, count, 2 * w, 0)
    in
        if 4 * w < count then
            sort_pair(a, b, count, 4 * w)
        else
            ()
    end else
        copy_all(b, a, count, 0)
end

(* The records of the table in the order of their owners. *)
fun regions_sort{n:nat}(regions: !FoldTableOf(n)):<1> void = let
    val+ FoldTableOf(rows, _, n) = regions
in
    if n < 2 then
        ()
    else let
        (* Every record of the scratch array is written before it is read: the first one fills it. *)
        val first = arrayptr_get_at_gint<DocRegion>(rows, 0)
        val scratch = mem_array_make_elt<DocRegion>(i2sz(n), first)
        val () = sort_pair(rows, scratch, n, 1)
    in
        mem_array_free(scratch, i2sz(n))
    end
end
