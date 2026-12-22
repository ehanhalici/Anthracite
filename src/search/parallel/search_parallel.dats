#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
#include "foundation/arith_strict.hats"
#include "foundation/quotient.hats"
#include "foundation/saturating.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "search/ix_store.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_results.sats"
staload "search/results/search_file_cache.sats"
staload "search/parallel/search_parallel.sats"
staload "core_runtime/workers.sats"
staload "ui_workspace/workers/worker_jobs.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/common/ui_common.sats"

(* The rows of a file record the worker did not search (no pattern). *)
macdef SEARCH_NOT_SEARCHED = arith_neg(1)
macdef SEARCH_JOBS_PER_WORKER = 2
macdef SEARCH_CHUNKS_PER_WORKER = 2
macdef SEARCH_RESULTS_PER_STEP = 256
macdef SEARCH_INITIAL_BYTES = 256

(* A count from the worker runtime (workers, chunks) is never negative; the test
   is the proof, and the logged fallback 0 (no work) is never reached by a
   runtime that counts. *)
fn runtime_count(what: string, value: int):<1> [n:nat] int(n) = let
    val v = int_of_llint(llint_of_any_int(value))
in
    if v >= 0 then
        v
    else let
        val () = println!(
            "event=search_parallel status=rejected reason=negative_count what=",
            what,
            " value=",
            v
        )
    in
        0
    end
end

fn append_whole(dst: &Buf >> _, src: !Buf):<1> void = let
    val () = buf_index_borrow(src)
    val () = buf_append_whole(dst, src)
in
    buf_unindex_borrow(src)
end

(* ---- worker side ---- *)
implement search_job_pattern_need(key, job) = let
    val+ SearchJob(stamp, query, map, paths, records, count) = job
in
    if buffer_equal_from(key, query, 0) then
        PatternKeep()
    else
        PatternNew(literal_pattern_need(query, buffer_c_string(map)))
end

implement search_job_pattern(slot, key, job, map) = let
    val+ SearchJob(stamp, query, map_path, paths, records, count) = job
in
    case+ map of
    | ~MapKeep() => slot
    | ~MapNew(answer) => let
            val () = literal_pattern_release(slot)
            val () = buf_clear(key)
            val () = append_whole(key, query)
        in
            case+ answer of
            | ~None_vt() => None_vt()
            | ~Some_vt(a) => literal_pattern_from(query, a)
        end
end

fn min_nat{a,b:nat}(a: int(a), b: int(b)):<> [c:nat | c <= a; c <= b] int(c) =
    if a < b then a else b

macdef SEARCH_STORE_ROWS = 33554432

(* The rows a file may add to a store of r: the panel's limit, less when the store is nearly full
   (the file is then cut short). *)
fn file_room{r:nat | r <= STORE_ROWS}(
    rows: int(r)
):<> [p:nat | p <= RESULT_ROWS; r + p <= STORE_ROWS] int(p) =
    min_nat(SEARCH_RESULT_LIMIT, SEARCH_STORE_ROWS - rows)

(* The file searched as if it were the first one: its rows go behind the rows already held. *)
fn search_source{r:nat}(
    pattern: !LiteralPattern,
    source: !Buf,
    path: !Buf,
    file: Nat,
    text: &Buf >> _,
    store: SearchStoreOf(r)
):<1> @(SearchDone, SearchStore) = let
    val first = search_store_count(store)
    val @(k, after, result) =
        search_store_matches(source, path, pattern, file_room(first), text, store)
in
    @(
        @{
            file = file,
            first = first,
            rows = k,
            matches = result.matches,
            truncated = result.truncated
        },
        after
    )
end

(* A file recorded without rows: not searched (~1), or searched without a source to read (0). *)
fn done_without{r:nat}(
    file: Nat,
    store: !SearchStoreOf(r),
    rows: [x:int | ~1 <= x; x <= 0] int(x),
    truncated: bool
):<> SearchDone =
    @{
        file = file,
        first = search_store_count(store),
        rows = rows,
        matches = 0,
        truncated = truncated
    }

fn job_path{l:addr}{n,i:nat | i < n}(
    paths: !Buf,
    records: !arrayptr(SearchJobFile, l, n),
    i: int(i)
):<1> Buf = let
    val at = arrayptr_get_at_gint<SearchJobFile>(records, i)
    var path = buf_make(max(1, at.path_length))
    val () = buffer_append_sized(path, paths, at.path_offset, at.path_length)
in
    path
end

fn job_file{l:addr}{n,i:nat | i < n}(
    records: !arrayptr(SearchJobFile, l, n),
    i: int(i)
):<!wrt> Nat = let
    val at = arrayptr_get_at_gint<SearchJobFile>(records, i)
in
    at.file
end

implement search_job_start(job) = let
    val+ ~SearchJob(stamp, query, map, paths, records, count) = job
    val done = mem_array_make_elt<SearchDone>(
        i2sz(count),
        @{file = 0, first = 0, rows = SEARCH_NOT_SEARCHED, matches = 0, truncated = false}
    )
in
    SearchRunOf(
        stamp,
        query,
        map,
        paths,
        records,
        count,
        0,
        buf_make(SEARCH_INITIAL_BYTES),
        search_store_make(),
        done
    )
end

fn run_sealed{r:nat}(run: SearchRun(r)):<1> SearchResult = let
    val+ ~SearchRunOf(stamp, query, map, paths, records, count, i, text, store, done) = run
    val () = buf_free(query)
    val () = buf_free(map)
    val () = buf_free(paths)
    val () = mem_array_free<SearchJobFile>(records, i2sz(count))
in
    SearchResult(stamp, text, store, done, count)
end

(* Without a pattern the files left are recorded as not searched. *)
fun run_unsearched{r:nat} .<r>. (run: SearchRun(r)):<1> SearchResult = let
    val+ ~SearchRunOf(stamp, query, map, paths, records, count, i, text, store, done) = run
in
    if i < count then let
        val row = done_without(job_file(records, i), store, SEARCH_NOT_SEARCHED, false)
        val () = arrayptr_set_at_gint<SearchDone>(done, i, row)
    in
        run_unsearched(SearchRunOf(
            stamp,
            query,
            map,
            paths,
            records,
            count,
            i + 1,
            text,
            store,
            done
        ))
    end else
        run_sealed(SearchRunOf(stamp, query, map, paths, records, count, i, text, store, done))
end

implement search_job_next(slot, run) =
    case+ slot of
    | None_vt() => SearchNextDone(run_unsearched(run))
    | Some_vt(pattern) => let
            val+ @SearchRunOf(stamp, query, map, paths, records, count, i, text, store, done) = run
        in
            if i < count then let
                val need = search_source_stamp_need(job_path(paths, records, i))
                prval () = fold@(run)
            in
                SearchNextFile(need, run)
            end else let
                prval () = fold@(run)
            in
                SearchNextDone(run_sealed(run))
            end
        end

(* The file at i, matched from source: its rows appended and recorded, the run moves on. *)
fn run_matched{b:bool}{r:pos}(
    slot: !option_vt(LiteralPattern, b),
    run: SearchRun(r),
    path: !Buf,
    source: Option_vt(Buf)
):<1> SearchRun(r - 1) = let
    val+ ~SearchRunOf(stamp, query, map, paths, records, count, i, text, store, done) = run
    var t: Buf = text
    val file = job_file(records, i)
    val @(row, after) = (
        case+ source of
        | ~None_vt() => @(done_without(file, store, 0, true), store)
        | ~Some_vt(src) => let
                val found = (
                    case+ slot of
                    | None_vt() => @(done_without(file, store, SEARCH_NOT_SEARCHED, false), store)
                    | Some_vt(pattern) => search_source(pattern, src, path, file, t, store)
                ): @(SearchDone, SearchStore)
                val () = buf_free(src)
            in
                found
            end
    ): @(SearchDone, SearchStore)
    val () = arrayptr_set_at_gint<SearchDone>(done, i, row)
in
    SearchRunOf(stamp, query, map, paths, records, count, i + 1, t, after, done)
end

implement search_job_stamped(slot, cache, run, a) = let
    val @(stamp, path) = answer_source_stamp_at(a)
in
    case+ search_file_cache_lookup(
        cache,
        buffer_c_string(path),
        stamp,
        LITERAL_SOURCE_LIMIT_BYTES
    ) of
    | ~CacheHit(data) => let
            val next = run_matched(slot, run, path, Some_vt(data))
            val () = buf_free(path)
        in
            SearchFileDone(next)
        end
    | ~CacheSkip() => let
            val next = run_matched(slot, run, path, None_vt())
            val () = buf_free(path)
        in
            SearchFileDone(next)
        end
    | ~CacheMiss() => SearchFileRead(search_source_read_need(path, stamp), stamp, run)
end

implement search_job_read(slot, cache, run, stamp, a) = let
    val @(r, path) = answer_source_file_at(a)
    val source = (
        case+ r of
        | ~FileBytes(data) => let
                val () = search_file_cache_keep(cache, buffer_c_string(path), stamp, data)
            in
                Some_vt(data)
            end
        | ~FileMissing() => None_vt()
        | ~FileRejected(e) => None_vt()
    ): Option_vt(Buf)
    val next = run_matched(slot, run, path, source)
    val () = buf_free(path)
in
    next
end

(* ---- main side: planning ---- *)
(* A catalog size is a byte count; an unknown one (the stat failed) is logged and
   counts as no bytes for the plan. *)
fn file_bytes{n,i:nat | i < n}(files: !IxFilesOf(n), i: int(i)):<1> Nat =
    case+ ix_file_size(files, i) of
    | ~SizeKnown(bytes) => bytes
    | ~SizeUnknown() => let
            val () = println!(
                "event=search_parallel status=rejected reason=negative_file_size file=",
                i,
                " value=-1"
            )
        in
            0
        end

(* clamp: a sum of file sizes past the int range stays at its end; only the spread of the
   chunks is computed from it. *)
fn bytes_sum(a: Nat, b: Nat):<> Nat = if a <= 2147483647 - b then a + b else 2147483647

(* left files remain from i on, i + left <= n: every id is a catalog record. *)
fun total_bytes{n,k,i:nat | i + k <= n; n <= SZ_MAX} .<k>. (
    left: int(k),
    files: !IxFilesOf(n),
    i: int(i),
    sum: Nat
):<1> Nat =
    if left = 0 then
        sum
    else
        total_bytes(left - 1, files, i + 1, bytes_sum(sum, file_bytes(files, i)))

(* Chunks never split a file; a file bigger than the target is its own chunk. *)
fun plan{n,k,i:nat | i + k <= n; n <= SZ_MAX} .<k>. (
    left: int(k),
    files: !IxFilesOf(n),
    i: int(i),
    used: Nat,
    target: Nat
):<1> void =
    if left = 0 then
        ()
    else let
        val size = file_bytes(files, i)
        val fresh = (i = 0) orelse (used > 0 andalso bytes_sum(used, size) > target)
        val () = if fresh then search_plan_push(i) else ()
        val before = (if fresh then 0 else used): Nat
    in
        plan(left - 1, files, i + 1, bytes_sum(before, size), target)
    end

implement search_parallel_available() = search_parallel_enabled()

(* The chunks the active workers are given in all. *)
fn chunks_wanted(workers: Nat):<> Nat =
    (* clamp: twice a count past half of the int range stays at its end *)
    if workers <= 1073741823 then SEARCH_CHUNKS_PER_WORKER * workers else 2147483647

(* The bytes of one chunk when the total is spread over the wanted chunks (a count below one
   is one chunk). *)
fn chunk_spread(total: Nat, wanted: Nat):<> Nat =
    if wanted < 1 then
        total
    else
        quotient(total, wanted)

fn begin_in{n:nat}(files: !IxFilesOf(n)):<1> void = let
    val count = ix_file_count(files)
    (* the new generation: chunk_job reads it again with search_generation() *)
    val _ = search_begin(count)
    val total = total_bytes(count, files, 0, 0)
    val spread =
        chunk_spread(total, chunks_wanted(runtime_count("active_workers", workers_active())))
    val chunk = workers_chunk_bytes()
    val target = (
        if spread < 1 then
            1
        else if spread < chunk then
            spread
        else
            chunk
    ): Nat
    val () = plan(count, files, 0, 0, target)
in
    search_plan_close(count)
end

implement search_parallel_begin(files) = begin_in(files)

(* ---- main side: dispatch ---- *)
(* Job record j of the chunk starting at catalog record first: first + j is a
   catalog record (f + j < nf). *)
fn add_file{l:addr}{nf,n,f,j:nat | f + j < nf; nf <= SZ_MAX; j < n}(
    files: !IxFilesOf(nf),
    paths: !Buf,
    first: int(f),
    j: int(j),
    records: !arrayptr(SearchJobFile, l, n),
    text: &Buf >> _
):<1> void = let
    val fid = first + j
    val at = ix_file_row(files, fid)
    val () = arrayptr_set_at_gint<SearchJobFile>(
        records,
        j,
        @{file = fid, path_offset = buf_len(text), path_length = at.path_length}
    )
in
    buffer_append_sized(text, paths, at.path_offset, at.path_length)
end

fun add_files{l:addr}{nf,n,f,k,j:nat | f + j + k <= nf; nf <= SZ_MAX; j + k <= n} .<k>. (
    left: int(k),
    files: !IxFilesOf(nf),
    paths: !Buf,
    first: int(f),
    j: int(j),
    records: !arrayptr(SearchJobFile, l, n),
    text: &Buf >> _
):<1> void =
    if left = 0 then
        ()
    else let
        val () = add_file(files, paths, first, j, records, text)
    in
        add_files(left - 1, files, paths, first, j + 1, records, text)
    end

fn copy_of(b: !Buf):<1> Buf = let
    var c = buf_make(max(1, buf_len(b)))
    val () = append_whole(c, b)
in
    c
end

(* The chunk is the catalog range [first, last) the plan recorded; a range the
   catalog does not hold is None (the plan is broken), never a partial job. *)
fn chunk_job{nf:nat}(
    files: !IxFilesOf(nf),
    paths: !Buf,
    query: !Buf,
    map: !Buf,
    chunk: Nat
):<1> Option_vt(SearchJob) = let
    val first = int_of_llint(llint_of_any_int(search_first(chunk)))
    val last = int_of_llint(llint_of_any_int(search_first(saturating_sum(chunk, 1))))
    val count = ix_file_count(files)
in
    if first < 0 then
        None_vt()
    else if last < first then
        None_vt()
    else if last > count then
        None_vt()
    else let
        val n = last - first
        val records = mem_array_make_elt<SearchJobFile>(
            i2sz(n),
            @{file = 0, path_offset = 0, path_length = 0}
        )
        var text = buf_make(SEARCH_INITIAL_BYTES)
        val () = add_files(n, files, paths, first, 0, records, text)
        val stamp: SearchStamp = @{generation = search_generation(), chunk = chunk}
    in
        Some_vt(SearchJob(stamp, copy_of(query), copy_of(map), text, records, n))
    end
end

(* Chunk c goes to worker c mod count when that worker can take it, so the
   same files meet the same worker's file cache on every search; otherwise any
   available worker (idle workers steal queued chunks anyway). *)
fn home_worker{n:nat | n <= 32}(chunk: Nat, count: int(n)):<> [h:nat | h < 32] int(h) =
    if count > 0 then arith_nmod(chunk, count) else 0

fn sticky_worker(chunk: Nat):<1> [w:int | ~1 <= w; w < 32] int(w) = let
    val count = workers_count()
    val home = home_worker(chunk, count)
in
    if igt(count, 0)
        andalso workers_has_room(home)
        andalso ilt(workers_queued(home), SEARCH_JOBS_PER_WORKER)
    then
        home
    else
        workers_pick(SEARCH_JOBS_PER_WORKER)
end

(* As many jobs are already running as the settings allow the search: the next one waits. *)
fn at_limit():<1> bool = let
    val limit = search_worker_limit()
in
    igt(limit, 0) andalso ige(search_inflight(), limit)
end

(* Up to SEARCH_JOBS_PER_WORKER jobs a worker: the left jobs of this round of workers jobs,
   then rounds more rounds. false when a planned chunk range is not a catalog range: the
   run is cut short. *)
fun dispatch{m,n,w,nf:nat} .<m,n>. (
    rounds: int(m),
    left: int(n),
    workers: int(w),
    files: !IxFilesOf(nf),
    paths: !Buf,
    query: !Buf,
    map: !Buf
):<1> bool =
    if left = 0 then (
        if rounds = 0 then
            true
        else
            dispatch(rounds - 1, workers, workers, files, paths, query, map)
    ) else if ige(search_dispatched(), search_chunks()) then
        true
    else if at_limit() then
        true
    else let
        val chunk = runtime_count("dispatched", search_dispatched())
        val worker = sticky_worker(chunk)
    in
        if worker < 0 then
            true
        else
            case+ chunk_job(files, paths, query, map, chunk) of
            | ~None_vt() => false
            | ~Some_vt(job) => let
                    val () = search_job_submit(worker, job)
                    val () = search_sent()
                    val () = search_set_dispatched(saturating_sum(chunk, 1))
                in
                    dispatch(rounds, left - 1, workers, files, paths, query, map)
                end
    end

(* ---- main side: collect ---- *)
fn result_dispose(result: SearchResult):<1> void = let
    val+ ~SearchResult(stamp, text, store, done, count) = result
    val () = buf_free(text)
    val () = search_store_free(store)
in
    mem_array_free<SearchDone>(done, i2sz(count))
end

fn result_stamp(result: !SearchResult):<> SearchStamp = let
    val+ SearchResult(stamp, text, store, done, count) = result
in
    stamp
end

fn keep(result: SearchResult):<1> void = let
    val stamp = result_stamp(result)
in
    if search_active()
        andalso ieq(stamp.generation, search_generation())
        andalso not(search_has_parked(stamp.chunk))
    then
        search_result_park(stamp.chunk, result)
    else
        result_dispose(result)
end

fun collect_worker{n,w:nat} .<n>. (left: int(n), worker: int(w)):<1> void =
    if left = 0 then
        ()
    else if not(workers_has_result(worker, WORKER_JOB_SEARCH)) then
        ()
    else let
        val result = search_result_take(worker)
        val () = search_got()
        val () = keep(result)
    in
        collect_worker(left - 1, worker)
    end

(* Worker count - left next, in order: left workers remain. *)
fun collect{n,k:nat | k <= n} .<k>. (count: int(n), left: int(k)):<1> void =
    if left = 0 then
        ()
    else let
        val () = collect_worker(SEARCH_RESULTS_PER_STEP, count - left)
    in
        collect(count, left - 1)
    end

(* ---- main side: merge (same limits as the sequential search) ---- *)
(* The bytes from start to the end of a row's text (at + length). A span that is no natural number
   within an int is no span of any buffer (a row lies inside the text it was cut from), so it
   copies nothing (clamp: 0). *)
fn span_length(start: Sz, at: Sz, length: Sz):<> natLte(I32_MAX) =
    if at < start then (
        if length <= start - at then
            0
        else
            length - (start - at)
    ) else if length <= 2147483647 - (at - start) then
        at - start + length
    else
        0

(* The rows [f, f+c) of the r rows the worker sealed, c >= 1: taking min(c, room) of them,
   room = LIMIT - rows >= 2, reproduces the sequential output. *)
fn take_checked{r,f,c,u:nat | f + c <= r; r <= STORE_ROWS; c >= 1; u + 1 < RESULT_ROWS}(
    text: !Buf,
    store: !SearchStoreOf(r),
    first: int(f),
    count: int(c),
    used: int(u),
    done: SearchDone,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjumps: &Buf >> _,
    rows: &SearchRows >> _
):<1> SearchAppendResult = let
    val room = SEARCH_RESULT_LIMIT - used
    val k = (if count < room then count else room): [k:pos | k <= c; u + k <= RESULT_ROWS] int(k)
    val head = search_store_row(store, first)
    val last = search_store_row(store, first + (k - 1))
    val start = head.text_offset
    val shift = buf_len(hits) - start
    val () = buffer_append_sized(
        hits,
        text,
        start,
        span_length(start, last.text_offset, last.text_length)
    )
    val () = search_rows_publish(store, first, k, done.file, shift, hmeta, hjumps, used)
    val taken = k - 1
    val () = rows := used + k
in
    @{matches = taken, truncated = ilt(taken, done.matches) orelse done.truncated}
end

(* The record's row range is validated against the sealed rows once; a range the store does
   not hold is a rejected record: the file counts as cut short. *)
fn take_rows{r:nat}(
    text: !Buf,
    store: !SearchStoreOf(r),
    done: SearchDone,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjumps: &Buf >> _,
    rows: &SearchRows >> _
):<1> SearchAppendResult = let
    val held = search_store_count(store)
    val first = done.first
    val count = done.rows
    val used = rows
in
    if count <= 0 then
        @{matches = done.matches, truncated = done.truncated}
    else if used >= SEARCH_RESULT_LIMIT - 1 then
        @{matches = 0, truncated = true}
    else if first > held - count then
        @{matches = 0, truncated = true}
    else
        take_checked(text, store, first, count, used, done, hits, hmeta, hjumps, rows)
end

(* The path of catalog record file, or None when the catalog holds no such record. *)
fn catalog_path{n:nat}{f:int}(files: !IxFilesOf(n), paths: !Buf, file: int(f)):<1> Option_vt(Buf) =
    case+ ix_file_ix(files, file) of
    | ~Some_vt(i) => let
            val at = ix_file_row(files, i)
            var path = buf_make(max(1, at.path_length))
            val () = buffer_append_sized(path, paths, at.path_offset, at.path_length)
        in
            Some_vt(path)
        end
    | ~None_vt() => None_vt()

fn record_at{n,r,i:nat | i < n}(result: !SearchResultOf(n, r), i: int(i)):<!wrt> SearchDone = let
    val+ SearchResult(stamp, text, store, done, count) = result
in
    arrayptr_get_at_gint<SearchDone>(done, i)
end

(* A file open in a tab is searched in its text; a file the worker searched takes its rows. *)
fn merge_path{tn,n,r:nat}(
    result: !SearchResultOf(n, r),
    record: SearchDone,
    path: !Buf,
    tabs: !TabList(tn),
    pattern: !LiteralPattern,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _
):<1> SearchAppendResult =
    case+ search_tab_text(path, tabs) of
    | ~Some_vt(opened) => let
            val out =
                search_append_matches(opened, path, pattern, record.file, hits, meta, jumps, rows)
            val () = buf_free(opened)
        in
            out
        end
    | ~None_vt() => let
            val+ SearchResult(stamp, text, store, done, count) = result
        in
            take_rows(text, store, record, hits, meta, jumps, rows)
        end

(* clamp: a count at the end of the int range stays there. *)
fn count_up(n: Nat):<> Nat = if n < 2147483647 then n + 1 else n

fn merged_add(acc: SearchMerged, out: SearchAppendResult):<1> SearchMerged =
    @{
        files = count_up(acc.files),
        matched =
            if out.matches > 0 then
                count_up(acc.matched)
            else
                acc.matched,
        truncated = acc.truncated orelse out.truncated,
        done = acc.done
    }

fn result_count{n,r:nat}(result: !SearchResultOf(n, r)):<1> [32 * n <= SZ_MAX] int(n) = let
    val+ SearchResult(stamp, text, store, done, count) = result
in
    count
end

(* Merging the records of one result from i: done (the result is kept to be disposed), or
   stopped at a file the worker did not search (its source is asked). *)
datavtype FilesMerged =
    | FilesDone of (SearchMerged)
    | FilesAsk of (Need(nk_srcfile), SearchMergeCursor)

fun merge_files{nf,tn,n,r,k,i:nat | i + k <= n; 32 * n <= SZ_MAX} .<k>. (
    left: int(k),
    result: SearchResultOf(n, r),
    i: int(i),
    files: !IxFilesOf(nf),
    paths: !Buf,
    tabs: !TabList(tn),
    pattern: !LiteralPattern,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _,
    acc: SearchMerged
):<1> FilesMerged =
    if left = 0 then let
        val () = result_dispose(result)
    in
        FilesDone(acc)
    end else if ige(rows, SEARCH_RESULT_LIMIT) then let
        val () = result_dispose(result)
    in
        FilesDone(acc)
    end else let
        val record = record_at(result, i)
        val file = record.file
    in
        case+ catalog_path(files, paths, file) of
        (* A record naming a file the catalog does not hold is a file that was not searched. *)
        | ~None_vt() => merge_files(
                left - 1,
                result,
                i + 1,
                files,
                paths,
                tabs,
                pattern,
                hits,
                meta,
                jumps,
                rows,
                merged_add(acc, @{matches = 0, truncated = true})
            )
        | ~Some_vt(path) =>
            if record.rows < 0 then (
                case+ search_tab_text(path, tabs) of
                | ~Some_vt(opened) => let
                        val out = search_append_matches(
                            opened,
                            path,
                            pattern,
                            file,
                            hits,
                            meta,
                            jumps,
                            rows
                        )
                        val () = buf_free(opened)
                        val () = buf_free(path)
                    in
                        merge_files(
                            left - 1,
                            result,
                            i + 1,
                            files,
                            paths,
                            tabs,
                            pattern,
                            hits,
                            meta,
                            jumps,
                            rows,
                            merged_add(acc, out)
                        )
                    end
                | ~None_vt() =>
                    FilesAsk(search_source_need(path), SearchMergeCursorOf(result, i, file, acc))
            ) else let
                val out = merge_path(result, record, path, tabs, pattern, hits, meta, jumps, rows)
                val () = buf_free(path)
            in
                merge_files(
                    left - 1,
                    result,
                    i + 1,
                    files,
                    paths,
                    tabs,
                    pattern,
                    hits,
                    meta,
                    jumps,
                    rows,
                    merged_add(acc, out)
                )
            end
    end

fun merge_chunks{nf,tn,n:nat} .<n>. (
    left: int(n),
    files: !IxFilesOf(nf),
    paths: !Buf,
    tabs: !TabList(tn),
    pattern: !LiteralPattern,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _,
    acc: SearchMerged
):<1> FilesMerged =
    if left = 0 then
        FilesDone(acc)
    else if ige(rows, SEARCH_RESULT_LIMIT) then
        FilesDone(acc)
    else if ige(search_merged(), search_chunks()) then
        FilesDone(acc)
    else if not(search_has_parked(search_merged())) then
        FilesDone(acc)
    else let
        val chunk = search_merged()
        val result = search_result_unpark(chunk)
        val () = search_set_merged(saturating_sum(chunk, 1))
    in
        case+ merge_files(
            result_count(result),
            result,
            0,
            files,
            paths,
            tabs,
            pattern,
            hits,
            meta,
            jumps,
            rows,
            acc
        ) of
        | ~FilesDone(next) =>
            merge_chunks(left - 1, files, paths, tabs, pattern, hits, meta, jumps, rows, next)
        | ~FilesAsk(need, cursor) => FilesAsk(need, cursor)
    end

(* Chunk count - left next, in order: left chunks remain. *)
fun drop_parked{n,k:nat | k <= n} .<k>. (count: int(n), left: int(k)):<1> void =
    if left = 0 then
        ()
    else let
        val chunk = count - left
        val () =
            if search_has_parked(chunk) then
                result_dispose(search_result_unpark(chunk))
            else
                ()
    in
        drop_parked(count, left - 1)
    end

implement search_parallel_cancel() = let
    val chunks = runtime_count("chunks", search_chunks())
    val () = drop_parked(chunks, chunks)
in
    search_finish()
end

(* The end of a step: a finished run is cancelled (a broken chunk plan ends it as cut short). *)
fn step_end(merged: SearchMerged, rows: SearchRows, planned: bool):<1> SearchMerged = let
    val finished =
        ige(search_merged(), search_chunks())
            orelse ige(rows, SEARCH_RESULT_LIMIT)
            orelse not(planned)
    val () = if finished then search_parallel_cancel() else ()
in
    @{
        files = merged.files,
        matched = merged.matched,
        truncated = merged.truncated orelse not(planned),
        done = finished
    }
end

fn step_merged(m: FilesMerged, rows: SearchRows, planned: bool):<1> SearchStep =
    case+ m of
    | ~FilesDone(merged) => SearchStepDone(step_end(merged, rows, planned))
    | ~FilesAsk(need, cursor) => SearchStepRead(need, cursor, planned)

fn step_in{n,tn:nat}(
    files: !IxFilesOf(n),
    paths: !Buf,
    query: !Buf,
    map: !Buf,
    tabs: !TabList(tn),
    pattern: !LiteralPattern,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _
):<1> SearchStep = let
    val workers = runtime_count("workers", workers_count())
    val () = collect(workers, workers)
    val planned = dispatch(SEARCH_JOBS_PER_WORKER - 1, workers, workers, files, paths, query, map)
    val start: SearchMerged = @{files = 0, matched = 0, truncated = false, done = false}
    val merged = merge_chunks(
        runtime_count("chunks", search_chunks()),
        files,
        paths,
        tabs,
        pattern,
        hits,
        meta,
        jumps,
        rows,
        start
    )
in
    step_merged(merged, rows, planned)
end

implement search_parallel_step(files, paths, query, map, tabs, pattern, hits, meta, jumps, rows) =
    step_in(files, paths, query, map, tabs, pattern, hits, meta, jumps, rows)

implement search_merge_cursor_free(cursor) = let
    val+ ~SearchMergeCursorOf(result, i, file, acc) = cursor
in
    result_dispose(result)
end

(* The file the merge stopped at, searched from the source the shell read; the merge goes on
   with the rest of its result and the chunks after it. A resumed merge is a planned run. *)
implement search_parallel_resume(
    cursor,
    a,
    planned,
    files,
    paths,
    tabs,
    pattern,
    hits,
    meta,
    jumps,
    rows
) = let
    val+ ~SearchMergeCursorOf(result, i, file, acc) = cursor
    val @(r, path) = answer_source_file_at(a)
    val out = search_append_read(path, pattern, file, hits, meta, jumps, rows, r)
    val () = buf_free(path)
    val count = result_count(result)
    val left = count - (i + 1)
    val m = merge_files(
        left,
        result,
        i + 1,
        files,
        paths,
        tabs,
        pattern,
        hits,
        meta,
        jumps,
        rows,
        merged_add(acc, out)
    )
in
    case+ m of
    | ~FilesDone(merged) => step_merged(
            merge_chunks(
                runtime_count("chunks", search_chunks()),
                files,
                paths,
                tabs,
                pattern,
                hits,
                meta,
                jumps,
                rows,
                merged
            ),
            rows,
            planned
        )
    | ~FilesAsk(need, cursor2) => SearchStepRead(need, cursor2, planned)
end

implement search_parallel_settle() = let
    val workers = runtime_count("workers", workers_count())
in
    collect(workers, workers)
end
