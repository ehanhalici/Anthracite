(* Usage: search_performance VAULT QUERY [REPEAT]
   Runs refresh_search REPEAT times (default 20) and prints one line per run plus
   live-allocation delta, so a single cold run cannot dominate the result. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ui_workspace/application/search_effects.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/search/ui_search.sats"
staload "core_runtime/performance.sats"
staload "core_runtime/workers.sats"
staload "core_runtime/worker_config.sats"
staload "support/test_os_airlock.sats"

macdef DEFAULT_REPEAT = 20
macdef MAX_REPEAT = 10000

(* The file system call counters of one run, on its result line. *)
fun print_file_io(): void =
    print!(
        " file_reads=",
        performance_value(PERF_FILE_READS),
        " file_writes=",
        performance_value(PERF_FILE_WRITES),
        " write_bytes=",
        performance_value(PERF_WRITE_BYTES),
        " fs_metadata=",
        performance_value(PERF_FS_METADATA)
    )

fun run_once(pf: !Ingress | vault: !Buf, query: !Buf, index: int): void = let
    var hits = buf_make(0)
    var meta = buf_make(0)
    var rows: natLte(200) = 0
    val () = performance_reset()
    val started = mono_ns()
    val () = app_refresh_search(pf | vault, query, hits, meta, rows)
    val elapsed = mono_ns() - started
    val () = print!(
        "event=literal_search_benchmark run=",
        index,
        " elapsed_ns=",
        elapsed,
        " rows=",
        rows
    )
    val () = print!(
        " document_loads=",
        performance_value(PERF_DOCUMENT_LOADS),
        " ast_parses=",
        performance_value(PERF_AST_PARSES)
    )
    val () = print_file_io()
    val () = println!(
        " read_bytes=",
        performance_value(PERF_READ_BYTES),
        " alloc_calls=",
        performance_value(PERF_ALLOC_CALLS),
        " alloc_bytes=",
        performance_value(PERF_ALLOC_BYTES),
        " heap_allocs=",
        performance_value(PERF_HEAP_ALLOCS)
    )
    val () = buf_free(hits)
    val () = buf_free(meta)
in
    ()
end

fun repeat{n:nat} .<n>. (pf: !Ingress | left: int(n), vault: !Buf, query: !Buf, index: int): void =
    if left = 0 then
        ()
    else let
        val () = run_once(pf | vault, query, index)
    in
        repeat(pf | left - 1, vault, query, index + 1)
    end

fun repeat_checked(pf: !Ingress | count: int, vault: !Buf, query: !Buf): void = let
    val n = airlock_int(count)
in
    if n >= 1 then
        repeat(pf | n, vault, query, 0)
    else let
        val () = println!("event=search_performance status=rejected reason=bad_repeat")
    in
        anth_die_void()
    end
end

fun main_with(pf: !Ingress | ): void =
    if argument_count() < 3 orelse argument_count() > 4 then
        exit(2)
    else let
        val () = performance_runtime_init()
        val requested = (
            if argument_count() = 4 then
                c_atoi(argument_at(3))
            else
                DEFAULT_REPEAT
        ): int
        val count = min(MAX_REPEAT, requested)
        var vault = buf_make(0)
        var query = buf_make(0)
        val () = buffer_append_string(vault, argument_at(1))
        val () = buffer_append_string(query, argument_at(2))
        val () = workers_configure(worker_config_read(pf | ))
        val () = performance_enable(1)
        val before = mem_live()
        val () = repeat_checked(pf | count, vault, query)
        val after = mem_live()
        val () = println!(
            "event=literal_search_memory runs=",
            count,
            " live_before=",
            before,
            " live_after=",
            after,
            " live_delta=",
            after - before
        )
        val () = performance_enable(0)
        val () = buf_free(vault)
        val () = buf_free(query)
    in
        ()
    end

implement main0() = let
    val (pf | ()) = ingress_open()
    val () = main_with(pf | )
    prval () = ingress_close(pf)
in
    ()
end
