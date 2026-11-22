(* File bytes cached by one worker thread (no sharing, no locks): entries are
   keyed by path and revalidated by file stamp on every read. Buckets are a
   fixed list of SEARCH_FILE_CACHE_BUCKETS chains. Cleanup is delayed: nothing
   is released until the budget is passed, then the whole cache is dropped. *)
staload "mem.sats"
staload "os/file_stamp.sats"
(* The bucket count is an index: it is the termination metric of the bucket
   walks. A cache always has 128 buckets (SEARCH_FILE_CACHE_BUCKETS in the .dats).
   The chains stay unindexed: stale entries are unlinked in place, which would
   need an existential post-state length the checker cannot merge across the
   branches of an in-place walk. *)
(* The path is an owner indexed by its capacity n with its m bytes inside it
   (m <= n, proven when the entry is made): comparing it reads no unchecked byte. *)
datavtype FileEntries = FileEntriesNil | {n,m:nat | m <= n} FileEntriesCons of (BufN(n),int(m),FileStamp,Buf,FileEntries)
datavtype FileBuckets(int) = | FileBucketsNil(0) | {n:nat} FileBucketsCons(n+1) of (FileEntries,FileBuckets(n))
datavtype FileCache = FileCache of (FileBuckets(128),int)
fun search_file_cache_make(): FileCache
fun search_file_cache_free(cache: FileCache): void
(* A copy of the file's bytes, or None_vt when it cannot be read or is larger than limit. *)
fun search_file_cache_read(cache: &FileCache >> _,path: string,limit: int): Option_vt(Buf)
