#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "os/cstr.sats"
staload "os/selftest_fixture.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/search/ui_search.sats"
staload "search/ix_store.sats"
staload "search/ix_build.sats"
staload "search/ix_match.sats"
staload "search/ix_test.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_results.sats"
staload "search/parallel/search_parallel.sats"
staload "core_runtime/workers.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "core_runtime/text_engine_startup.sats"
staload "ui_workspace/application/search_effects.sats"

implement app_literal_pattern(pf | query, map_path) =
    case+ literal_pattern_need(query, map_path) of
    | ~None_vt() => None_vt()
    | ~Some_vt(n) => literal_pattern_from(query, ingress_answer(pf | n))

implement app_literal_pattern_default(pf | query) = let
    var path = buf_make(0)
    val () = search_case_map_path((workspace_text_location(pf | )).generated, path)
    val r = app_literal_pattern(pf | query, buffer_c_string(path))
    val () = buf_free(path)
in
    r
end

(* The walk asks one listing per directory and one batch of stamps per directory with notes.
   IxWalkStep carries no count of the directories left (ix_build.sats), so the walk spends a
   work budget of requests; an exhausted budget is logged and marks the catalog cut. *)
macdef IX_WALK_BUDGET = 16777216

fun walk_cut(trunc: &int >> _): void = let
    val () = println!("event=ix_walk status=rejected reason=too_many_requests fallback=catalog_cut")
in
    trunc := 1
end

fun walk_run{b:nat} .<b>. (
    pf: !Ingress | budget: Budget(b),
    step: IxWalkStep,
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    trunc: &int >> _
): void =
    case+ step of
    | ~IxWalkDone() => ()
    | ~IxWalkDir(n, w) => (
            case+ budget_check(budget) of
            | BudgetExhausted() => let
                    val () = need_free(n)
                    val () = ix_walk_free(w)
                in
                    walk_cut(trunc)
                end
            | BudgetLeft() => walk_run(
                    pf | budget_spend(budget),
                    ix_walk_resume(w, ingress_answer(pf | n), ixf, ixp, trunc),
                    ixf,
                    ixp,
                    trunc
                )
        )
    | ~IxWalkStamps(ns, w) => (
            case+ budget_check(budget) of
            | BudgetExhausted() => let
                    val () = needs_free(ns)
                    val () = ix_walk_free(w)
                in
                    walk_cut(trunc)
                end
            | BudgetLeft() => walk_run(
                    pf | budget_spend(budget),
                    ix_walk_stamped(w, ingress_answer_all(pf | ns), ixf, ixp, trunc),
                    ixf,
                    ixp,
                    trunc
                )
        )

implement app_ix_walk_vault(pf | vault, ixf, ixp, trunc) =
    walk_run(pf | budget_make(IX_WALK_BUDGET), ix_walk_start(vault, ixf, ixp), ixf, ixp, trunc)

implement app_search_append_file(pf | path, tabs, pattern, file, text, metadata, jumps, rows) =
    case+ search_tab_text(path, tabs) of
    | ~Some_vt(source) => let
            val r = search_append_matches(source, path, pattern, file, text, metadata, jumps, rows)
            val () = buf_free(source)
            val () = buf_free(path)
        in
            r
        end
    | ~None_vt() => let
            val @(read, back) = answer_source_file_at(ingress_answer(pf | search_source_need(path)))
            val r = search_append_read(back, pattern, file, text, metadata, jumps, rows, read)
            val () = buf_free(back)
        in
            r
        end

(* Each resumption of the merge passes one file of a result. SearchStep carries no count of
   the files left (search_parallel.sats), so the merge spends a work budget; an exhausted
   budget ends the step as cut short, logged. *)
macdef MERGE_BUDGET = 1048576

fun step_run{b:nat} .<b>. (
    pf: !Ingress | budget: Budget(b),
    step: SearchStep,
    files: !IxFiles,
    paths: !Buf,
    tabs: !Tabs,
    pattern: !LiteralPattern,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &int >> _
): SearchMerged =
    case+ step of
    | ~SearchStepDone(merged) => merged
    | ~SearchStepRead(n, cursor, planned) => (
            case+ budget_check(budget) of
            | BudgetExhausted() => let
                    val () = need_free(n)
                    val () = search_merge_cursor_free(cursor)
                    val () = search_parallel_cancel()
                    val () = println!(
                        "event=search_parallel status=rejected reason=too_many_requests fallback=search_cut"
                    )
                in
                    @{files = 0, matched = 0, truncated = true, done = true}
                end
            | BudgetLeft() => step_run(
                    pf | budget_spend(budget),
                    search_parallel_resume(
                        cursor,
                        ingress_answer(pf | n),
                        planned,
                        files,
                        paths,
                        tabs,
                        pattern,
                        hits,
                        meta,
                        jumps,
                        rows
                    ),
                    files,
                    paths,
                    tabs,
                    pattern,
                    hits,
                    meta,
                    jumps,
                    rows
                )
        )

implement app_search_parallel_step(
    pf | files,
    paths,
    query,
    map,
    tabs,
    pattern,
    hits,
    meta,
    jumps,
    rows
) =
    step_run(
        pf | budget_make(MERGE_BUDGET),
        search_parallel_step(files, paths, query, map, tabs, pattern, hits, meta, jumps, rows),
        files,
        paths,
        tabs,
        pattern,
        hits,
        meta,
        jumps,
        rows
    )

(* ---- The whole search, waiting for the workers (was ui_search refresh_search) ---- *)

fun refresh_files{n,k,i:nat | i + k <= n; n <= SZ_MAX} .<k>. (
    pf: !Ingress | left: int(k),
    files: !IxFilesOf(n),
    paths: !Buf,
    pattern: !LiteralPattern,
    tabs: !Tabs,
    file: int(i),
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &int >> _
): void =
    if left = 0 then
        ()
    else if ige(rows, SEARCH_RESULT_LIMIT) then
        ()
    else let
        val off = ix_file_get(files, file, IX_F_PATHOFF)
        val length = ix_file_get(files, file, IX_F_PATHLEN)
        (* the catalog row's length is a plain I32 word (ix_store.sats): no bound proves + 1 *)
        var path = buf_make(iadd(length, 1))
        val () = buffer_append_sized(path, paths, off, length)
        val result = app_search_append_file(pf | path, tabs, pattern, file, hits, meta, jumps, rows)
    in
        refresh_files(pf | left - 1, files, paths, pattern, tabs, file + 1, hits, meta, jumps, rows)
    end

macdef SEARCH_PARALLEL_POLL_MICROSECONDS = 50
macdef SEARCH_PARALLEL_POLL_LIMIT = 2000000

(* Waits for the workers (bounded: about 100 s), merging as chunks finish. *)
fun refresh_parallel{n:nat} .<n>. (
    pf: !Ingress | left: int(n),
    files: !IxFiles,
    paths: !Buf,
    query: !Buf,
    map: !Buf,
    tabs: !Tabs,
    pattern: !LiteralPattern,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &int >> _
): void =
    if left = 0 then
        search_parallel_cancel()
    else let
        val step = app_search_parallel_step(
            pf | files,
            paths,
            query,
            map,
            tabs,
            pattern,
            hits,
            meta,
            jumps,
            rows
        )
    in
        if step.done then
            ()
        else let
            val () =
                answer_paused(ingress_answer(pf | NeedPause(SEARCH_PARALLEL_POLL_MICROSECONDS)))
        in
            refresh_parallel(
                pf | left - 1,
                files,
                paths,
                query,
                map,
                tabs,
                pattern,
                hits,
                meta,
                jumps,
                rows
            )
        end
    end

fun settle{n:nat} .<n>. (pf: !Ingress | left: int(n)): void =
    if left = 0 then
        ()
    else if ile(search_inflight(), 0) then
        ()
    else let
        val () = search_parallel_settle()
        val () = answer_paused(ingress_answer(pf | NeedPause(SEARCH_PARALLEL_POLL_MICROSECONDS)))
    in
        settle(pf | left - 1)
    end

fun refresh_all{nf:nat}(
    pf: !Ingress | files: !IxFilesOf(nf),
    paths: !Buf,
    query: !Buf,
    tabs: !Tabs,
    pattern: !LiteralPattern,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &int >> _
): void =
    if search_parallel_available() then let
        var map = buf_make(0)
        val () = search_case_map_path((workspace_text_location(pf | )).generated, map)
        val () = search_parallel_begin(files)
        val () = refresh_parallel(
            pf | SEARCH_PARALLEL_POLL_LIMIT,
            files,
            paths,
            query,
            map,
            tabs,
            pattern,
            hits,
            meta,
            jumps,
            rows
        )
        (* A run cut short by the row limit still has chunks on workers: wait for
       them so this call returns with nothing of its own left in flight. *)
        val () = settle(pf | SEARCH_PARALLEL_POLL_LIMIT)
    in
        buf_free(map)
    end else
        refresh_files(
            pf | ix_file_count(files),
            files,
            paths,
            pattern,
            tabs,
            0,
            hits,
            meta,
            jumps,
            rows
        )

fun refresh_pattern(
    pf: !Ingress | pattern: LiteralPattern,
    query: !Buf,
    vault: !Buf,
    hits: &Buf >> _,
    meta: &Buf >> _,
    rows: &int >> _
): void = let
    var files: IxFiles = ix_files_make()
    var paths = buf_make(0)
    var jumps = buf_make(0)
    var truncated: int = 0
    val () = app_ix_walk_vault(pf | vault, files, paths, truncated)
    val tabs = TNil()
    val () = refresh_all(pf | files, paths, query, tabs, pattern, hits, meta, jumps, rows)
    val () = tabs_free(tabs)
    val () = literal_pattern_free(pattern)
    val () = ix_files_free(files)
    val () = buf_free(paths)
in
    buf_free(jumps)
end

implement app_refresh_search(pf | vault, q, hits, meta, rows) = let
    val () = buffer_clear(hits)
    val () = buffer_clear(meta)
    val () = rows := 0
in
    if ieq(buf_len(q), 0) then
        ()
    else
        case+ app_literal_pattern_default(pf | q) of
        | ~None_vt() => ()
        | ~Some_vt(pattern) => refresh_pattern(pf | pattern, q, vault, hits, meta, rows)
end

(* ---- The indexed search ---- *)

(* Every request is a distinct catalog file, so the catalog size bounds the loop; IxMatch does
   not carry the files left (ix_match.sats), so the loop spends a budget of that many steps. *)
fun match_run{b:nat} .<b>. (
    pf: !Ingress | budget: Budget(b),
    step: IxMatch,
    tabs: !Tabs,
    ixf: !IxFiles,
    ixp: !Buf,
    ixb: &Buf >> _,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjump: &Buf >> _,
    hn: &int >> _,
    nfiles_hit: &int >> _,
    is_partial: &int >> _
): void =
    case+ step of
    | ~IxMatchDone(run) => ix_match_free(run)
    | ~IxMatchAsk(n, run) => (
            case+ budget_check(budget) of
            | BudgetExhausted() => let
                    val () = need_free(n)
                    val () = ix_match_free(run)
                in
                    is_partial := 1
                end
            | BudgetLeft() => let
                    val run2 = ix_match_answer(
                        run,
                        ingress_answer(pf | n),
                        ixf,
                        ixp,
                        hits,
                        hmeta,
                        hjump,
                        hn,
                        nfiles_hit
                    )
                in
                    match_run(
                        pf | budget_spend(budget),
                        ix_match_next(
                            run2,
                            tabs,
                            ixf,
                            ixp,
                            ixb,
                            hits,
                            hmeta,
                            hjump,
                            hn,
                            nfiles_hit,
                            is_partial
                        ),
                        tabs,
                        ixf,
                        ixp,
                        ixb,
                        hits,
                        hmeta,
                        hjump,
                        hn,
                        nfiles_hit,
                        is_partial
                    )
                end
        )

implement app_ix_match_search(
    pf | q,
    tabs,
    ixf,
    ixp,
    ixb,
    hits,
    hmeta,
    hjump,
    hn,
    nfiles_hit,
    is_partial
) = let
    val steps = ix_file_count(ixf)
    val step = ix_match_next(
        ix_match_start(q),
        tabs,
        ixf,
        ixp,
        ixb,
        hits,
        hmeta,
        hjump,
        hn,
        nfiles_hit,
        is_partial
    )
in
    match_run(
        pf | budget_make(steps),
        step,
        tabs,
        ixf,
        ixp,
        ixb,
        hits,
        hmeta,
        hjump,
        hn,
        nfiles_hit,
        is_partial
    )
end

fun search_match_check(pf: !Ingress | root: string): bool = let
    val path = selftest_fixture_path(root, "test_match.md")
    val text = "# Proje\nBu belgede #onemli etiket ve [[Notlar]] var.\nAyrica İSTANBUL sehri.\n"
    var body = buf_make(128)
    val () = buffer_append_string(body, text)
    (* the fixture write is not checked: the index below is built from the same text *)
    val wrote =
        answer_written(ingress_answer(pf | NeedWrite(WriteFile(), need_path_of(path), body)))
    var ixf: IxFiles = ix_files_make()
    var ixs = buf_make(64)
    var ixp = buf_make(64)
    var ixb = buf_make(256)
    val () = ix_test_index(path, text, ixf, ixs, ixp, ixb)
    var hits = buf_make(64)
    var hmeta = buf_make(64)
    var hjump = buf_make(64)
    var q = buf_make(16)
    val () = buffer_append_string(q, "ıstanbul")
    var hn: int = 0
    var nfiles: int = 0
    var partial: int = 0
    val tabs = TNil()
    val () =
        app_ix_match_search(pf | q, tabs, ixf, ixp, ixb, hits, hmeta, hjump, hn, nfiles, partial)
    val ok = igt(hn, 0)
    val () = (tabs_free(tabs); buf_free(path); ix_files_free(ixf); buf_free(ixs); buf_free(ixp))
    val () = (buf_free(ixb); buf_free(hits); buf_free(hmeta); buf_free(hjump); buf_free(q))
in
    if wrote then ok else ok
end

implement app_ix_selftest(pf | root) =
    if ieq(ix_selftest(), 1) andalso search_match_check(pf | root) then
        1
    else
        0
