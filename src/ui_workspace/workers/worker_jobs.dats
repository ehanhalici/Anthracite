#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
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

fun run_wrap(context: !WorkerContext,job: WrapJob): WrapResult = let val+ @WorkerContext(font,source,pattern,query,files)=context
  val ()=font := wrap_job_font(font,source,job)
  val ()=source := wrap_job_source(job)
  val result=wrap_job_run(font,job)
  prval ()=fold@(context)
in result end
fun run_search(context: !WorkerContext,job: SearchJob): SearchResult = let val+ @WorkerContext(font,source,pattern,query,files)=context
  val ()=pattern := search_job_pattern(pattern,query,job)
  val result=search_job_run(pattern,files,job)
  prval ()=fold@(context)
in result end
implement worker_run(context,job) = case+ job of
  | ~JobWrap(wrap) => ResultWrap(run_wrap(context,wrap))
  | ~JobSearch(search) => ResultSearch(run_search(context,search))
