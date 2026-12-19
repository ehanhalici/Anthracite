#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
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

(* The count the digits of ANTHRACITE_WORKERS spell, or ~1 when a character is no digit. Growth
   stops past 100000 (the pool limit is far below it), so the count stays at most 1000009. *)
typedef DigitCount = [r:int | ~1 <= r; r <= 1000009] int(r)

(* acc followed by the digits of s[i..n): one character per step. *)
fun digits{n:nat}{i:nat | i <= n} .<n-i>. (
    s: string(n),
    len: size_t(n),
    i: size_t(i),
    acc: [a:nat | a <= 1000009] int(a)
):<> DigitCount =
    if i < len then let
        val c = char2int1(string_get_at(s, i))
    in
        if c < 48 then
            ~1
        else if c > 57 then
            ~1
        else if acc <= 100000 then
            digits(s, len, succ(i), acc * 10 + (c - 48))
        else
            digits(s, len, succ(i), acc)
    end else
        acc

typedef PoolCount = [k:nat | k <= 32] int(k)

typedef SizeRead = @{
    automatic = bool,
    count = PoolCount
}

fn count_limited(k: DigitCount):<1> SizeRead =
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

(* (size_auto, size) *)
fn read_size(pf: !Ingress | chosen: OptValue):<1> SizeRead =
    case+ ingress_env(pf | "ANTHRACITE_WORKERS") of
    | ~EnvUnset() =>
        if chosen > 0 then
            @{automatic = false, count = (if chosen <= 32 then chosen else 32): PoolCount}
        else
            @{automatic = true, count = 0}
    | ~EnvSet(v) => count_limited(digits(v, string1_length(v), i2sz(0), 0))
    | ~EnvEmpty() => let
            val () = ingress_reject("env.ANTHRACITE_WORKERS", IngressMalformed(), "workers_auto")
        in
            @{automatic = true, count = 0}
        end

fn chosen_prefs(pf: !Ingress | ):<1> RunPrefs = let
    (* why: the sort is the application's concern; its read also logs rejected fields *)
    val @(_, run) = config_load_choices_quiet(pf | )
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
