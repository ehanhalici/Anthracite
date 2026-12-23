#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_runtime/workers.sats"
staload "core_runtime/work_publish.sats"
staload "core_runtime/workspace_log.sats"
staload "data_font/resources/font.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_file_cache.sats"
staload "search/parallel/search_parallel.sats"
staload "ui_workspace/visual/visual_wrap_parallel.sats"
staload "ui_workspace/workers/worker_context.sats"
staload "ui_workspace/workers/worker_jobs.sats"
staload "core_runtime/text_engine_startup.sats"

(* Whether the Font the worker holds was opened from the sources of the job at hand. *)
datatype FontSources =
    | SourcesSame
    | SourcesChanged

fun font_sources(held: Nat, job: !WrapJob): FontSources =
    if held = wrap_job_source(job) then
        SourcesSame
    else
        SourcesChanged

(* The worker's Font for a job: kept when the job's sources are the same, else opened anew
   from the main Font's face files, read under the thread's capability. *)
fun job_font(
    w: !WorkerIngress | slot: Option_vt(Font),
    sources: FontSources,
    job: !WrapJob
): Option_vt(Font) =
    case+ sources of
    | SourcesSame() => slot
    | SourcesChanged() => let
            val () = font_release(slot)
            var primary = buf_make(64)
            var fallback = buf_make(64)
            val () = wrap_job_faces(job, primary, fallback)
            val f = workspace_worker_font(w | primary, fallback)
            val () = buf_free(primary)
            val () = buf_free(fallback)
        in
            f
        end

implement wrap_job_submit(worker, job) =
    case+ worker_job_submit(worker, WORKER_JOB_WRAP, JobWrap(job), JobNone()) of
    | ~JobNone() => None_vt()
    | ~JobWrap(back) => Some_vt(back)

implement wrap_result_take(worker) =
    case+ worker_result_take(worker, WORKER_JOB_WRAP, ResultNone()) of
    | ~ResultNone() => None_vt()
    | ~ResultWrap(result) => Some_vt(result)

implement search_job_submit(worker, job) =
    case+ worker_job_submit(worker, WORKER_JOB_SEARCH, JobSearch(job), JobNone()) of
    | ~JobNone() => None_vt()
    | ~JobSearch(back) => Some_vt(back)

implement search_result_take(worker) =
    case+ worker_result_take(worker, WORKER_JOB_SEARCH, ResultNone()) of
    | ~ResultNone() => None_vt()
    | ~ResultSearch(result) => Some_vt(result)

fun run_wrap(context: !WorkerContext, job: WrapJob): WrapResult = let
    val+ @WorkerContext(w | font, source, pattern, query, files) = context
    (* The font is kept while the job's sources are the ones it was opened from. *)
    val () = font := job_font(w | font, font_sources(source, job), job)
    val () = source := wrap_job_source(job)
    val result = wrap_job_run(font, job)
    (* the lines this job shaped, in this thread's counters *)
    val () = font_work_publish_slot(font)
    prval () = fold@(context)
in
    result
end

(* The job's requests, answered under the thread's capability: the case map of a new query,
   then each file's source stamp and, on a cache miss, its source. *)
fun pattern_map(w: !WorkerIngress | update: PatternUpdate): PatternMap =
    case+ update of
    | ~PatternKeep() => MapKeep()
    | ~PatternNew(need) =>
        case+ need of
        | ~None_vt() => MapNew(None_vt())
        | ~Some_vt(n) => MapNew(Some_vt(ingress_worker_answer(w | n)))

fun run_files{b:bool}{r:nat} .<r>. (
    w: !WorkerIngress | slot: !option_vt(LiteralPattern, b),
    cache: &FileCache >> _,
    run: SearchRun(r)
): SearchResult =
    case+ search_job_next(slot, run) of
    | ~SearchNextDone(result) => result
    | ~SearchNextPassed(run1) => run_files(w | slot, cache, run1)
    | ~SearchNextFile(need, run1) =>
        case+ search_job_stamped(slot, cache, run1, ingress_worker_answer(w | need)) of
        | ~SearchFileDone(run2) => run_files(w | slot, cache, run2)
        | ~SearchFileRead(read, stamp, run2) => let
                val run3 =
                    search_job_read(slot, cache, run2, stamp, ingress_worker_answer(w | read))
            in
                run_files(w | slot, cache, run3)
            end

fun run_search(context: !WorkerContext, job: SearchJob): SearchResult = let
    val+ @WorkerContext(w | font, source, pattern, query, files) = context
    val map = pattern_map(w | search_job_pattern_need(query, job))
    val @(made, case_map) = search_job_pattern(pattern, query, job, map)
    val () = pattern := made
    val () = case_map_log(case_map)
    val result = run_files(w | pattern, files, search_job_start(job))
    prval () = fold@(context)
in
    result
end

implement worker_run(context, job) =
    case+ job of
    | ~JobWrap(wrap) => ResultWrap(run_wrap(context, wrap))
    | ~JobSearch(search) => ResultSearch(run_search(context, search))
