#include "data_ast/folding/private/fold_region/fold_bounds.hats"

(* Stable bottom-up merge sort of the region table by its signed owner word.
   Layout: n records of 16 bytes (4 words, owner at word 4i) in each of two
   buffers (16*n <= capacity, established once in regions_sort_open). Every pass
   merges adjacent runs of width w from one buffer into the other; the run
   bounds, the cursor of each run and the output position are static indices
   (i <= mid <= k <= hi <= n, output i + k - mid < hi), so every record access
   is proven by the type checker and the only run-time tests are the
   comparisons that drive the merge. The termination metrics are the records
   left to merge (merge_run), the records left to visit (merge_pass) and the
   width gap n - w (sort_pair). Equal owners keep their original order: the
   left run wins a tie. *)

fun region_owner_word{c,r,n:nat | 16 * n <= c; r < n; n <= FR_RECORDS_MAX}(
    b: !BufN(c),
    r: int(r),
    n: int(n)
): int = bufn_get32(b, 4 * r)

fun copy_record
    {c1,c2,n:nat | 16 * n <= c1; 16 * n <= c2; n <= FR_RECORDS_MAX}
    {i,j:nat | i < n; j < n}
(source: !BufN(c1), target: !BufN(c2), count: int(n), i: int(i), j: int(j)): void = let
    val () = bufn_set32(target, 4 * j, bufn_get32(source, 4 * i))
    val () = bufn_set32(target, 4 * j + 1, bufn_get32(source, 4 * i + 1))
    val () = bufn_set32(target, 4 * j + 2, bufn_get32(source, 4 * i + 2))
in
    bufn_set32(target, 4 * j + 3, bufn_get32(source, 4 * i + 3))
end

(* Merge [i, mid) and [k, hi) of source into target at i + k - mid. *)
fun merge_run
    {c1,c2,n,mid,hi,i,k:nat |
        16 * n <= c1;
        16 * n <= c2;
        n <= FR_RECORDS_MAX;
        i <= mid;
        mid <= k;
        k <= hi;
        hi <= n
    }
    .<(mid-i)+(hi-k)>.
(
    source: !BufN(c1),
    target: !BufN(c2),
    count: int(n),
    mid: int(mid),
    hi: int(hi),
    i: int(i),
    k: int(k)
): void =
    if i < mid then (
        if k < hi then (
            if region_owner_word(source, k, count) < region_owner_word(source, i, count) then let
                val () = copy_record(source, target, count, k, i + k - mid)
            in
                merge_run(source, target, count, mid, hi, i, k + 1)
            end else let
                val () = copy_record(source, target, count, i, i + k - mid)
            in
                merge_run(source, target, count, mid, hi, i + 1, k)
            end
        ) else let
            val () = copy_record(source, target, count, i, i + k - mid)
        in
            merge_run(source, target, count, mid, hi, i + 1, k)
        end
    ) else if k < hi then let
        val () = copy_record(source, target, count, k, i + k - mid)
    in
        merge_run(source, target, count, mid, hi, i, k + 1)
    end else
        ()

(* Merge the block of two runs of width w that starts at lo; the result is the
   start of the next block. *)
fun merge_block
    {c1,c2,n,w,lo:nat | 16 * n <= c1; 16 * n <= c2; n <= FR_RECORDS_MAX; w >= 1; w < n; lo < n}
(
    source: !BufN(c1),
    target: !BufN(c2),
    count: int(n),
    w: int(w),
    lo: int(lo)
): [h:nat | lo < h; h <= n] int(h) =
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
    {c1,c2,n,w,lo:nat | 16 * n <= c1; 16 * n <= c2; n <= FR_RECORDS_MAX; w >= 1; w < n; lo <= n}
    .<n-lo>.
(source: !BufN(c1), target: !BufN(c2), count: int(n), w: int(w), lo: int(lo)): void =
    if lo < count then let
        val next = merge_block(source, target, count, w, lo)
    in
        merge_pass(source, target, count, w, next)
    end else
        ()

fun copy_all{c1,c2,n,i:nat | 16 * n <= c1; 16 * n <= c2; n <= FR_RECORDS_MAX; i <= n} .<n-i>. (
    source: !BufN(c1),
    target: !BufN(c2),
    count: int(n),
    i: int(i)
): void =
    if i < count then let
        val () = copy_record(source, target, count, i, i)
    in
        copy_all(source, target, count, i + 1)
    end else
        ()

(* The sorted runs of width w are in a; on return a is sorted. *)
fun sort_pair
    {c1,c2,n,w:nat | 16 * n <= c1; 16 * n <= c2; n <= FR_RECORDS_MAX; w >= 1; w < n}
    .<n-w>.
(a: !BufN(c1), b: !BufN(c2), count: int(n), w: int(w)): void = let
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

fun regions_sort_open{n:nat | n >= 2; n <= FR_RECORDS_MAX}(
    regions: &Buf >> _,
    count: int(n)
): void = let
    val scratch = bufn_make{16 * n}(16 * count)
    val () = buf_index_var(regions)
    val () = bufn_reserve(regions, 16 * count)
    val () = sort_pair(regions, scratch, count, 1)
    val () = buf_unindex_var(regions)
in
    bufn_free(scratch)
end

(* A table past FR_RECORDS_MAX records is not a fold table: it is left as it
   is and reported (the build never makes one). *)
fun regions_sort_in_place(regions: &Buf >> _): void = let
    val count = buf_len(regions) / FR_RECORD_BYTES
in
    if count < 2 then
        ()
    else if count <= FR_RECORDS_MAX_VALUE then
        regions_sort_open(regions, count)
    else
        fold_rejected("fold_table", "too_many_regions", "records", count)
end
