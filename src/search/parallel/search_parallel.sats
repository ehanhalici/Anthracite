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
    generation = int,
    chunk = int
}

(* Query, case-map path, concatenated paths, n file records (SEARCH_JOB_FILE_WORDS = 3
   words, 12 bytes each, inside the capacity c: checked where the job is made), n. The
   files are a range of the catalog (32 bytes a record inside a size), so the job's
   done table (20 bytes a file) is a size too. *)
datavtype SearchJobOf(n:int) =
    {c:nat | 12 * n <= c; c <= SZ_MAX; 20 * n <= SZ_MAX} SearchJob(n) of (
        SearchStamp,
        Buf,
        Buf,
        Buf,
        BufN(c),
        int(n)
    )

vtypedef SearchJob = [n:nat] SearchJobOf(n)

(* Text, then the metadata (SEARCH_RESULT_WORDS = 4 words, 16 bytes per row) and the
   jumps (SEARCH_JUMP_WORDS = 3 words, 12 bytes per row) of r rows (row indices and
   text offsets relative to this result), then n file records (SEARCH_DONE_WORDS = 5
   words, 20 bytes each), n and r. The capacities (sizes) hold the rows and records,
   checked once where the worker seals its result; a record's row range is
   validated against r once, when the main thread merges the record. *)
datavtype SearchResultOf(n:int,r:int) =
    {cd,cm,cj:nat |
        20 * n <= cd;
        16 * r <= cm;
        12 * r <= cj;
        cd <= SZ_MAX;
        cm <= SZ_MAX;
        cj <= SZ_MAX
    } SearchResult(n, r) of (SearchStamp, Buf, BufN(cm), BufN(cj), BufN(cd), int(n), int(r))

vtypedef SearchResult = [n,r:nat] SearchResultOf(n, r)

(* Typed transfer through the pool (ui_workspace/workers/worker_jobs.dats). *)
fn search_result_park(chunk: int, result: SearchResult):<> void = "mac#anth_k_park_box"
fn search_result_unpark(chunk: int):<> SearchResult = "mac#anth_k_unpark_box"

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
):<1> Option_vt(LiteralPattern)

(* A job runs file by file and reads nothing itself: each file's source stamp is asked
   (NeedSourceStamp), the worker's cache answers it or the source is asked (NeedSourceFile),
   and the file is matched. The worker shell (ui_workspace/workers) fulfils the requests under
   its thread's capability. The index of SearchRun(r) is the files left. *)
datavtype SearchRun(int) =
    | {n,c,cd,i:nat | 12 * n <= c; 20 * n <= cd; i <= n; c <= SZ_MAX; cd <= SZ_MAX} SearchRunOf(n
          - i) of (
          SearchStamp,
          Buf,
          Buf,
          Buf,
          BufN(c),
          int(n),
          int(i),
          Buf,
          Buf,
          Buf,
          BufN(cd),
          int
      )

datavtype SearchNext(int) =
    | {r:nat} SearchNextDone(r) of (SearchResult)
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
   matches; truncated: some file was cut short; done: search finished. *)
typedef SearchMerged = @{
    files = int,
    matched = int,
    truncated = bool,
    done = bool
}

fun search_parallel_available():<1> bool
fun search_parallel_begin(files: !IxFiles):<1> void

(* One step merges the chunks that arrived, in catalog order. A file a worker could not
   search (it had no pattern) is searched here, from its source: the merge then stops with
   the request for it (SearchStepRead) and resumes from the answer (search_parallel_resume). *)
datavtype SearchMergeCursor =
    {n,r,i:nat | i < n} SearchMergeCursorOf of (SearchResultOf(n, r), int(i), int, SearchMerged)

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
fun search_merge_cursor_free(cursor: SearchMergeCursor):<1> void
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
