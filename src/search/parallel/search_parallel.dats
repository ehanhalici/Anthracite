#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
#include "foundation/arith_strict.hats"
#include "foundation/quotient.hats"
staload "mem.sats"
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

fun iand(a: int, n: int): int = anth_iand(a, n)

#include "search/private/ix_words/ix_push32.hats"

(* Job file record. *)
macdef SEARCH_JOB_FILE_WORDS = 3
macdef SEARCH_JOB_FILE = 0
macdef SEARCH_JOB_PATH = 1
macdef SEARCH_JOB_PATH_LENGTH = 2
(* Result file record; rows ~1 = not searched (no pattern on the worker). *)
macdef SEARCH_DONE_WORDS = 5
macdef SEARCH_DONE_FILE = 0
macdef SEARCH_DONE_FIRST = 1
macdef SEARCH_DONE_ROWS = 2
macdef SEARCH_DONE_MATCHES = 3
macdef SEARCH_DONE_TRUNCATED = 4
macdef SEARCH_NOT_SEARCHED = ~1
macdef SEARCH_JOBS_PER_WORKER = 2
macdef SEARCH_CHUNKS_PER_WORKER = 2LL
macdef SEARCH_RESULTS_PER_STEP = 256
macdef SEARCH_INITIAL_BYTES = 256

(* A table of at least k bytes; the owner states the capacity c >= k, a size. *)
fun table_alloc{k:nat | k <= SZ_MAX}(bytes: int(k)): [c:nat | k <= c; c <= SZ_MAX] BufN(c) =
    if bytes > 0 then
        bufn_make(bytes)
    else
        bufn_make(1)

fun word_append(b: &Buf >> _, value: int): void = ix_push32(b, value)

(* An llint kept within the int range (clamp: a sum or difference of two ints, taken in 64 bits,
   is no int past I32_MIN / I32_MAX, where the plain operation would wrap). *)
fun int_within{t:int}(total: llint(t)): I32 = let
    val lowest = llint_sub(0LL, 2147483648LL)
in
    if total < lowest then
        int_of_llint(lowest)
    else if total > 2147483647LL then
        2147483647
    else
        int_of_llint(total)
end

(* The sum of two ints, taken in 64 bits and kept at the ends of the int range: the counters,
   offsets and byte counts it adds grow by a row or a file and never reach them. *)
fun saturating_sum(a: int, b: int): I32 =
    int_within(llint_add(llint_of_any_int(a), llint_of_any_int(b)))

(* The difference of two ints, the same way. *)
fun saturating_diff(a: int, b: int): I32 =
    int_within(llint_sub(llint_of_any_int(a), llint_of_any_int(b)))

fun row_rejected(what: string, row: int): void =
    println!(
        "event=search_parallel status=rejected reason=negative_row table=",
        what,
        " value=",
        row
    )

(* A count from the worker runtime (workers, chunks) is never negative; the test
   is the proof, and the logged fallback 0 (no work) is never reached by a
   runtime that counts. *)
fun runtime_count(what: string, value: int): [n:nat] int(n) = let
    val v = airlock_int(value)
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

(* Field f of row r in a table of SEARCH_RESULT_WORDS-word rows: the table grows to hold
   the row (bufn_reserve proves it in the type), then the write is proven. *)
fun meta_put{r,f:nat | f < 4; 16 * r + 16 <= SZ_MAX}(
    b: &Buf >> _,
    row: int(r),
    field: int(f),
    value: int
): void = let
    val () = buf_index_var(b)
    val () = bufn_reserve(b, WORD32_BYTES * (4 * (row + 1)))
    val () = bufn_set32(b, 4 * row + field, value)
in
    buf_unindex_var(b)
end

(* Row r of a meta table written whole; the table then ends after it. *)
fun meta_row_put{r:nat | 16 * r + 16 <= SZ_MAX}(
    b: &Buf >> _,
    row: int(r),
    match: int,
    text: int,
    length: int,
    match_length: int
): void = let
    val () = buf_index_var(b)
    val () = bufn_reserve(b, WORD32_BYTES * (4 * (row + 1)))
    val () = bufn_set32(b, 4 * row + SEARCH_RESULT_MATCH, match)
    val () = bufn_set32(b, 4 * row + SEARCH_RESULT_TEXT, text)
    val () = bufn_set32(b, 4 * row + SEARCH_RESULT_LENGTH, length)
    val () = bufn_set32(b, 4 * row + SEARCH_RESULT_MATCH_LENGTH, match_length)
    val () = bufn_set_len(b, WORD32_BYTES * (4 * (row + 1)))
in
    buf_unindex_var(b)
end

(* Row r of a jump table (SEARCH_JUMP_WORDS words) written whole; the table then ends after it. *)
fun jump_row_put{r:nat | 12 * r + 12 <= SZ_MAX}(
    b: &Buf >> _,
    row: int(r),
    file: int,
    line: int,
    column: int
): void = let
    val () = buf_index_var(b)
    val () = bufn_reserve(b, WORD32_BYTES * (3 * (row + 1)))
    val () = bufn_set32(b, 3 * row + SEARCH_JUMP_FILE, file)
    val () = bufn_set32(b, 3 * row + SEARCH_JUMP_LINE, line)
    val () = bufn_set32(b, 3 * row + SEARCH_JUMP_COLUMN, column)
    val () = bufn_set_len(b, WORD32_BYTES * (3 * (row + 1)))
in
    buf_unindex_var(b)
end

fun append_whole(dst: &Buf >> _, src: !Buf): void = let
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

(* Job record i of n: words 3*i .. 3*i+2, proven by 12*(i+1) <= c. *)
fun job_get{c,i,f:nat | 12 * i + 12 <= c; c <= SZ_MAX; f < 3}(
    records: !BufN(c),
    i: int(i),
    field: int(f)
): I32 = bufn_get32(records, SEARCH_JOB_FILE_WORDS * i + field)

(* Done record i: words 5*i .. 5*i+4, proven by 20*(i+1) <= cd. *)
fun done_put{cd,i:nat | 20 * i + 20 <= cd; cd <= SZ_MAX}(
    done: !BufN(cd),
    i: int(i),
    file: int,
    first: int,
    rows: int,
    matches: int,
    truncated: int
): void = let
    val () = bufn_set32(done, SEARCH_DONE_WORDS * i + SEARCH_DONE_FILE, file)
    val () = bufn_set32(done, SEARCH_DONE_WORDS * i + SEARCH_DONE_FIRST, first)
    val () = bufn_set32(done, SEARCH_DONE_WORDS * i + SEARCH_DONE_ROWS, rows)
    val () = bufn_set32(done, SEARCH_DONE_WORDS * i + SEARCH_DONE_MATCHES, matches)
in
    bufn_set32(done, SEARCH_DONE_WORDS * i + SEARCH_DONE_TRUNCATED, truncated)
end

(* Appends one file's rows (searched from row 0) after the rows already held.
   The local tables hold their words inside the capacity (c) and the words read
   are n <= len / 4, so every read is proven. *)
fun append_meta{c,n,i:nat | 4 * (i + n) <= c; c <= SZ_MAX} .<n>. (
    left: int(n),
    meta: &Buf >> _,
    own: !BufN(c),
    word: int(i),
    text_base: int
): void =
    if left = 0 then
        ()
    else let
        val value = bufn_get32(own, word)
        val field = word % SEARCH_RESULT_WORDS
        val () = word_append(
            meta,
            if field = SEARCH_RESULT_TEXT then
                saturating_sum(value, text_base)
            else
                value
        )
    in
        append_meta(left - 1, meta, own, word + 1, text_base)
    end

fun append_words{c,n,i:nat | 4 * (i + n) <= c; c <= SZ_MAX} .<n>. (
    left: int(n),
    out: &Buf >> _,
    own: !BufN(c),
    word: int(i)
): void =
    if left = 0 then
        ()
    else let
        val () = word_append(out, bufn_get32(own, word))
    in
        append_words(left - 1, out, own, word + 1)
    end

(* min(4 * r, w): the words of r rows held in a table of w words. 4 * r is formed only for
   r <= w / 4, where it is at most w (past it, 4 * r > w). *)
fun meta_words{r,w:nat | w <= SZ_MAX}(rows: int(r), words: int(w)): [c:nat | c <= w] int(c) =
    if rows <= words / SEARCH_RESULT_WORDS then
        SEARCH_RESULT_WORDS * rows
    else
        words

(* min(3 * r, w), the same for the jump table. *)
fun jump_words{r,w:nat | w <= SZ_MAX}(rows: int(r), words: int(w)): [c:nat | c <= w] int(c) =
    if rows <= words / SEARCH_JUMP_WORDS then
        SEARCH_JUMP_WORDS * rows
    else
        words

fun min_nat{a,b:nat}(a: int(a), b: int(b)): [c:nat | c <= a; c <= b] int(c) = if a < b then a else b

fun min_pos{a,b:pos}(a: int(a), b: int(b)): [c:pos | c <= a; c <= b] int(c) = if a < b then a else b

fun append_local(
    text: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    lt: !Buf,
    lm: &Buf >> _,
    lj: &Buf >> _,
    rows: int
): void = let
    val base = buf_len(text)
    val () = append_whole(text, lt)
    val r = airlock_int(rows)
in
    if r < 0 then
        row_rejected("local", r)
    else let
        val () = buf_index_var(lm)
        val () = append_meta(meta_words(r, bufn_len(lm) / WORD32_BYTES), meta, lm, 0, base)
        val () = buf_unindex_var(lm)
        val () = buf_index_var(lj)
        val () = append_words(jump_words(r, bufn_len(lj) / WORD32_BYTES), jumps, lj, 0)
    in
        buf_unindex_var(lj)
    end
end

fun search_source{cd,i:nat | 20 * i + 20 <= cd; cd <= SZ_MAX}(
    pattern: !LiteralPattern,
    source: !Buf,
    path: !Buf,
    file: int,
    i: int(i),
    text: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    done: !BufN(cd),
    rows: &int >> _
): void = let
    var lt = buf_make(SEARCH_INITIAL_BYTES)
    var lm = buf_make(SEARCH_INITIAL_BYTES)
    var lj = buf_make(SEARCH_INITIAL_BYTES)
    var own: int = 0
    val result = search_append_matches(source, path, pattern, file, lt, lm, lj, own)
    val () = append_local(text, meta, jumps, lt, lm, lj, own)
    val () = done_put(done, i, file, rows, own, result.matches, bool2int0(result.truncated))
    val () = rows := saturating_sum(rows, own)
    val () = buf_free(lt)
    val () = buf_free(lm)
in
    buf_free(lj)
end

fun job_path{c,i:nat | 12 * i + 12 <= c; c <= SZ_MAX}(
    paths: !Buf,
    records: !BufN(c),
    i: int(i)
): Buf = let
    val length = job_get(records, i, SEARCH_JOB_PATH_LENGTH)
    var path = buf_make(max(1, length))
    val () = buffer_append_sized(path, paths, job_get(records, i, SEARCH_JOB_PATH), length)
in
    path
end

(* The worker seals its result: the row count r is the whole rows both tables
   hold (the one place the capacities are measured), so readers below r are proven. *)
fun seal_result{n,cd:nat | 20 * n <= cd; cd <= SZ_MAX}(
    stamp: SearchStamp,
    text: Buf,
    meta: Buf,
    jumps: Buf,
    done: BufN(cd),
    n: int(n)
): [r:nat] SearchResultOf(n, r) = let
    val meta_n = buf_index_open(meta)
    val jumps_n = buf_index_open(jumps)
    val rm = bufn_len(meta_n) / 16
    val rj = bufn_len(jumps_n) / 12
in
    SearchResult(stamp, text, meta_n, jumps_n, done, n, min_nat(rm, rj))
end

implement search_job_start(job) = let
    val+ ~SearchJob(stamp, query, map, paths, records, count) = job
    val done = table_alloc(20 * count)
    val () = bufn_set_len(done, 20 * count)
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
        buf_make(SEARCH_INITIAL_BYTES),
        buf_make(SEARCH_INITIAL_BYTES),
        done,
        0
    )
end

fun run_sealed{r:nat}(run: SearchRun(r)): SearchResult = let
    val+ ~SearchRunOf(stamp, query, map, paths, records, count, i, text, meta, jumps, done, rows) =
        run
    val () = buf_free(query)
    val () = buf_free(map)
    val () = buf_free(paths)
    val () = bufn_free(records)
in
    seal_result(stamp, text, meta, jumps, done, count)
end

(* Without a pattern the files left are recorded as not searched. *)
fun run_unsearched{r:nat} .<r>. (run: SearchRun(r)): SearchResult = let
    val+ ~SearchRunOf(stamp, query, map, paths, records, count, i, text, meta, jumps, done, rows) =
        run
in
    if i < count then let
        val () =
            done_put(done, i, job_get(records, i, SEARCH_JOB_FILE), rows, SEARCH_NOT_SEARCHED, 0, 0)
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
            meta,
            jumps,
            done,
            rows
        ))
    end else
        run_sealed(SearchRunOf(
            stamp,
            query,
            map,
            paths,
            records,
            count,
            i,
            text,
            meta,
            jumps,
            done,
            rows
        ))
end

implement search_job_next(slot, run) =
    case+ slot of
    | None_vt() => SearchNextDone(run_unsearched(run))
    | Some_vt(pattern) => let
            val+ @SearchRunOf(
                stamp,
                query,
                map,
                paths,
                records,
                count,
                i,
                text,
                meta,
                jumps,
                done,
                rows
            ) = run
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
fun run_matched{b:bool}{r:pos}(
    slot: !option_vt(LiteralPattern, b),
    run: SearchRun(r),
    path: !Buf,
    source: Option_vt(Buf)
): SearchRun(r - 1) = let
    val+ ~SearchRunOf(stamp, query, map, paths, records, count, i, text, meta, jumps, done, rows) =
        run
    var t: Buf = text
    var m: Buf = meta
    var j: Buf = jumps
    var rw: int = rows
    val file = job_get(records, i, SEARCH_JOB_FILE)
    val () = (
        case+ source of
        | ~None_vt() => done_put(done, i, file, rw, 0, 0, 1)
        | ~Some_vt(src) => let
                val () = (
                    case+ slot of
                    | None_vt() => done_put(done, i, file, rw, SEARCH_NOT_SEARCHED, 0, 0)
                    | Some_vt(pattern) =>
                        search_source(pattern, src, path, file, i, t, m, j, done, rw)
                )
            in
                buf_free(src)
            end
    ): void
in
    SearchRunOf(stamp, query, map, paths, records, count, i + 1, t, m, j, done, rw)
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
(* A catalog size is a byte count; a negative one (the stat failed) is logged and
   counts as no bytes for the plan. *)
fun file_bytes{n,i:nat | i < n}(files: !IxFilesOf(n), i: int(i)): int = let
    val size = airlock_int(ix_file_get(files, i, IX_F_SIZE))
in
    if size >= 0 then
        size
    else let
        val () = println!(
            "event=search_parallel status=rejected reason=negative_file_size file=",
            i,
            " value=",
            size
        )
    in
        0
    end
end

(* left files remain from i on, i + left <= n: every id is a catalog record. *)
fun total_bytes{n,k,i:nat | i + k <= n; n <= SZ_MAX} .<k>. (
    left: int(k),
    files: !IxFilesOf(n),
    i: int(i),
    sum: I32
): I32 =
    if left = 0 then
        sum
    else
        total_bytes(left - 1, files, i + 1, saturating_sum(sum, file_bytes(files, i)))

(* Chunks never split a file; a file bigger than the target is its own chunk. *)
fun plan{n,k,i:nat | i + k <= n; n <= SZ_MAX} .<k>. (
    left: int(k),
    files: !IxFilesOf(n),
    i: int(i),
    used: int,
    target: int
): void =
    if left = 0 then
        ()
    else let
        val size = file_bytes(files, i)
        val fresh = (i = 0) orelse (igt(used, 0) andalso igt(saturating_sum(used, size), target))
        val () = if fresh then search_plan_push(i) else ()
    in
        plan(left - 1, files, i + 1, saturating_sum(if fresh then 0 else used, size), target)
    end

implement search_parallel_available() = search_parallel_enabled()

(* The chunks the active workers are given in all. *)
fun chunks_wanted(workers: int): I32 =
    int_within(llint_mul(llint_of_any_int(workers), SEARCH_CHUNKS_PER_WORKER))

(* The bytes of one chunk when the total is spread over the wanted chunks (a count below one
   is one chunk); a total below zero is no bytes. *)
fun chunk_spread(total: I32, wanted: I32): I32 =
    if total < 0 then
        0
    else if wanted < 1 then
        total
    else
        quotient(total, wanted)

fun begin_in{n:nat}(files: !IxFilesOf(n)): void = let
    val count = ix_file_count(files)
    (* the new generation: chunk_job reads it again with search_generation() *)
    val _ = search_begin(count)
    val total = total_bytes(count, files, 0, 0)
    val spread = chunk_spread(total, chunks_wanted(workers_active()))
    val target = max(1, min(workers_chunk_bytes(), spread))
    val () = plan(count, files, 0, 0, target)
in
    search_plan_close(count)
end

implement search_parallel_begin(files) = begin_in(files)

(* ---- main side: dispatch ---- *)
(* Job record j of the chunk starting at catalog record first: first + j is a
   catalog record (f + j < nf) and the job record lies inside the capacity. *)
fun add_file{nf,c,f,j:nat | f + j < nf; nf <= SZ_MAX; 12 * j + 12 <= c; c <= SZ_MAX}(
    files: !IxFilesOf(nf),
    paths: !Buf,
    first: int(f),
    j: int(j),
    records: !BufN(c),
    text: &Buf >> _
): void = let
    val fid = first + j
    val offset = ix_file_get(files, fid, IX_F_PATHOFF)
    val length = ix_file_get(files, fid, IX_F_PATHLEN)
    val () = bufn_set32(records, SEARCH_JOB_FILE_WORDS * j + SEARCH_JOB_FILE, fid)
    val () = bufn_set32(records, SEARCH_JOB_FILE_WORDS * j + SEARCH_JOB_PATH, buf_len(text))
    val () = bufn_set32(records, SEARCH_JOB_FILE_WORDS * j + SEARCH_JOB_PATH_LENGTH, length)
in
    buffer_append_sized(text, paths, offset, length)
end

fun add_files
    {nf,c,f,k,j:nat | f + j + k <= nf; nf <= SZ_MAX; 12 * (j + k) <= c; c <= SZ_MAX}
    .<k>.
(
    left: int(k),
    files: !IxFilesOf(nf),
    paths: !Buf,
    first: int(f),
    j: int(j),
    records: !BufN(c),
    text: &Buf >> _
): void =
    if left = 0 then
        ()
    else let
        val () = add_file(files, paths, first, j, records, text)
    in
        add_files(left - 1, files, paths, first, j + 1, records, text)
    end

fun copy_of(b: !Buf): Buf = let
    var c = buf_make(max(1, buf_len(b)))
    val () = append_whole(c, b)
in
    c
end

(* The chunk is the catalog range [first, last) the plan recorded; a range the
   catalog does not hold is None (the plan is broken), never a partial job. *)
fun chunk_job{nf:nat}(
    files: !IxFilesOf(nf),
    paths: !Buf,
    query: !Buf,
    map: !Buf,
    chunk: int
): Option_vt(SearchJob) = let
    val [f:int] first = airlock_int(search_first(chunk))
    val [l:int] last = airlock_int(search_first(saturating_sum(chunk, 1)))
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
        val records = table_alloc(12 * n)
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
fun home_worker{n:nat | n <= 32}(chunk: int, count: int(n)): [h:nat | h < 32] int(h) = let
    val c = runtime_count("dispatched", chunk)
in
    if count > 0 then arith_nmod(c, count) else 0
end

fun sticky_worker(chunk: int): int = let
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
fun at_limit(): bool = let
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
): bool =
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
        val worker = sticky_worker(search_dispatched())
    in
        if ilt(worker, 0) then
            true
        else let
            val chunk = search_dispatched()
        in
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
    end

(* ---- main side: collect ---- *)
fun result_dispose(result: SearchResult): void = let
    val+ ~SearchResult(stamp, text, meta, jumps, done, count, rcount) = result
    val () = buf_free(text)
    val () = bufn_free(meta)
    val () = bufn_free(jumps)
in
    bufn_free(done)
end

fun result_stamp(result: !SearchResult): SearchStamp = let
    val+ SearchResult(stamp, t, m, j, d, c, r) = result
in
    stamp
end

fun keep(result: SearchResult): void = let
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

fun collect_worker{n:nat} .<n>. (left: int(n), worker: int): void =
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
fun collect{n,k:nat | k <= n} .<k>. (count: int(n), left: int(k)): void =
    if left = 0 then
        ()
    else let
        val () = collect_worker(SEARCH_RESULTS_PER_STEP, count - left)
    in
        collect(count, left - 1)
    end

(* ---- main side: merge (same limits as the sequential search) ---- *)
fun done_get{cd,i,f:nat | 20 * i + 20 <= cd; cd <= SZ_MAX; f < 5}(
    done: !BufN(cd),
    i: int(i),
    field: int(f)
): I32 = bufn_get32(done, SEARCH_DONE_WORDS * i + field)

fun meta_get{cm,i,f:nat | 16 * i + 16 <= cm; cm <= SZ_MAX; f < 4}(
    meta: !BufN(cm),
    row: int(i),
    field: int(f)
): I32 = bufn_get32(meta, SEARCH_RESULT_WORDS * row + field)

fun jump_get{cj,i,f:nat | 12 * i + 12 <= cj; cj <= SZ_MAX; f < 3}(
    jumps: !BufN(cj),
    row: int(i),
    field: int(f)
): I32 = bufn_get32(jumps, SEARCH_JUMP_WORDS * row + field)

(* The bytes from start to the end of a row's text (at + length): the three are words of a row,
   so the 64-bit sum and difference cannot overflow. A span that is no natural number within an
   int is no span of any buffer (a row lies inside the text it was cut from), so it copies
   nothing (clamp: 0). *)
fun span_length(start: I32, at: I32, length: I32): I32 = let
    val d = llint_sub(llint_add(llint_of_int(at), llint_of_int(length)), llint_of_int(start))
in
    if d < 0LL then
        0
    else if d > 2147483647LL then
        0
    else
        int_of_llint(d)
end

(* left rows remain from row on, row + left <= r; they are written from row at on, below
   SEARCH_RESULT_LIMIT (200). *)
fun copy_meta{cm,k,i,a:nat | 16 * (i + k) <= cm; cm <= SZ_MAX; a + k <= 200} .<k>. (
    left: int(k),
    source: !BufN(cm),
    row: int(i),
    shift: int,
    meta: &Buf >> _,
    at: int(a)
): void =
    if left = 0 then
        ()
    else let
        val () = meta_row_put(
            meta,
            at,
            meta_get(source, row, SEARCH_RESULT_MATCH),
            saturating_sum(meta_get(source, row, SEARCH_RESULT_TEXT), shift),
            meta_get(source, row, SEARCH_RESULT_LENGTH),
            meta_get(source, row, SEARCH_RESULT_MATCH_LENGTH)
        )
    in
        copy_meta(left - 1, source, row + 1, shift, meta, at + 1)
    end

fun copy_jumps{cj,k,i,a:nat | 12 * (i + k) <= cj; cj <= SZ_MAX; a + k <= 200} .<k>. (
    left: int(k),
    source: !BufN(cj),
    row: int(i),
    jumps: &Buf >> _,
    at: int(a)
): void =
    if left = 0 then
        ()
    else let
        val () = jump_row_put(
            jumps,
            at,
            jump_get(source, row, SEARCH_JUMP_FILE),
            jump_get(source, row, SEARCH_JUMP_LINE),
            jump_get(source, row, SEARCH_JUMP_COLUMN)
        )
    in
        copy_jumps(left - 1, source, row + 1, jumps, at + 1)
    end

(* 200 is SEARCH_RESULT_LIMIT: the arithmetic below fails to typecheck if the macro differs.
   Rows [f, f+c) of the r rows the worker sealed, c >= 1: taking min(c, room) of them,
   room = LIMIT - rows >= 2, reproduces the sequential output. *)
fun take_checked
    {cm,cj,f,c,rw:nat |
        16 * (f + c) <= cm;
        12 * (f + c) <= cj;
        cm <= SZ_MAX;
        cj <= SZ_MAX;
        c >= 1;
        rw + 1 < 200
    }
(
    text: !Buf,
    meta: !BufN(cm),
    jumps: !BufN(cj),
    first: int(f),
    count: int(c),
    used: int(rw),
    matches: int,
    truncated: bool,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjumps: &Buf >> _,
    rows: &int >> _
): SearchAppendResult = let
    val k = min_pos(count, SEARCH_RESULT_LIMIT - used)
    val start = meta_get(meta, first, SEARCH_RESULT_TEXT)
    val last = first + (k - 1)
    val at = meta_get(meta, last, SEARCH_RESULT_TEXT)
    val length = meta_get(meta, last, SEARCH_RESULT_LENGTH)
    val shift = saturating_diff(buf_len(hits), start)
    val () = buffer_append_sized(hits, text, start, span_length(start, at, length))
    val () = copy_meta(k, meta, first, shift, hmeta, used)
    val taken = k - 1
    val () = meta_put(hmeta, used, SEARCH_RESULT_MATCH_LENGTH, taken)
    val () = copy_jumps(k, jumps, first, hjumps, used)
    val () = rows := used + k
in
    @{matches = taken, truncated = ilt(taken, matches) orelse truncated}
end

(* The record's row range is validated against the sealed rows once; a range the tables do
   not hold is a rejected record: the file counts as cut short. *)
fun take_rows{cm,cj,r:nat | 16 * r <= cm; 12 * r <= cj; cm <= SZ_MAX; cj <= SZ_MAX}(
    text: !Buf,
    meta: !BufN(cm),
    jumps: !BufN(cj),
    r: int(r),
    first: I32,
    count: I32,
    matches: int,
    truncated: bool,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjumps: &Buf >> _,
    rows: &int >> _
): SearchAppendResult =
    if count <= 0 then
        @{matches = matches, truncated = truncated}
    else let
        val rw = airlock_int(rows)
    in
        if rw >= SEARCH_RESULT_LIMIT - 1 then
            @{matches = 0, truncated = true}
        else if first < 0 then
            @{matches = 0, truncated = true}
        else if first > r - count then
            @{matches = 0, truncated = true}
        else if rw < 0 then
            @{matches = 0, truncated = true}
        else
            take_checked(
                text,
                meta,
                jumps,
                first,
                count,
                rw,
                matches,
                truncated,
                hits,
                hmeta,
                hjumps,
                rows
            )
    end

(* The path of catalog record file, or None when the catalog holds no such record. *)
fun catalog_path{n:nat}(files: !IxFilesOf(n), paths: !Buf, file: int): Option_vt(Buf) =
    case+ ix_file_ix(files, file) of
    | ~Some_vt(i) => let
            val offset = ix_file_get(files, i, IX_F_PATHOFF)
            val length = ix_file_get(files, i, IX_F_PATHLEN)
            var path = buf_make(max(1, length))
            val () = buffer_append_sized(path, paths, offset, length)
        in
            Some_vt(path)
        end
    | ~None_vt() => None_vt()

(* The open tab's buffer, if the file is open (found > 0). *)
fun tab_text{n:nat}(tabs: !TabList(n), path: !Buf): (int, Buf) = let
    var text = buf_make(0)
    val found = tabs_copy_doc_text(tabs, path, text)
in
    (found, text)
end

fun record_file{n,r,i:nat | i < n}(result: !SearchResultOf(n, r), i: int(i)): int = let
    val+ SearchResult(stamp, text, rmeta, rjumps, done, count, rcount) = result
in
    done_get(done, i, SEARCH_DONE_FILE)
end

fun record_unsearched{n,r,i:nat | i < n}(result: !SearchResultOf(n, r), i: int(i)): bool = let
    val+ SearchResult(stamp, text, rmeta, rjumps, done, count, rcount) = result
in
    ilt(done_get(done, i, SEARCH_DONE_ROWS), 0)
end

(* A file open in a tab is searched in its text; a file the worker searched takes its rows. *)
fun merge_path{tn,n,r,i:nat | i < n}(
    result: !SearchResultOf(n, r),
    i: int(i),
    path: !Buf,
    file: int,
    tabs: !TabList(tn),
    pattern: !LiteralPattern,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &int >> _
): SearchAppendResult = let
    val+ SearchResult(stamp, text, rmeta, rjumps, done, count, rcount) = result
    val (found, opened) = tab_text(tabs, path)
    val out = (
        if igt(found, 0) then
            search_append_matches(opened, path, pattern, file, hits, meta, jumps, rows)
        else
            take_rows(
                text,
                rmeta,
                rjumps,
                rcount,
                done_get(done, i, SEARCH_DONE_FIRST),
                done_get(done, i, SEARCH_DONE_ROWS),
                done_get(done, i, SEARCH_DONE_MATCHES),
                igt(done_get(done, i, SEARCH_DONE_TRUNCATED), 0),
                hits,
                meta,
                jumps,
                rows
            )
    ): SearchAppendResult
    val () = buf_free(opened)
in
    out
end

fun merged_add(acc: SearchMerged, out: SearchAppendResult): SearchMerged =
    @{
        files = saturating_sum(acc.files, 1),
        matched = saturating_sum(acc.matched, if igt(out.matches, 0) then 1 else 0),
        truncated = acc.truncated orelse out.truncated,
        done = acc.done
    }

(* n records of 20 bytes inside a size: 20 * n <= SZ_MAX. *)
fun result_count{n,r:nat}(result: !SearchResultOf(n, r)): [20 * n <= SZ_MAX] int(n) = let
    val+ SearchResult(stamp, t, m, j, d, count, rcount) = result
in
    count
end

(* Merging the records of one result from i: done (the result is kept to be disposed), or
   stopped at a file the worker did not search (its source is asked). *)
datavtype FilesMerged =
    | FilesDone of (SearchMerged)
    | FilesAsk of (Need(nk_srcfile), SearchMergeCursor)

fun merge_files{nf,tn,n,r,k,i:nat | i + k <= n; 20 * n <= SZ_MAX} .<k>. (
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
    rows: &int >> _,
    acc: SearchMerged
): FilesMerged =
    if left = 0 then let
        val () = result_dispose(result)
    in
        FilesDone(acc)
    end else if ige(rows, SEARCH_RESULT_LIMIT) then let
        val () = result_dispose(result)
    in
        FilesDone(acc)
    end else let
        val file = record_file(result, i)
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
            if record_unsearched(result, i) then (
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
                val out = merge_path(result, i, path, file, tabs, pattern, hits, meta, jumps, rows)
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
    rows: &int >> _,
    acc: SearchMerged
): FilesMerged =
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
fun drop_parked{n,k:nat | k <= n} .<k>. (count: int(n), left: int(k)): void =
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
fun step_end(merged: SearchMerged, rows: int, planned: bool): SearchMerged = let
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

fun step_merged(m: FilesMerged, rows: int, planned: bool): SearchStep =
    case+ m of
    | ~FilesDone(merged) => SearchStepDone(step_end(merged, rows, planned))
    | ~FilesAsk(need, cursor) => SearchStepRead(need, cursor, planned)

fun step_in{n,tn:nat}(
    files: !IxFilesOf(n),
    paths: !Buf,
    query: !Buf,
    map: !Buf,
    tabs: !TabList(tn),
    pattern: !LiteralPattern,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &int >> _
): SearchStep = let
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
