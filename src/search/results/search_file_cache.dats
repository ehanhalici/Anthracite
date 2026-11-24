#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "os/file_stamp.sats"
staload "data_text/source/text_source.sats"
staload "search/results/search_file_cache.sats"
macdef SEARCH_FILE_CACHE_BUCKETS = 128
macdef SEARCH_FILE_CACHE_BUDGET_BYTES = 67108864
macdef PATH_HASH_MULTIPLIER = 31
macdef PATH_HASH_MODULUS = 16777213

(* All buckets start empty, so building from the back is the same list. *)
fun buckets_make{n,m:nat} .<n>. (left: int(n),built: FileBuckets(m)): FileBuckets(n+m) =
  if left = 0 then built else buckets_make(left-1,FileBucketsCons(FileChain(FileEntriesNil()),built))
implement search_file_cache_make() = FileCache(buckets_make(SEARCH_FILE_CACHE_BUCKETS,FileBucketsNil()),0)

fun entries_free{c:nat} .<c>. (e: FileEntries(c)): void = case+ e of
  | ~FileEntriesNil() => ()
  | ~FileEntriesCons(path,m,stamp,bytes,rest) => let val ()=bufn_free(path) val ()=buf_free(bytes) in entries_free(rest) end
fun chain_free(c: FileChain): void = let val+ ~FileChain(e)=c in entries_free(e) end
fun buckets_free{n:nat} .<n>. (b: FileBuckets(n)): void = case+ b of
  | ~FileBucketsNil() => ()
  | ~FileBucketsCons(e,rest) => let val ()=chain_free(e) in buckets_free(rest) end
implement search_file_cache_free(cache) = let val+ ~FileCache(buckets,bytes)=cache in buckets_free(buckets) end

fun hash_text{n:nat} .<n>. (left: int(n),text: string,i: int,h: int): int =
  if left = 0 then h else hash_text(left-1,text,iadd(i,1),imod(iadd(imul(h,PATH_HASH_MULTIPLIER),c_str_byte(text,i)),PATH_HASH_MODULUS))
fun bucket_of{n:nat}(path: string,length: int(n)): int = imod(hash_text(length,path,0,7),SEARCH_FILE_CACHE_BUCKETS)

fun same_text{n,m,i:nat | m <= n; i <= m} .<m-i>. (b: !BufN(n),m: int(m),text: string,i: int(i)): bool =
  if i < m then ieq(bufn_get(b,i),c_str_byte(text,i)) andalso same_text(b,m,text,i + 1) else true
fun is_path{n,m:nat | m <= n}(b: !BufN(n),m: int(m),path: string): bool =
  ieq(m,c_strlen(path)) andalso same_text(b,m,path,0)
fun copy_of(b: !Buf): Buf = let val n=buf_len(b) var c=buf_make(imax(1,n)) val ()=buf_append_at(c,b,0,n) in c end
fun path_bytes{n:nat}(path: string,n: int(n)): Buf = let var b=buf_make(imax(1,n))
  fun fill{k:nat} .<k>. (left: int(k),b: &Buf >> _,i: int): void =
    if left = 0 then () else let val ()=buf_push(b,c_str_byte(path,i)) in fill(left-1,b,iadd(i,1)) end
  val ()=fill(n,b,0)
in b end

(* Entries already passed are kept in reverse in acc; every exit rebuilds the
   chain with rev_append, so the walk is tail recursive and its metric is the
   remaining length. *)
fun rev_append{a,r:nat} .<a>. (acc: FileEntries(a),rest: FileEntries(r)): FileEntries(a+r) = case+ acc of
  | ~FileEntriesNil() => rest
  | ~FileEntriesCons(p,m,stamp,data,more) => rev_append(more,FileEntriesCons(p,m,stamp,data,rest))
datavtype Taken = Taken of (Option_vt(Buf),FileChain)

(* Looks `path` up in one chain: a current entry yields a copy; a stale one is
   removed (its bytes freed) and reported as missing. *)
fun chain_scan{n,a:nat} .<n>. (left: FileEntries(n),acc: FileEntries(a),path: string,now: FileStamp,bytes: &int >> _): Taken =
  case+ left of
  | ~FileEntriesNil() => Taken(None_vt(),FileChain(rev_append(acc,FileEntriesNil())))
  | ~FileEntriesCons(p,m,stamp,data,rest) =>
    if not(is_path(p,m,path)) then chain_scan(rest,FileEntriesCons(p,m,stamp,data,acc),path,now,bytes)
    else if file_stamp_equal(stamp,now) then let val r=copy_of(data)
      in Taken(Some_vt(r),FileChain(rev_append(acc,FileEntriesCons(p,m,stamp,data,rest)))) end
    else let val ()=bytes := isub(bytes,buf_len(data)) val ()=bufn_free(p) val ()=buf_free(data)
      in Taken(None_vt(),FileChain(rev_append(acc,rest))) end
fun chain_take(e: &FileChain >> _,path: string,now: FileStamp,bytes: &int >> _): Option_vt(Buf) = let
  val+ ~FileChain(entries)=e
  val+ ~Taken(r,chain)=chain_scan(entries,FileEntriesNil(),path,now,bytes)
  val ()=e := chain
in r end

fun bucket_take{n:nat} .<n>. (b: &FileBuckets(n) >> _,k: int,path: string,now: FileStamp,bytes: &int >> _): Option_vt(Buf) =
  case+ b of
  | FileBucketsNil() => None_vt()
  | @FileBucketsCons(e,rest) => let
      val r=(if ieq(k,0) then chain_take(e,path,now,bytes)
        else bucket_take(rest,isub(k,1),path,now,bytes)): Option_vt(Buf)
      prval ()=fold@(b)
    in r end

fun chain_push(e: &FileChain >> _,entry: FileChain): void = let
  val+ ~FileChain(old)=e
  val+ ~FileChain(fresh)=entry
in case+ fresh of
  | ~FileEntriesNil() => e := FileChain(old)
  | ~FileEntriesCons(p,m,stamp,data,none) => let val ()=entries_free(none) in e := FileChain(FileEntriesCons(p,m,stamp,data,old)) end end

fun bucket_put{n:nat} .<n>. (b: &FileBuckets(n) >> _,k: int,entry: FileChain): void =
  case+ b of
  | FileBucketsNil() => chain_free(entry)
  | @FileBucketsCons(e,rest) => let
      val ()=(if ieq(k,0) then chain_push(e,entry) else bucket_put(rest,isub(k,1),entry)): void
      prval ()=fold@(b)
    in () end

fun read_disk(path: string,now: FileStamp,limit: int): Option_vt(Buf) =
  if now.length > g0int2int_int_lint(limit) then None_vt() else case+ text_file_read(path) of
  | ~TextFileError(code) => None_vt() | ~TextFile(data) => Some_vt(data)

(* The path owner holds its path in bufn_len bytes, inside its capacity. *)
fun entry_of{n:nat}(path: BufN(n),now: FileStamp,data: Buf): FileChain = let
  val m=bufn_len(path)
in FileChain(FileEntriesCons(path,m,now,data,FileEntriesNil())) end
fun entry_make{n:nat}(path: string,length: int(n),now: FileStamp,data: Buf): FileChain =
  entry_of(buf_index_open(path_bytes(path,length)),now,data)

(* Delayed cleanup: when the budget is passed the whole cache goes at once. *)
fun keep{n:nat}(cache: &FileCache >> _,path: string,length: int(n),now: FileStamp,data: !Buf): void = let
  val+ @FileCache(buckets,bytes)=cache
  val ()=if igt(iadd(bytes,buf_len(data)),SEARCH_FILE_CACHE_BUDGET_BYTES) then let
      val old=buckets val ()=buckets := buckets_make(SEARCH_FILE_CACHE_BUCKETS,FileBucketsNil()) val ()=buckets_free(old)
    in bytes := 0 end else ()
  val ()=bucket_put(buckets,bucket_of(path,length),
    entry_make(path,length,now,copy_of(data)))
  val ()=bytes := iadd(bytes,buf_len(data))
  prval ()=fold@(cache)
in () end

fun cached{n:nat}(cache: &FileCache >> _,path: string,length: int(n),now: FileStamp): Option_vt(Buf) = let
  val+ @FileCache(buckets,bytes)=cache
  val r=bucket_take(buckets,bucket_of(path,length),path,now,bytes)
  prval ()=fold@(cache)
in r end

fun loaded{n:nat}(cache: &FileCache >> _,path: string,length: int(n),now: FileStamp,limit: int): Option_vt(Buf) =
  case+ read_disk(path,now,limit) of
  | ~None_vt() => None_vt()
  | ~Some_vt(data) => let val ()=keep(cache,path,length,now,data) in Some_vt(data) end

implement search_file_cache_read(cache,path,limit) = let
  val length=airlock_int(c_strlen(path))
in if length < 0 then let
    val ()=println!("event=search_file_cache status=rejected reason=negative_path_length value=",length)
  in None_vt() end
  else case+ file_stamp(path) of
  | ~None_vt() => None_vt()
  | ~Some_vt(now) => (case+ cached(cache,path,length,now) of
    | ~Some_vt(data) => Some_vt(data)
    | ~None_vt() => loaded(cache,path,length,now,limit)) end
