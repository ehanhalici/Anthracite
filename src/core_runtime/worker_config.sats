(* The worker pool's configuration, read from the environment once by the shell (the
   program's main, a test harness) and handed to workers_configure; the kernel reads no
   environment itself. A variable that is not set keeps its named default without a log;
   one that is set to a value that cannot be used is rejected (ingress_reject, kind
   env.<name>) and takes the named fallback:
     ANTHRACITE_WORKERS         a count of digits; unset: automatic size (workers_auto);
                                empty or not digits: automatic size (workers_auto);
                                above WORKER_POOL_LIMIT: the limit (workers_limit)
     ANTHRACITE_THREAD_JITTER   "1"/"0"; unset or rejected: off (thread_jitter_off)
     ANTHRACITE_WORKER_COUNTERS "1"/"0"; unset or rejected: off (worker_counters_off)
     ANTHRACITE_PARALLEL_WRAP   "1"/"0"; unset or rejected: on (parallel_wrap_on)
     ANTHRACITE_PARALLEL_SEARCH "1"/"0"; unset or rejected: on when config.json's search_threads
                                is above 1; its default is 1: off (parallel_search_off)
   An unset ANTHRACITE_WORKERS, _PARALLEL_WRAP, _PARALLEL_SEARCH, _THREAD_JITTER or
   _WORKER_COUNTERS takes the settings window's choice in config.json. *)
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_runtime/workers.sats"

fun worker_config_read(pf: !Ingress | (*none*) ):<1> WorkerConfig
(* The search's job limit from config.json's search_threads (0: none, also when
   ANTHRACITE_PARALLEL_SEARCH is set), for workers_set_search_limit. *)
fun worker_search_limit(pf: !Ingress | (*none*) ):<1> [k:nat | k <= 32] int(k)
