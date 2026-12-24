(* Usage: parallel_search_contracts VAULT REPEAT QUERY...
   For every query: the sequential search (ANTHRACITE_PARALLEL_SEARCH=0) and
   REPEAT parallel runs must produce byte-identical hits, metadata and row
   counts. Prints one line per query; exits 1 on any mismatch or leak. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "airlock.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ui_workspace/application/search_effects.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/search/ui_search.sats"
staload "flag.sats"
staload "core_runtime/workers.sats"
staload "core_runtime/worker_config.sats"
staload "support/test_os_airlock.sats"

fun same(a: !Buf, b: !Buf): bool = buffer_equal_from(a, b, 0)

fun search(pf: !Ingress | vault: !Buf, query: !Buf, hits: &Buf >> _, meta: &Buf >> _): int = let
    var rows: natLte(200) = 0
    val () = app_refresh_search(pf | vault, query, hits, meta, rows)
in
    rows
end

fun parallel_runs{n:nat} .<n>. (
    pf: !Ingress | left: int(n),
    vault: !Buf,
    query: !Buf,
    hits: !Buf,
    meta: !Buf,
    rows: int,
    acc: int
): int =
    if left = 0 then
        acc
    else let
        var h = buf_make(0)
        var m = buf_make(0)
        val r = search(pf | vault, query, h, m)
        val same_hits = same(h, hits)
        val same_meta = same(m, meta)
        val bad = (
            if ieq(r, rows) andalso same_hits andalso same_meta then
                0
            else
                1
        ): int
        val () = buf_free(h)
        val () = buf_free(m)
    in
        parallel_runs(pf | left - 1, vault, query, hits, meta, rows, acc + bad)
    end

fun parallel_runs_checked(
    pf: !Ingress | repeat: int,
    vault: !Buf,
    query: !Buf,
    hits: !Buf,
    meta: !Buf,
    rows: int
): int = let
    val n = airlock_int(repeat)
in
    if n >= 1 then
        parallel_runs(pf | n, vault, query, hits, meta, rows, 0)
    else let
        val () = println!("event=parallel_search status=rejected reason=bad_repeat")
    in
        1
    end
end

fun one_query(pf: !Ingress | vault: !Buf, text: string, repeat: int): int = let
    var query = buf_make(0)
    val () = buffer_append_string(query, text)
    val () = workers_set_search(Off())
    var hits = buf_make(0)
    var meta = buf_make(0)
    val rows = search(pf | vault, query, hits, meta)
    val () = workers_set_search(On())
    val started = mono_ns()
    val mismatches = parallel_runs_checked(pf | repeat, vault, query, hits, meta, rows)
    val elapsed = mono_ns() - started
    val () = print!(
        "event=parallel_search query_bytes=",
        buf_len(query),
        " rows=",
        rows,
        " hit_bytes=",
        buf_len(hits)
    )
    val () = println!(
        " runs=",
        repeat,
        " mismatches=",
        mismatches,
        " workers=",
        workers_count(),
        " parallel_ns=",
        elapsed
    )
    val () = buf_free(hits)
    val () = buf_free(meta)
    val () = buf_free(query)
in
    mismatches
end

fun queries{n:nat} .<n>. (
    pf: !Ingress | left: int(n),
    vault: !Buf,
    i: Int,
    repeat: int,
    acc: int
): int =
    if left = 0 then
        acc
    else
        queries(
            pf | left - 1,
            vault,
            i + 1,
            repeat,
            acc + one_query(pf | vault, argument_at(i), repeat)
        )

fun queries_checked(pf: !Ingress | count: int, vault: !Buf, repeat: int): int = let
    val n = airlock_int(count)
in
    if n >= 0 then
        queries(pf | n, vault, 3, repeat, 0)
    else
        1
end

fun main_with(pf: !Ingress | ): void =
    if argument_count() < 4 then
        exit(2)
    else let
        val () = workers_configure(worker_config_read(pf | ))
        val _ = workers_ensure()
        var vault = buf_make(0)
        val () = buffer_append_string(vault, argument_at(1))
        val before = mem_live()
        val errors = queries_checked(pf | (argument_count() - 3), vault, c_atoi(argument_at(2)))
        val leaked = mem_live() - before
        val () = println!("event=parallel_search_contracts errors=", errors, " live_delta=", leaked)
        val () = buf_free(vault)
    in
        if igt(errors, 0) orelse ine(leaked, 0) then
            exit(1)
        else
            ()
    end

implement main0() = let
    val (pf | ()) = ingress_open()
    val () = main_with(pf | )
    prval () = ingress_close(pf)
in
    ()
end
