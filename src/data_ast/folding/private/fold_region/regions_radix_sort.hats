(* Stable LSD radix sort over the little-endian signed owner word. Four byte
   passes return the result to the original buffer. Work = 4 * (2*R + 256).
   Every pass moves full records; equal owners retain their original order.
   Layout: R records of 16 bytes (4 words, owner at word 4i) in each buffer
   (16*R <= capacity, checked once in regions_sort_work); the 256 bucket
   counters are one BufN(1024) made here, so bucket and record offsets are
   proven; only the bucket key and destination are airlocked (data). *)
macdef REGION_RADIX_BUCKETS = 256
macdef REGION_SIGN_BIT = 128

fun region_sort_overflow(): int = anth_die_int()

fun region_owner_digit{c,n:nat | 16*n <= c}{i:nat | i < n}{d:nat | d < 4}(
  regions: !BufN(c), count: int(n), index: int(i), digit: int(d)
): int = let
  val byte = bufn_get(regions, 16*index + digit)
in
  if digit = 3 then
    (if ilt(byte, REGION_SIGN_BIT) then iadd(byte, REGION_SIGN_BIT) else isub(byte, REGION_SIGN_BIT))
  else byte
end

fun bucket_get(buckets: !BufN(1024), key: int): int = bufn_get32(buckets, airlock_below(key, 256))
fun bucket_set(buckets: !BufN(1024), key: int, v: int): void = bufn_set32(buckets, airlock_below(key, 256), v)

fun bucket_zero{s:nat | s <= 256} .<256-s>. (buckets: !BufN(1024), s: int(s)): void =
  if s < 256 then let val () = bufn_set32(buckets, s, 0) in bucket_zero(buckets, s + 1) end else ()

fun region_histogram{c,n:nat | 16*n <= c}{i:nat | i <= n}{d:nat | d < 4} .<n-i>. (
  regions: !BufN(c), count: int(n), buckets: !BufN(1024), index: int(i), digit: int(d), work: int
): int =
  if index < count then let
    val key = region_owner_digit(regions, count, index, digit)
    val () = bucket_set(buckets, key, iadd(bucket_get(buckets, key), 1))
  in region_histogram(regions, count, buckets, index + 1, digit, iadd(work, 1)) end else work

fun region_bucket_starts{k:nat | k <= 256} .<256-k>. (
  buckets: !BufN(1024), key: int(k), start: int, work: int
): int =
  if key < 256 then let
    val count = bucket_get(buckets, key)
    val () = bucket_set(buckets, key, start)
  in region_bucket_starts(buckets, key + 1, iadd(start, count), iadd(work, 1)) end else work

fun copy_record{c1,c2,n:nat | 16*n <= c1; 16*n <= c2}{i,j:nat | i < n; j < n}(
  source: !BufN(c1), target: !BufN(c2), count: int(n), i: int(i), j: int(j)
): void = let
  val () = bufn_set32(target, 4*j, bufn_get32(source, 4*i))
  val () = bufn_set32(target, 4*j + 1, bufn_get32(source, 4*i + 1))
  val () = bufn_set32(target, 4*j + 2, bufn_get32(source, 4*i + 2))
in bufn_set32(target, 4*j + 3, bufn_get32(source, 4*i + 3)) end

fun region_scatter{c1,c2,n:nat | 16*n <= c1; 16*n <= c2}{i:nat | i <= n}{d:nat | d < 4} .<n-i>. (
  source: !BufN(c1), target: !BufN(c2), count: int(n), buckets: !BufN(1024), index: int(i), digit: int(d), work: int
): int =
  if index < count then let
    val key = region_owner_digit(source, count, index, digit)
    val destination = airlock_below(bucket_get(buckets, key), count)
    val () = copy_record(source, target, count, index, destination)
    val () = bucket_set(buckets, key, iadd(destination, 1))
  in region_scatter(source, target, count, buckets, index + 1, digit, iadd(work, 1)) end else work

fun region_radix_passes{c1,c2,n:nat | 16*n <= c1; 16*n <= c2}{p,d:nat | d + p <= 4} .<p>. (
  passes: int(p), source: !BufN(c1), target: !BufN(c2), count: int(n), buckets: !BufN(1024), digit: int(d), work: int
): int =
  if passes > 0 then let
    val () = bucket_zero(buckets, 0)
    val histogram_work = region_histogram(source, count, buckets, 0, digit, 0)
    val prefix_work = region_bucket_starts(buckets, 0, 0, 0)
    val scatter_work = region_scatter(source, target, count, buckets, 0, digit, 0)
    val pass_work = iadd(iadd(histogram_work, prefix_work), scatter_work)
  in region_radix_passes(passes - 1, target, source, count, buckets, digit + 1, iadd(work, pass_work)) end else work

fun regions_sort_indexed{c1,c2,n:nat}(
  regions: !BufN(c1), scratch: !BufN(c2), count: int(n)
): int =
  if bufn_capacity(regions) >= 16 * count then
    (if bufn_capacity(scratch) >= 16 * count then let
      val buckets = bufn_make{1024}(1024)
      val work = region_radix_passes(4, regions, scratch, count, buckets, 0, 0)
      val () = bufn_free(buckets)
    in work end else region_sort_overflow())
  else region_sort_overflow()

fun regions_sort_open{n:nat}(regions: &Buf >> _, count: int(n)): int = let
  val [c2:int] scratch = buf_index_open(buf_make(buf_len(regions)))
  val () = buf_index_var(regions)
  val work = regions_sort_indexed(regions, scratch, count)
  val () = buf_unindex_var(regions)
  val () = bufn_free(scratch)
in work end

fun regions_sort_work(regions: &Buf >> _): int = let
  val count = idiv(buf_len(regions), FR_ENTRY_BYTES)
in
  if ilt(count, 2) then 0 else regions_sort_open(regions, airlock_nat(count))
end
