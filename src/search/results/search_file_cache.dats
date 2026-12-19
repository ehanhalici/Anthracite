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

stadef PATH_HASH_MODULUS_S = 16777213

(* All buckets start empty, so building from the back is the same list. *)
fun buckets_make{n,m:nat} .<n>. (left: int(n), built: FileBuckets(m)):<> FileBuckets(n + m) =
    if left = 0 then
        built
    else
        buckets_make(left - 1, FileBucketsCons(FileChain(FileEntriesNil()), built))

implement search_file_cache_make() =
    FileCache(buckets_make(SEARCH_FILE_CACHE_BUCKETS, FileBucketsNil()), 0)

fun entries_free{c:nat} .<c>. (e: FileEntries(c)):<1> void =
    case+ e of
    | ~FileEntriesNil() => ()
    | ~FileEntriesCons(path, m, stamp, bytes, rest) => let
            val () = bufn_free(path)
            val () = buf_free(bytes)
        in
            entries_free(rest)
        end

fn chain_free(c: FileChain):<1> void = let
    val+ ~FileChain(e) = c
in
    entries_free(e)
end

fun buckets_free{n:nat} .<n>. (b: FileBuckets(n)):<1> void =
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

typedef PathHash = [h:nat | h < PATH_HASH_MODULUS_S] int(h)

(* The byte of the path at i as C reads it (an unsigned char, 0 past the end): the one gate of
   the hash, so the hash step below works on a proven 0..255. *)
fn path_byte(text: string, i: int):<1> [b:nat | b < 256] int(b) = let
    val [b:int] b = airlock_int(c_str_byte(text, i))
in
    if b < 0 then 0 else if b < 256 then b else 0
end

fun hash_text{n,i:nat | i + n <= SZ_MAX} .<n>. (
    left: int(n),
    text: string,
    i: int(i),
    h: PathHash
):<1> PathHash =
    if left = 0 then
        h
    else
        hash_text(
            left - 1,
            text,
            i + 1,
            arith_nmod(h * PATH_HASH_MULTIPLIER + path_byte(text, i), PATH_HASH_MODULUS)
        )

(* The bucket of a path: the hash (a natural) taken modulo the bucket count, so the walks below
   hold a proven bucket. *)
fn bucket_ix{n:nat | n <= SZ_MAX}(path: string, length: int(n)):<1> [k:nat | k < 128] int(k) =
    arith_nmod(hash_text(length, path, 0, 7), SEARCH_FILE_CACHE_BUCKETS)

fun same_text{n,m,i:nat | m <= n; n <= SZ_MAX; i <= m} .<m-i>. (
    b: !BufN(n),
    m: int(m),
    text: string,
    i: int(i)
):<1> bool =
    if i < m then
        ieq(bufn_get(b, i), c_str_byte(text, i)) andalso same_text(b, m, text, i + 1)
    else
        true

fn is_path{n,m:nat | m <= n; n <= SZ_MAX}(b: !BufN(n), m: int(m), path: string):<1> bool =
    ieq(m, c_strlen(path)) andalso same_text(b, m, path, 0)

fn copy_of(b: !Buf):<1> Buf = let
    val () = buf_index_borrow(b)
    val n = bufn_len(b)
    var c = buf_make(max(1, n))
    val () = buf_append_range(c, b, 0, n)
    val () = buf_unindex_borrow(b)
in
    c
end

fn path_bytes{n:nat | n <= SZ_MAX}(path: string, n: int(n)):<1> Buf = let
    var b = buf_make(max(1, n))

    fun fill{k,i:nat | i + k <= SZ_MAX} .<k>. (left: int(k), b: &Buf >> _, i: int(i)):<1> void =
        if left = 0 then
            ()
        else let
            val () = buf_push(b, path_byte(path, i))
        in
            fill(left - 1, b, i + 1)
        end

    val () = fill(n, b, 0)
in
    b
end

(* Entries already passed are kept in reverse in acc; every exit rebuilds the
   chain with rev_append, so the walk is tail recursive and its metric is the
   remaining length. *)
fun rev_append{a,r:nat} .<a>. (acc: FileEntries(a), rest: FileEntries(r)):<> FileEntries(a + r) =
    case+ acc of
    | ~FileEntriesNil() => rest
    | ~FileEntriesCons(p, m, stamp, data, more) =>
        rev_append(more, FileEntriesCons(p, m, stamp, data, rest))

(* The copy found (if any), the chain without a stale entry, and the bytes that entry held. *)
datavtype Taken =
    Taken of (Option_vt(Buf), FileChain, Sz)

(* The copy found (if any) and the bytes of the stale entry dropped on the way. *)
datavtype Took =
    Took of (Option_vt(Buf), Sz)

(* Looks `path` up in one chain: a current entry yields a copy; a stale one is
   removed (its bytes freed) and reported as missing. *)
fun chain_scan{n,a:nat} .<n>. (
    left: FileEntries(n),
    acc: FileEntries(a),
    path: string,
    now: SourceStamp
):<1> Taken =
    case+ left of
    | ~FileEntriesNil() => Taken(None_vt(), FileChain(rev_append(acc, FileEntriesNil())), 0)
    | ~FileEntriesCons(p, m, stamp, data, rest) =>
        if not(is_path(p, m, path)) then
            chain_scan(rest, FileEntriesCons(p, m, stamp, data, acc), path, now)
        else if source_stamp_same(stamp, now) then let
            val r = copy_of(data)
        in
            Taken(
                Some_vt(r),
                FileChain(rev_append(acc, FileEntriesCons(p, m, stamp, data, rest))),
                0
            )
        end else let
            val freed = buf_len(data)
            val () = bufn_free(p)
            val () = buf_free(data)
        in
            Taken(None_vt(), FileChain(rev_append(acc, rest)), freed)
        end

fn chain_take(e: &FileChain >> _, path: string, now: SourceStamp):<1> Took = let
    val+ ~FileChain(entries) = e
    val+ ~Taken(r, chain, freed) = chain_scan(entries, FileEntriesNil(), path, now)
    val () = e := chain
in
    Took(r, freed)
end

fun bucket_take{n,j:nat} .<n>. (
    b: &FileBuckets(n) >> _,
    k: int(j),
    path: string,
    now: SourceStamp
):<1> Took =
    case+ b of
    | FileBucketsNil() => Took(None_vt(), 0)
    | @FileBucketsCons(e, rest) => let
            val r = (
                if k = 0 then
                    chain_take(e, path, now)
                else
                    bucket_take(rest, k - 1, path, now)
            ): Took
            prval () = fold@(b)
        in
            r
        end

fn chain_push(e: &FileChain >> _, entry: FileChain):<1> void = let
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

fun bucket_put{n,j:nat} .<n>. (b: &FileBuckets(n) >> _, k: int(j), entry: FileChain):<1> void =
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
fn entry_of{n:nat | n <= SZ_MAX}(path: BufN(n), now: SourceStamp, data: Buf):<> FileChain = let
    val m = bufn_len(path)
in
    FileChain(FileEntriesCons(path, m, now, data, FileEntriesNil()))
end

fn entry_make{n:nat | n <= SZ_MAX}(
    path: string,
    length: int(n),
    now: SourceStamp,
    data: Buf
):<1> FileChain = entry_of(buf_index_open(path_bytes(path, length)), now, data)

(* The bytes held once an entry of size is kept: the total when it stays within the budget; past
   it the whole cache is dropped and only the new entry counts. *)
fn held_after{t:nat}{s:nat | s <= SZ_MAX}(
    buckets: &FileBuckets(128) >> _,
    total: int(t),
    size: int(s)
):<1> Sz =
    if total <= SEARCH_FILE_CACHE_BUDGET_BYTES then
        total
    else let
        val old = buckets
        val () = buckets := buckets_make(SEARCH_FILE_CACHE_BUCKETS, FileBucketsNil())
        val () = buckets_free(old)
    in
        size
    end

(* Delayed cleanup: when the budget is passed the whole cache goes at once. *)
fn keep{n:nat | n <= SZ_MAX}(
    cache: &FileCache >> _,
    path: string,
    length: int(n),
    now: SourceStamp,
    data: !Buf
):<1> void = let
    val+ @FileCache(buckets, bytes) = cache
    val size = buf_len(data)
    val total = bytes + size
    val () = bytes := held_after(buckets, total, size)
    val k = bucket_ix(path, length)
    val entry = entry_make(path, length, now, copy_of(data))
    val () = bucket_put(buckets, k, entry)
    prval () = fold@(cache)
in
    ()
end

(* The bytes still held after the entries that went: the count is the bytes of the entries, so it
   never falls below one entry's size (the floor keeps the count a size class). *)
fn released(held: Sz, size: Sz):<> Sz = if held >= size then held - size else 0

fn cached{n:nat | n <= SZ_MAX}(
    cache: &FileCache >> _,
    path: string,
    length: int(n),
    now: SourceStamp
):<1> Option_vt(Buf) = let
    val+ @FileCache(buckets, bytes) = cache
    val k = bucket_ix(path, length)
    val+ ~Took(r, freed) = bucket_take(buckets, k, path, now)
    val () = bytes := released(bytes, freed)
    prval () = fold@(cache)
in
    r
end

(* A path length is a size: a length below 0 (C reports none) or past the size class is no path
   of any buffer, so it is rejected with the one log line (the value tells which). *)
fn reject_length(length: int):<1> Option_vt([n:nat | n <= SZ_MAX] int(n)) = let
    val () = println!(
        "event=search_file_cache status=rejected reason=negative_path_length value=",
        length
    )
in
    None_vt()
end

fn path_length(path: string):<1> Option_vt([n:nat | n <= SZ_MAX] int(n)) = let
    val length = airlock_int(c_strlen(path))
in
    if length < 0 then
        reject_length(length)
    else if length > SZ_MAX_VALUE then
        reject_length(length)
    else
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
        | ~Some_vt(length) =>
            case+ cached(cache, path, length, now) of
            | ~Some_vt(data) => CacheHit(data)
            | ~None_vt() => CacheMiss()

implement search_file_cache_keep(cache, path, now, data) =
    case+ path_length(path) of
    | ~None_vt() => ()
    | ~Some_vt(length) => keep(cache, path, length, now, data)
