(* Typed job transfer through the worker pool. The job kind is a static index:
   WorkerJob(k) can only carry the payload of kind k (core_runtime/workers.sats
   WORKER_JOB_WRAP = 0, WORKER_JOB_SEARCH = 1), so the kind the kernel stores
   next to the pointer and the box behind it cannot disagree. The kernel moves
   the box as an opaque pointer; each slot is filled and emptied once. *)

staload "core_runtime/workers.sats"
staload "search/parallel/search_parallel.sats"
staload "ui_workspace/visual/visual_wrap_parallel.sats"
staload "ui_workspace/workers/worker_context.sats"

(* The index b says whether there is a job (a result) at all: the empty value holds no memory. *)
datavtype WorkerJobOf(int,bool) =
    | {k:int} JobNone(k, false) of ()
    | JobWrap(0, true) of WrapJob
    | JobSearch(1, true) of SearchJob

datavtype WorkerResultOf(int,bool) =
    | {k:int} ResultNone(k, false) of ()
    | ResultWrap(0, true) of WrapResult
    | ResultSearch(1, true) of SearchResult

vtypedef WorkerJob(k:int) = WorkerJobOf(k, true)
vtypedef WorkerResult(k:int) = WorkerResultOf(k, true)

(* The empty value when the job is in the worker's ring, the job itself when it is not. *)
fun worker_job_submit{k:nat | k < 2}(
    worker: WorkerIx,
    kind: int k,
    job: WorkerJob(k),
    sent: WorkerJobOf(k, false)
): [b:bool] WorkerJobOf(k, b) = "mac#anth_workers_submit"
(* The oldest result of the kind, or the empty value given. *)
fun worker_result_take{k:nat | k < 2}(
    worker: WorkerIx,
    kind: int k,
    none: WorkerResultOf(k, false)
): [b:bool] WorkerResultOf(k, b) = "mac#anth_workers_take"

(* Called by the pool on a worker thread (core_runtime/kernel/workers.dats k_run_job). *)
fun worker_run{k:int}(
    context: !WorkerContext,
    job: WorkerJob(k)
): WorkerResult(k) = "ext#anth_worker_run"

(* Typed transfer of one job kind through the pool (worker_jobs.dats): a submit answers None when the
   job is sent, or the job a worker without room did not take; a take answers None when no result
   waits. *)
fun wrap_job_submit(worker: WorkerIx, job: WrapJob): Option_vt(WrapJob)
fun wrap_result_take(worker: WorkerIx): Option_vt(WrapResult)
fun search_job_submit(worker: WorkerIx, job: SearchJob): Option_vt(SearchJob)
fun search_result_take(worker: WorkerIx): Option_vt(SearchResult)
