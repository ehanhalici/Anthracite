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
staload "foundation/arith.sats"
staload "mem.sats"
staload "core_runtime/workers.sats"
staload "search/ix_store.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_results.sats"
staload "search/results/search_file_cache.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"

%{#
#include "core_runtime/kernel/kernel.cats"
%}

typedef SearchStamp = @{
    generation = Nat,
    chunk = SearchChunk
}

(* One file of a job: its catalog record and its path (path_length bytes at path_offset of the
   job's paths). *)
typedef SearchJobFile = @{
    file = Nat,
    path_offset = Sz,
    path_length = Sz
}

(* Query, case-map path, concatenated paths, the n files. They are a range of the catalog
   (32 bytes a record inside a size). *)
datavtype SearchJobOf(n:int) =
    {l:addr | 32 * n <= SZ_MAX} SearchJob(n) of (
        SearchStamp,
        Buf,
        Buf,
        Buf,
        arrayptr(SearchJobFile, l, n),
        int(n)
    )

vtypedef SearchJob = [n:nat] SearchJobOf(n)

(* What a worker did with one file: its rows are the rows of the result from first on (the file
   header, then the matches), none for a file without a match, ~1 for a file not searched (no
   pattern on the worker). *)
typedef SearchDone = @{
    file = Nat,
    first = Nat,
    rows = [r:int | r >= ~1] int(r),
    matches = Nat,
    cut = SearchCut
}

(* Text, then the r rows (row numbers and text offsets relative to this result), then the
   n file records. A record's row range is validated against r once, when the main thread merges
   the record. The index b says whether there is a result at all: SearchResultNone, the empty value of
   a parking slot, holds no memory. *)
datavtype SearchSlotOf(b:bool,n:int,r:int) =
    | SearchResultNone(false, 0, 0) of ()
    | {l:addr | 32 * n <= SZ_MAX} SearchResult(true, n, r) of (
          SearchStamp,
          Buf,
          SearchStoreOf(r),
          arrayptr(SearchDone, l, n),
          int(n)
      )

vtypedef SearchResultOf(n:int,r:int) = SearchSlotOf(true, n, r)
vtypedef SearchResult = [n,r:nat] SearchResultOf(n, r)
vtypedef SearchSlot = [b:bool; n,r:nat] SearchSlotOf(b, n, r)
vtypedef SearchNoResult = SearchSlotOf(false, 0, 0)

(* The parking slots of the running plan (core_runtime/workers.sats, search_park_raw): park answers the
   empty value given, or the result when it was not parked; unpark the parked result, or the empty
   value given. *)
fn search_result_park(
    chunk: SearchChunk,
    result: SearchResult,
    parked: SearchNoResult
):<!ref,!wrt> SearchSlot = "mac#anth_search_park"
fn search_result_unpark(
    chunk: SearchChunk,
    none: SearchNoResult
):<!ref,!wrt> SearchSlot = "mac#anth_search_unpark"

(* Worker side: the worker keeps one compiled pattern, keyed by its query. A job with a new
   query asks for the case map (search_job_pattern_need; none when the key is the job's
   query, or the query is too long), then compiles it (search_job_pattern). *)
datavtype PatternUpdate =
      PatternKeep of ()
    | PatternNew of (Option_vt(Need(nk_file)))

datavtype PatternMap =
      MapKeep of ()
    | MapNew of (Option_vt(Answer(nk_file)))

fun search_job_pattern_need(key: !Buf, job: !SearchJob):<1> PatternUpdate
fun search_job_pattern(
    slot: Option_vt(LiteralPattern),
    key: &Buf >> _,
    job: !SearchJob,
    map: PatternMap
):<1> PatternMade

(* A job runs file by file and reads nothing itself: each file's source stamp is asked
   (NeedSourceStamp), the worker's cache answers it or the source is asked (NeedSourceFile),
   and the file is matched. The worker shell (ui_workspace/workers) fulfils the requests under
   its thread's capability. The index of SearchRun(r) is the files left. *)
datavtype SearchRun(int) =
    | {l,d:addr}{n,i:nat | i <= n; 32 * n <= SZ_MAX} SearchRunOf(n - i) of (
          SearchStamp,
          Buf,
          Buf,
          Buf,
          arrayptr(SearchJobFile, l, n),
          int(n),
          int(i),
          Buf,
          SearchStore,
          arrayptr(SearchDone, d, n)
      )

(* The run is over, its next file waits for a source, or the next file has no path of its own in the
   job (a broken record): it is recorded as not searched and the run is past it. *)
datavtype SearchNext(int) =
    | {r:nat} SearchNextDone(r) of (SearchResult)
    | {r:pos} SearchNextPassed(r) of (SearchRun(r - 1))
    | {r:pos} SearchNextFile(r) of (Need(nk_source), SearchRun(r))

datavtype SearchFile(int) =
    | {r:pos} SearchFileDone(r) of (SearchRun(r - 1))
    | {r:pos} SearchFileRead(r) of (Need(nk_srcfile), SourceStamp, SearchRun(r))

fun search_job_start(job: SearchJob):<1> [r:nat] SearchRun(r)
(* Without a pattern every file is recorded as not searched (no request). *)
fun search_job_next{b:bool}{r:nat}(
    slot: !option_vt(LiteralPattern, b),
    run: SearchRun(r)
):<1> SearchNext(r)
fun search_job_stamped{b:bool}{r:pos}(
    slot: !option_vt(LiteralPattern, b),
    cache: &FileCache >> _,
    run: SearchRun(r),
    a: Answer(nk_source)
):<1> SearchFile(r)
fun search_job_read{b:bool}{r:pos}(
    slot: !option_vt(LiteralPattern, b),
    cache: &FileCache >> _,
    run: SearchRun(r),
    stamp: SourceStamp,
    a: Answer(nk_srcfile)
):<1> SearchRun(r - 1)

(* Main side. files: files merged this step; matched: of those, files with
   matches; truncated: some file was cut short; too_large: of those, files whose source was too
   large to search; done: search finished. *)
typedef SearchMerged = @{
    files = Nat,
    matched = Nat,
    truncated = bool,
    too_large = Nat,
    done = bool
}

fun search_parallel_available():<1> bool
(* Plans the chunks of a new run over files. A file whose size is not known counts as no bytes; the
   caller logs them (app_search_begin). *)
fun search_parallel_begin(files: !IxFiles):<1> void

(* One step merges the chunks that arrived, in catalog order. A file a worker could not
   search (it had no pattern) is searched here, from its source: the merge then stops with
   the request for it (SearchStepRead) and resumes from the answer (search_parallel_resume). *)
datavtype SearchMergeCursor =
    {n,r,i:nat | i < n} SearchMergeCursorOf of (SearchResultOf(n, r), int(i), Nat, SearchMerged)

datavtype SearchStep =
    | SearchStepDone of (SearchMerged)
    (* the request, where the merge stopped, and whether the step's chunks were planned *)
    | SearchStepRead of (Need(nk_srcfile), SearchMergeCursor, bool)

fun search_parallel_step(
    files: !IxFiles,
    paths: !Buf,
    query: !Buf,
    case_map: !Buf,
    tabs: !Tabs,
    pattern: !LiteralPattern,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _
):<1> SearchStep
(* The files too large to search that the merge had met. *)
fun search_merge_cursor_free(cursor: SearchMergeCursor):<1> Nat
fun search_parallel_resume(
    cursor: SearchMergeCursor,
    a: Answer(nk_srcfile),
    planned: bool,
    files: !IxFiles,
    paths: !Buf,
    tabs: !Tabs,
    pattern: !LiteralPattern,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _
):<1> SearchStep
(* Drops parked results and ends the run; stale in-flight results are
   discarded when they arrive (generation mismatch). *)
fun search_parallel_cancel():<1> void
(* Takes (and, for a finished run, disposes) results that have arrived. *)
fun search_parallel_settle():<1> void
