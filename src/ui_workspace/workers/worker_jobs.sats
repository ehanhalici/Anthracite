(* Typed job transfer through the worker pool. The job kind is a static index:
   WorkerJob(k) can only carry the payload of kind k (core_runtime/workers.sats
   WORKER_JOB_WRAP = 0, WORKER_JOB_SEARCH = 1), so the kind the kernel stores
   next to the pointer and the box behind it cannot disagree. The kernel moves
   the box as an opaque pointer; each slot is filled and emptied once. *)

staload "search/parallel/search_parallel.sats"
staload "ui_workspace/visual/visual_wrap_parallel.sats"
staload "ui_workspace/workers/worker_context.sats"

datavtype WorkerJob(int) =
    | JobWrap(0) of WrapJob
    | JobSearch(1) of SearchJob

datavtype WorkerResult(int) =
    | ResultWrap(0) of WrapResult
    | ResultSearch(1) of SearchResult

fun worker_job_submit{k:nat | k < 2}(
    worker: int,
    kind: int k,
    job: WorkerJob(k)
): void = "mac#anth_k_submit_box"
fun worker_result_take{k:nat | k < 2}(
    worker: int,
    kind: int k
): WorkerResult(k) = "mac#anth_k_take_box"

(* Called by the pool on a worker thread (kernel.cats anth_k_run_job). *)
fun worker_run{k:int}(
    context: !WorkerContext,
    job: WorkerJob(k)
): WorkerResult(k) = "ext#anth_worker_run"

(* A worker of the pool (workers_count: at most 32). *)
typedef WorkerIx = natLt(32)

(* Typed transfer of one job kind through the pool (worker_jobs.dats). *)
fun wrap_job_submit(worker: WorkerIx, job: WrapJob): void
fun wrap_result_take(worker: WorkerIx): WrapResult
fun search_job_submit(worker: WorkerIx, job: SearchJob): void
fun search_result_take(worker: WorkerIx): SearchResult
