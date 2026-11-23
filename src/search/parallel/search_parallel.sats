(* Literal vault search on worker threads.

   The file catalog is split into chunks that fit one worker's L2 work chunk
   (anth_workers_chunk_bytes); a file is never split, and a file larger than
   the chunk is a chunk of its own. Chunks are also kept small enough that
   every active worker gets at least two, so a slow worker cannot hold the
   search back (idle workers steal queued chunks).

   A worker reads each file from disk, matches it and records its rows as if
   the file were searched first (row 0). The main thread merges chunks in
   catalog order and applies SEARCH_RESULT_LIMIT exactly as the sequential
   search does. Files open in tabs are searched from their buffer on the main
   thread instead. *)
staload "mem.sats"
staload "search/ix_store.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_results.sats"
staload "search/results/search_file_cache.sats"
staload "ui_workspace/tabs/ui_tab.sats"
%{#
#include "core_runtime/kernel/kernel.cats"
%}
typedef SearchStamp = @{generation=int,chunk=int}
(* Query, case-map path, concatenated paths, n file records (SEARCH_JOB_FILE_WORDS = 3
   words, 12 bytes each, inside the capacity c: checked where the job is made), n. *)
datavtype SearchJobOf(n:int) = {c:nat | 12*n <= c} SearchJob(n) of (SearchStamp,Buf,Buf,Buf,BufN(c),int(n))
vtypedef SearchJob = [n:nat] SearchJobOf(n)
(* Text, then the metadata (SEARCH_RESULT_WORDS = 4 words, 16 bytes per row) and the
   jumps (SEARCH_JUMP_WORDS = 3 words, 12 bytes per row) of r rows (row indices and
   text offsets relative to this result), then n file records (SEARCH_DONE_WORDS = 5
   words, 20 bytes each), n and r. The capacities hold the rows and records,
   checked once where the worker seals its result; a record's row range is
   validated against r once, when the main thread merges the record. *)
datavtype SearchResultOf(n:int,r:int) = {cd,cm,cj:nat | 20*n <= cd; 16*r <= cm; 12*r <= cj}
  SearchResult(n,r) of (SearchStamp,Buf,BufN(cm),BufN(cj),BufN(cd),int(n),int(r))
vtypedef SearchResult = [n,r:nat] SearchResultOf(n,r)
(* Typed transfer through the pool (ui_workspace/workers/worker_jobs.dats). *)
fun search_job_submit(worker: int,job: SearchJob): void
fun search_result_take(worker: int): SearchResult
fun search_result_park(chunk: int,result: SearchResult): void = "mac#anth_k_park_box"
fun search_result_unpark(chunk: int): SearchResult = "mac#anth_k_unpark_box"

(* Worker side: the worker keeps one compiled pattern, keyed by its query. *)
fun search_job_pattern(slot: Option_vt(LiteralPattern),key: &Buf >> _,job: !SearchJob): Option_vt(LiteralPattern)
fun search_job_run{b:bool}(slot: !option_vt(LiteralPattern,b),cache: &FileCache >> _,job: SearchJob): SearchResult

(* Main side. files: files merged this step; matched: of those, files with
   matches; truncated: some file was cut short; done: search finished. *)
typedef SearchMerged = @{files=int,matched=int,truncated=bool,done=bool}
fun search_parallel_available(): bool
fun search_parallel_begin(files: !IxFiles): void
fun search_parallel_step(files: !IxFiles,paths: !Buf,query: !Buf,case_map: !Buf,tabs: !Tabs,pattern: !LiteralPattern,
  hits: &Buf >> _,meta: &Buf >> _,jumps: &Buf >> _,rows: &int >> _): SearchMerged
(* Drops parked results and ends the run; stale in-flight results are
   discarded when they arrive (generation mismatch). *)
fun search_parallel_cancel(): void
(* Takes (and, for a finished run, disposes) results that have arrived. *)
fun search_parallel_settle(): void
