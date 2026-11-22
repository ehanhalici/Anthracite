(* File bytes cached by one worker thread (no sharing, no locks): entries are
   keyed by path and revalidated by file stamp on every read. Buckets are a
   fixed list of SEARCH_FILE_CACHE_BUCKETS chains. Cleanup is delayed: nothing
   is released until the budget is passed, then the whole cache is dropped. *)
staload "mem.sats"
staload "os/file_stamp.sats"
(* The bucket count is an index: it is the termination metric of the bucket
   walks. A cache always has 128 buckets (SEARCH_FILE_CACHE_BUCKETS in the .dats).
   A chain is indexed by its length, the metric of every chain walk; a bucket
   hides that length behind FileChain because unlinking a stale entry changes
   it (the walks move entries to a reversed accumulator and rebuild the chain,
   so the post-state length is an existential of the result, not of an in-place
   cell). *)
(* The path is an owner indexed by its capacity n with its m bytes inside it
   (m <= n, proven when the entry is made): comparing it reads no unchecked byte. *)
datavtype FileEntries(int) = | FileEntriesNil(0) | {c,n,m:nat | m <= n} FileEntriesCons(c+1) of (BufN(n),int(m),FileStamp,Buf,FileEntries(c))
datavtype FileChain = {c:nat} FileChain of FileEntries(c)
datavtype FileBuckets(int) = | FileBucketsNil(0) | {n:nat} FileBucketsCons(n+1) of (FileChain,FileBuckets(n))
datavtype FileCache = FileCache of (FileBuckets(128),int)
fun search_file_cache_make(): FileCache
fun search_file_cache_free(cache: FileCache): void
(* A copy of the file's bytes, or None_vt when it cannot be read or is larger than limit. *)
fun search_file_cache_read(cache: &FileCache >> _,path: string,limit: int): Option_vt(Buf)
