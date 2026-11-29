#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "airlock.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "mem.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "config/conf.sats"
staload "core_runtime/config_io.sats"
staload "core_runtime/workers.sats"
staload "core_runtime/worker_config.sats"

(* The value of ANTHRACITE_WORKERS: decimal digits only, read one per step. *)
fun digits{n:nat}{k:nat} .<k>. (s: string n, left: int k, i: int, acc: int): int =
    if left = 0 then
        acc
    else let
        val i = airlock_int(i)
    in
        if i >= 0 then (
            if i < sz2i(string1_length(s)) then let
                val c = char2int0(string_get_at(s, i2sz(i)))
            in
                if c >= 48 andalso c <= 57 then (
                    if acc <= 100000 then
                        digits(s, left - 1, i + 1, acc * 10 + (c - 48))
                    else
                        digits(s, left - 1, i + 1, acc)
                ) else
                    ~1
            end else
                acc
        ) else
            ~1
    end

typedef PoolCount = [k:nat | k <= 32] int(k)

typedef SizeRead = @{
    automatic = bool,
    count = PoolCount
}

fun count_limited(n: int): SizeRead = let
    val k = airlock_int(n)
in
    if k >= 0 then (
        if k <= WORKER_POOL_LIMIT then
            @{automatic = false, count = k}
        else let
            val () = ingress_reject("env.ANTHRACITE_WORKERS", IngressOutOfRange(), "workers_limit")
        in
            @{automatic = false, count = WORKER_POOL_LIMIT}
        end
    ) else let
        val () = ingress_reject("env.ANTHRACITE_WORKERS", IngressMalformed(), "workers_auto")
    in
        @{automatic = true, count = 0}
    end
end

(* (size_auto, size) *)
fun read_size(pf: !Ingress | chosen: OptValue): SizeRead =
    case+ ingress_env(pf | "ANTHRACITE_WORKERS") of
    | ~EnvUnset() =>
        if chosen > 0 then
            @{automatic = false, count = (if chosen <= 32 then chosen else 32): PoolCount}
        else
            @{automatic = true, count = 0}
    | ~EnvSet(v) => count_limited(digits(v, sz2i(string1_length(v)), 0, 0))
    | ~EnvEmpty() => let
            val () = ingress_reject("env.ANTHRACITE_WORKERS", IngressMalformed(), "workers_auto")
        in
            @{automatic = true, count = 0}
        end

fun chosen_prefs(pf: !Ingress | ): RunPrefs = let
    (* why: the sort is the application's concern; its read also logs rejected fields *)
    val @(_, run) = config_load_choices(pf | false)
in
    run
end

implement worker_search_limit(pf | ) =
    case+ ingress_env(pf | "ANTHRACITE_PARALLEL_SEARCH") of
    | ~EnvUnset() => let
            val run = chosen_prefs(pf | )
            val threads = run.search_threads
        in
            if threads > 1 then
                (if threads <= 32 then threads else 32)
            else
                0
        end
    | ~EnvSet(_) => 0
    | ~EnvEmpty() => 0

implement worker_config_read(pf | ) = let
    val run = chosen_prefs(pf | )
    val size = read_size(pf | run.workers)
    val jitter = ingress_env_switch(
        pf | "ANTHRACITE_THREAD_JITTER",
        opt_on(run, OptJitter),
        "thread_jitter_off"
    )
    val counters = ingress_env_switch(
        pf | "ANTHRACITE_WORKER_COUNTERS",
        opt_on(run, OptCounters),
        "worker_counters_off"
    )
    val wrap = ingress_env_switch(
        pf | "ANTHRACITE_PARALLEL_WRAP",
        opt_on(run, OptWrap),
        "parallel_wrap_on"
    )
    (* Search is sequential unless asked (kural 10): one core searches a 67 MB, 169-note vault in
     1.8 ms (11 workers: 4.7 ms; cold first run 6.7 ms vs 19.4 ms), far inside the interaction budget. *)
    val search = ingress_env_switch(
        pf | "ANTHRACITE_PARALLEL_SEARCH",
        run.search_threads > 1,
        "parallel_search_off"
    )
in
    @{
        size_auto = size.automatic,
        size = size.count,
        jitter = jitter,
        counters = counters,
        wrap = wrap,
        search = search
    }
end
