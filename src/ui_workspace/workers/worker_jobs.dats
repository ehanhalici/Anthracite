#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_runtime/workers.sats"
staload "data_font/resources/font.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_file_cache.sats"
staload "search/parallel/search_parallel.sats"
staload "ui_workspace/visual/visual_wrap_parallel.sats"
staload "ui_workspace/workers/worker_context.sats"
staload "ui_workspace/workers/worker_jobs.sats"

implement wrap_job_submit(worker,job) = worker_job_submit(worker,WORKER_JOB_WRAP,JobWrap(job))
implement wrap_result_take(worker) = let val+ ~ResultWrap(result)=worker_result_take(worker,WORKER_JOB_WRAP) in result end
implement search_job_submit(worker,job) = worker_job_submit(worker,WORKER_JOB_SEARCH,JobSearch(job))
implement search_result_take(worker) = let val+ ~ResultSearch(result)=worker_result_take(worker,WORKER_JOB_SEARCH) in result end

fun run_wrap(context: !WorkerContext,job: WrapJob): WrapResult = let val+ @WorkerContext(w | font,source,pattern,query,files)=context
  val ()=font := wrap_job_font(font,source,job)
  val ()=source := wrap_job_source(job)
  val result=wrap_job_run(font,job)
  prval ()=fold@(context)
in result end
(* The job's requests, answered under the thread's capability: the case map of a new query,
   then each file's source stamp and, on a cache miss, its source. *)
fun pattern_map(w: !WorkerIngress | update: PatternUpdate): PatternMap = case+ update of
  | ~PatternKeep() => MapKeep()
  | ~PatternNew(need) => (case+ need of
    | ~None_vt() => MapNew(None_vt())
    | ~Some_vt(n) => MapNew(Some_vt(ingress_worker_answer(w | n))))
fun run_files{b:bool}{r:nat} .<r>. (w: !WorkerIngress | slot: !option_vt(LiteralPattern,b),cache: &FileCache >> _,run: SearchRun(r)): SearchResult =
  case+ search_job_next(slot,run) of
  | ~SearchNextDone(result) => result
  | ~SearchNextFile(need,run1) => (case+ search_job_stamped(slot,cache,run1,ingress_worker_answer(w | need)) of
    | ~SearchFileDone(run2) => run_files(w | slot,cache,run2)
    | ~SearchFileRead(read,stamp,run2) => let
        val run3=search_job_read(slot,cache,run2,stamp,ingress_worker_answer(w | read))
      in run_files(w | slot,cache,run3) end)
fun run_search(context: !WorkerContext,job: SearchJob): SearchResult = let val+ @WorkerContext(w | font,source,pattern,query,files)=context
  val map=pattern_map(w | search_job_pattern_need(query,job))
  val ()=pattern := search_job_pattern(pattern,query,job,map)
  val result=run_files(w | pattern,files,search_job_start(job))
  prval ()=fold@(context)
in result end
implement worker_run(context,job) = case+ job of
  | ~JobWrap(wrap) => ResultWrap(run_wrap(context,wrap))
  | ~JobSearch(search) => ResultSearch(run_search(context,search))
