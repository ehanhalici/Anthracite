#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "airlock.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "os/cstr.sats"
staload "effect/need.sats"
staload "search/results/search_file_cache.sats"

macdef SEARCH_FILE_CACHE_BUCKETS = 128
macdef SEARCH_FILE_CACHE_BUDGET_BYTES = 67108864
macdef PATH_HASH_MULTIPLIER = 31
macdef PATH_HASH_MODULUS = 16777213

(* The proven negation of the literal: a plain ~1 compiles to a checked operation. *)
macdef NO_BUCKET = arith_neg(1)

(* All buckets start empty, so building from the back is the same list. *)
fun buckets_make{n,m:nat} .<n>. (left: int(n), built: FileBuckets(m)): FileBuckets(n + m) =
    if left = 0 then
        built
    else
        buckets_make(left - 1, FileBucketsCons(FileChain(FileEntriesNil()), built))

implement search_file_cache_make() =
    FileCache(buckets_make(SEARCH_FILE_CACHE_BUCKETS, FileBucketsNil()), 0)

fun entries_free{c:nat} .<c>. (e: FileEntries(c)): void =
    case+ e of
    | ~FileEntriesNil() => ()
    | ~FileEntriesCons(path, m, stamp, bytes, rest) => let
            val () = bufn_free(path)
            val () = buf_free(bytes)
        in
            entries_free(rest)
        end

fun chain_free(c: FileChain): void = let
    val+ ~FileChain(e) = c
in
    entries_free(e)
end

fun buckets_free{n:nat} .<n>. (b: FileBuckets(n)): void =
    case+ b of
    | ~FileBucketsNil() => ()
    | ~FileBucketsCons(e, rest) => let
            val () = chain_free(e)
        in
            buckets_free(rest)
        end

implement search_file_cache_free(cache) = let
    val+ ~FileCache(buckets, bytes) = cache
in
    buckets_free(buckets)
end

fun hash_text{n:nat} .<n>. (left: int(n), text: string, i: int, h: int): int =
    if left = 0 then
        h
    else
        hash_text(
            left - 1,
            text,
            iadd(i, 1),
            imod(iadd(imul(h, PATH_HASH_MULTIPLIER), c_str_byte(text, i)), PATH_HASH_MODULUS)
        )

(* The one gate of the bucket list: the hash taken modulo the bucket count, parsed against it.
   The result is the bucket itself when 0 <= k < 128 and the typed sentinel ~1 otherwise (the
   remainder of a negative hash), so the walks below hold a proven bucket. *)
fun bucket_ix{n:nat}(path: string, length: int(n)): [k:int | ~1 <= k; k < 128] int(k) = let
    val [j:int] j = airlock_int(imod(hash_text(length, path, 0, 7), SEARCH_FILE_CACHE_BUCKETS))
in
    if j >= 0 then (
        if j < SEARCH_FILE_CACHE_BUCKETS then
            j
        else
            NO_BUCKET
    ) else
        NO_BUCKET
end

fun same_text{n,m,i:nat | m <= n; n <= SZ_MAX; i <= m} .<m-i>. (
    b: !BufN(n),
    m: int(m),
    text: string,
    i: int(i)
): bool =
    if i < m then
        ieq(bufn_get(b, i), c_str_byte(text, i)) andalso same_text(b, m, text, i + 1)
    else
        true

fun is_path{n,m:nat | m <= n; n <= SZ_MAX}(b: !BufN(n), m: int(m), path: string): bool =
    ieq(m, c_strlen(path)) andalso same_text(b, m, path, 0)

fun copy_of(b: !Buf): Buf = let
    val () = buf_index_borrow(b)
    val n = bufn_len(b)
    var c = buf_make(imax(1, n))
    val () = buf_append_range(c, b, 0, n)
    val () = buf_unindex_borrow(b)
in
    c
end

fun path_bytes{n:nat}(path: string, n: int(n)): Buf = let
    var b = buf_make(imax(1, n))

    fun fill{k:nat} .<k>. (left: int(k), b: &Buf >> _, i: int): void =
        if left = 0 then
            ()
        else let
            val () = buf_push(b, c_str_byte(path, i))
        in
            fill(left - 1, b, iadd(i, 1))
        end

    val () = fill(n, b, 0)
in
    b
end

(* Entries already passed are kept in reverse in acc; every exit rebuilds the
   chain with rev_append, so the walk is tail recursive and its metric is the
   remaining length. *)
fun rev_append{a,r:nat} .<a>. (acc: FileEntries(a), rest: FileEntries(r)): FileEntries(a + r) =
    case+ acc of
    | ~FileEntriesNil() => rest
    | ~FileEntriesCons(p, m, stamp, data, more) =>
        rev_append(more, FileEntriesCons(p, m, stamp, data, rest))

datavtype Taken =
    Taken of (Option_vt(Buf), FileChain)

(* Looks `path` up in one chain: a current entry yields a copy; a stale one is
   removed (its bytes freed) and reported as missing. *)
fun chain_scan{n,a:nat} .<n>. (
    left: FileEntries(n),
    acc: FileEntries(a),
    path: string,
    now: SourceStamp,
    bytes: &int >> _
): Taken =
    case+ left of
    | ~FileEntriesNil() => Taken(None_vt(), FileChain(rev_append(acc, FileEntriesNil())))
    | ~FileEntriesCons(p, m, stamp, data, rest) =>
        if not(is_path(p, m, path)) then
            chain_scan(rest, FileEntriesCons(p, m, stamp, data, acc), path, now, bytes)
        else if source_stamp_same(stamp, now) then let
            val r = copy_of(data)
        in
            Taken(Some_vt(r), FileChain(rev_append(acc, FileEntriesCons(p, m, stamp, data, rest))))
        end else let
            val () = bytes := isub(bytes, buf_len(data))
            val () = bufn_free(p)
            val () = buf_free(data)
        in
            Taken(None_vt(), FileChain(rev_append(acc, rest)))
        end

fun chain_take(
    e: &FileChain >> _,
    path: string,
    now: SourceStamp,
    bytes: &int >> _
): Option_vt(Buf) = let
    val+ ~FileChain(entries) = e
    val+ ~Taken(r, chain) = chain_scan(entries, FileEntriesNil(), path, now, bytes)
    val () = e := chain
in
    r
end

fun bucket_take{n,j:nat} .<n>. (
    b: &FileBuckets(n) >> _,
    k: int(j),
    path: string,
    now: SourceStamp,
    bytes: &int >> _
): Option_vt(Buf) =
    case+ b of
    | FileBucketsNil() => None_vt()
    | @FileBucketsCons(e, rest) => let
            val r = (
                if k = 0 then
                    chain_take(e, path, now, bytes)
                else
                    bucket_take(rest, k - 1, path, now, bytes)
            ): Option_vt(Buf)
            prval () = fold@(b)
        in
            r
        end

fun chain_push(e: &FileChain >> _, entry: FileChain): void = let
    val+ ~FileChain(old) = e
    val+ ~FileChain(fresh) = entry
in
    case+ fresh of
    | ~FileEntriesNil() => e := FileChain(old)
    | ~FileEntriesCons(p, m, stamp, data, none) => let
            val () = entries_free(none)
        in
            e := FileChain(FileEntriesCons(p, m, stamp, data, old))
        end
end

fun bucket_put{n,j:nat} .<n>. (b: &FileBuckets(n) >> _, k: int(j), entry: FileChain): void =
    case+ b of
    | FileBucketsNil() => chain_free(entry)
    | @FileBucketsCons(e, rest) => let
            val () = (
                if k = 0 then
                    chain_push(e, entry)
                else
                    bucket_put(rest, k - 1, entry)
            ): void
            prval () = fold@(b)
        in
            ()
        end

(* The path owner holds its path in bufn_len bytes, inside its capacity. *)
fun entry_of{n:nat | n <= SZ_MAX}(path: BufN(n), now: SourceStamp, data: Buf): FileChain = let
    val m = bufn_len(path)
in
    FileChain(FileEntriesCons(path, m, now, data, FileEntriesNil()))
end

fun entry_make{n:nat}(path: string, length: int(n), now: SourceStamp, data: Buf): FileChain =
    entry_of(buf_index_open(path_bytes(path, length)), now, data)

(* Delayed cleanup: when the budget is passed the whole cache goes at once. *)
fun keep{n:nat}(
    cache: &FileCache >> _,
    path: string,
    length: int(n),
    now: SourceStamp,
    data: !Buf
): void = let
    val+ @FileCache(buckets, bytes) = cache
    val () =
        if igt(iadd(bytes, buf_len(data)), SEARCH_FILE_CACHE_BUDGET_BYTES) then let
            val old = buckets
            val () = buckets := buckets_make(SEARCH_FILE_CACHE_BUCKETS, FileBucketsNil())
            val () = buckets_free(old)
        in
            bytes := 0
        end else
            ()
    val k = bucket_ix(path, length)
    val entry = entry_make(path, length, now, copy_of(data))
    val () = (
        if k >= 0 then
            bucket_put(buckets, k, entry)
        else
            chain_free(entry)
    )
    val () = bytes := iadd(bytes, buf_len(data))
    prval () = fold@(cache)
in
    ()
end

fun cached{n:nat}(
    cache: &FileCache >> _,
    path: string,
    length: int(n),
    now: SourceStamp
): Option_vt(Buf) = let
    val+ @FileCache(buckets, bytes) = cache
    val k = bucket_ix(path, length)
    val r = (
        if k >= 0 then
            bucket_take(buckets, k, path, now, bytes)
        else
            None_vt()
    ): Option_vt(Buf)
    prval () = fold@(cache)
in
    r
end

fun path_length(path: string): Option_vt([n:nat] int(n)) = let
    val length = airlock_int(c_strlen(path))
in
    if length < 0 then let
        val () = println!(
            "event=search_file_cache status=rejected reason=negative_path_length value=",
            length
        )
    in
        None_vt()
    end else
        Some_vt(length)
end

implement search_file_cache_lookup(cache, path, now, limit) =
    if not(now.exists) then
        CacheSkip()
    else if now.length > g0int2int_int_lint(limit) then
        CacheSkip()
    else
        case+ path_length(path) of
        | ~None_vt() => CacheSkip()
        | ~Some_vt(length) => (
                case+ cached(cache, path, length, now) of
                | ~Some_vt(data) => CacheHit(data)
                | ~None_vt() => CacheMiss()
            )

implement search_file_cache_keep(cache, path, now, data) =
    case+ path_length(path) of
    | ~None_vt() => ()
    | ~Some_vt(length) => keep(cache, path, length, now, data)
