#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/file_stamp.sats"
staload "data_text/source/text_source.sats"
staload "search/results/search_file_cache.sats"
macdef SEARCH_FILE_CACHE_BUCKETS = 128
macdef SEARCH_FILE_CACHE_BUDGET_BYTES = 67108864
macdef PATH_HASH_MULTIPLIER = 31
macdef PATH_HASH_MODULUS = 16777213

(* All buckets start empty, so building from the back is the same list. *)
fun buckets_make{n,m:nat} .<n>. (left: int(n),built: FileBuckets(m)): FileBuckets(n+m) =
  if left = 0 then built else buckets_make(left-1,FileBucketsCons(FileEntriesNil(),built))
implement search_file_cache_make() = FileCache(buckets_make(SEARCH_FILE_CACHE_BUCKETS,FileBucketsNil()),0)

fun entries_free_with_fuel{f:nat} .<f>. (fuel: int f, e: FileEntries): void =
  if recursion_fuel_available(fuel) then (case+ e of
    | ~FileEntriesNil() => ()
    | ~FileEntriesCons(path,m,stamp,bytes,rest) => let val ()=bufn_free(path) val ()=buf_free(bytes) in entries_free_with_fuel(fuel-1,rest) end)
  else anth_die_drop(e)
fun entries_free(e: FileEntries): void = entries_free_with_fuel(airlock_nat(MAX_REC_FUEL),e)
fun buckets_free{n:nat} .<n>. (b: FileBuckets(n)): void = case+ b of
  | ~FileBucketsNil() => ()
  | ~FileBucketsCons(e,rest) => let val ()=entries_free(e) in buckets_free(rest) end
implement search_file_cache_free(cache) = let val+ ~FileCache(buckets,bytes)=cache in buckets_free(buckets) end

fun hash_text{n:nat} .<n>. (left: int(n),text: string,i: int,h: int): int =
  if left = 0 then h else hash_text(left-1,text,iadd(i,1),imod(iadd(imul(h,PATH_HASH_MULTIPLIER),c_str_byte(text,i)),PATH_HASH_MODULUS))
fun bucket_of(path: string): int = imod(hash_text(airlock_nat(c_strlen(path)),path,0,7),SEARCH_FILE_CACHE_BUCKETS)

fun same_text{n,m,i:nat | m <= n; i <= m} .<m-i>. (b: !BufN(n),m: int(m),text: string,i: int(i)): bool =
  if i < m then ieq(bufn_get(b,i),c_str_byte(text,i)) andalso same_text(b,m,text,i + 1) else true
fun is_path{n,m:nat | m <= n}(b: !BufN(n),m: int(m),path: string): bool =
  ieq(m,c_strlen(path)) andalso same_text(b,m,path,0)
fun copy_of(b: !Buf): Buf = let val n=buf_len(b) var c=buf_make(imax(1,n)) val ()=buf_append_at(c,b,0,n) in c end
fun path_bytes(path: string): Buf = let val n=c_strlen(path) var b=buf_make(imax(1,n))
  fun fill{k:nat} .<k>. (left: int(k),b: &Buf >> _,i: int): void =
    if left = 0 then () else let val ()=buf_push(b,c_str_byte(path,i)) in fill(left-1,b,iadd(i,1)) end
  val ()=fill(airlock_nat(n),b,0)
in b end

(* Looks `path` up in one chain: a current entry yields a copy; a stale one is
   removed (its bytes freed) and reported as missing. *)
fun chain_take{n:nat} .<n>. (left: int(n),e: &FileEntries >> _,path: string,now: FileStamp,bytes: &int >> _): Option_vt(Buf) =
  if left = 0 then None_vt() else case+ e of
  | FileEntriesNil() => None_vt()
  | @FileEntriesCons{n0,m0}(p,m,stamp,data,rest) =>
    if not(is_path(p,m,path)) then let val r=chain_take(left-1,rest,path,now,bytes) prval ()=fold@(e) in r end
    else if file_stamp_equal(stamp,now) then let val r=copy_of(data) prval ()=fold@(e) in Some_vt(r) end
    else let
      val ()=bytes := isub(bytes,buf_len(data)) val tail=rest
      val ()=bufn_free(p) val ()=buf_free(data) val ()=free@{n0,m0}(e) val ()=e := tail
    in None_vt() end

fun bucket_take{n:nat} .<n>. (b: &FileBuckets(n) >> _,k: int,path: string,now: FileStamp,bytes: &int >> _): Option_vt(Buf) =
  case+ b of
  | FileBucketsNil() => None_vt()
  | @FileBucketsCons(e,rest) => let
      val r=(if ieq(k,0) then chain_take(airlock_nat(MAX_REC_FUEL),e,path,now,bytes)
        else bucket_take(rest,isub(k,1),path,now,bytes)): Option_vt(Buf)
      prval ()=fold@(b)
    in r end

fun bucket_put{n:nat} .<n>. (b: &FileBuckets(n) >> _,k: int,entry: FileEntries): void =
  case+ b of
  | FileBucketsNil() => entries_free(entry)
  | @FileBucketsCons(e,rest) => let
      val ()=(if ieq(k,0) then (case+ entry of
          | ~FileEntriesNil() => ()
          | ~FileEntriesCons(p,m,stamp,data,none) => let val ()=entries_free(none) in e := FileEntriesCons(p,m,stamp,data,e) end)
        else bucket_put(rest,isub(k,1),entry)): void
      prval ()=fold@(b)
    in () end

fun read_disk(path: string,now: FileStamp,limit: int): Option_vt(Buf) =
  if now.length > g0int2int_int_lint(limit) then None_vt() else case+ text_file_read(path) of
  | ~TextFileError(code) => None_vt() | ~TextFile(data) => Some_vt(data)

fun entry_unfit{n:nat}(path: BufN(n),data: Buf): FileEntries = let
  val ()=anth_die_drop(path) val ()=anth_die_drop(data) in anth_die_box() end
fun entry_sized{n,m:nat | m <= n}(path: BufN(n),m: int(m),now: FileStamp,data: Buf): FileEntries =
  FileEntriesCons(path,m,now,data,FileEntriesNil())
fun entry_of{n:nat}(path: BufN(n),length: int,now: FileStamp,data: Buf): FileEntries = let
  val m=airlock_int(length)
in if m >= 0 then (if m <= bufn_capacity(path) then entry_sized(path,m,now,data) else entry_unfit(path,data))
  else entry_unfit(path,data) end
fun entry_make(path: string,now: FileStamp,data: Buf): FileEntries =
  entry_of(buf_index_open(path_bytes(path)),c_strlen(path),now,data)

(* Delayed cleanup: when the budget is passed the whole cache goes at once. *)
fun keep(cache: &FileCache >> _,path: string,now: FileStamp,data: !Buf): void = let
  val+ @FileCache(buckets,bytes)=cache
  val ()=if igt(iadd(bytes,buf_len(data)),SEARCH_FILE_CACHE_BUDGET_BYTES) then let
      val old=buckets val ()=buckets := buckets_make(SEARCH_FILE_CACHE_BUCKETS,FileBucketsNil()) val ()=buckets_free(old)
    in bytes := 0 end else ()
  val ()=bucket_put(buckets,bucket_of(path),
    entry_make(path,now,copy_of(data)))
  val ()=bytes := iadd(bytes,buf_len(data))
  prval ()=fold@(cache)
in () end

fun cached(cache: &FileCache >> _,path: string,now: FileStamp): Option_vt(Buf) = let
  val+ @FileCache(buckets,bytes)=cache
  val r=bucket_take(buckets,bucket_of(path),path,now,bytes)
  prval ()=fold@(cache)
in r end

fun loaded(cache: &FileCache >> _,path: string,now: FileStamp,limit: int): Option_vt(Buf) =
  case+ read_disk(path,now,limit) of
  | ~None_vt() => None_vt()
  | ~Some_vt(data) => let val ()=keep(cache,path,now,data) in Some_vt(data) end

implement search_file_cache_read(cache,path,limit) = case+ file_stamp(path) of
  | ~None_vt() => None_vt()
  | ~Some_vt(now) => (case+ cached(cache,path,now) of
    | ~Some_vt(data) => Some_vt(data)
    | ~None_vt() => loaded(cache,path,now,limit))
