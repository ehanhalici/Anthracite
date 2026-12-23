#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "os/cstr.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/search/ui_search.sats"
staload "search/ix_store.sats"
staload "search/ix_build.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_results.sats"
staload "search/parallel/search_parallel.sats"
staload "core_runtime/workers.sats"
staload "core_runtime/workspace_log.sats"
staload "core_runtime/work_publish.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "core_runtime/text_engine_startup.sats"
staload "ui_workspace/application/search_effects.sats"

implement app_literal_pattern(pf | query, map_path) =
    case+ literal_pattern_need(query, map_path) of
    | ~None_vt() => None_vt()
    | ~Some_vt(n) => let
            val @(pattern, case_map) = literal_pattern_from(query, ingress_answer(pf | n))
            val () = case_map_log(case_map)
        in
            pattern
        end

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

fun walk_cut(cover: &IxCover >> _): void = let
    val () = println!("event=ix_walk status=rejected reason=too_many_requests fallback=catalog_cut")
in
    cover := IxCoverCut()
end

implement is_catalog_cut(cover) =
    case+ cover of
    | IxCoverCut() => true
    | IxCoverWhole() => false

fun walk_run{b:nat} .<b>. (
    pf: !Ingress | budget: Budget(b),
    step: IxWalkStep,
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    cover: &IxCover >> _
): void =
    case+ step of
    | ~IxWalkDone() => ()
    | ~IxWalkDir(n, w) => (
            case+ budget_check(budget) of
            | BudgetExhausted() => let
                    val () = need_free(n)
                    val () = ix_walk_free(w)
                in
                    walk_cut(cover)
                end
            | BudgetLeft() => walk_run(
                    pf | budget_spend(budget),
                    ix_walk_resume(w, ingress_answer(pf | n), ixf, ixp, cover),
                    ixf,
                    ixp,
                    cover
                )
        )
    | ~IxWalkStamps(ns, w) =>
        case+ budget_check(budget) of
        | BudgetExhausted() => let
                val () = needs_free(ns)
                val () = ix_stamp_walk_free(w)
            in
                walk_cut(cover)
            end
        | BudgetLeft() => walk_run(
                pf | budget_spend(budget),
                ix_walk_stamped(w, ingress_answer_all(pf | ns), ixf, ixp, cover),
                ixf,
                ixp,
                cover
            )

implement app_ix_walk_vault(pf | vault, ixf, ixp) = let
    var cover: IxCover = IxCoverWhole()
    val () =
        walk_run(pf | budget_make(IX_WALK_BUDGET), ix_walk_start(vault, ixf, ixp), ixf, ixp, cover)
in
    cover
end

fun too_large_log{n:nat} .<n>. (files: int(n)): void =
    if files = 0 then
        ()
    else let
        val () = println!("event=literal_collect status=rejected reason=source_too_large")
    in
        too_large_log(files - 1)
    end

implement search_cut_log(cut) =
    case+ cut of
    | SearchWhole() => ()
    | SearchCutShort() => ()
    | SearchSourceTooLarge() => too_large_log(1)

implement app_search_append_file(pf | path, tabs, pattern, file, text, metadata, jumps, rows) =
    case+ search_tab_text(path, tabs) of
    | ~Some_vt(source) => let
            val r = search_append_matches(source, path, pattern, file, text, metadata, jumps, rows)
            val () = search_cut_log(r.cut)
            val () = buf_free(source)
            val () = buf_free(path)
        in
            r
        end
    | ~None_vt() => let
            val @(read, back) = answer_source_file_at(ingress_answer(pf | search_source_need(path)))
            val r = search_append_read(back, pattern, file, text, metadata, jumps, rows, read)
            val () = search_cut_log(r.cut)
            val () = buf_free(back)
        in
            r
        end

(* The files from record n - left on (the measure left) whose size is not known. *)
fun sizes_unknown_log{n,k:nat | k <= n; n <= SZ_MAX} .<k>. (
    files: !IxFilesOf(n),
    n: int(n),
    left: int(k)
): void =
    if left = 0 then
        ()
    else let
        val i = n - left
        val row = ix_file_row(files, i)
        val () =
            if row.size >= 0 then
                ()
            else
                println!(
                    "event=search_parallel status=rejected reason=negative_file_size file=",
                    i,
                    " value=-1"
                )
    in
        sizes_unknown_log(files, n, left - 1)
    end

(* The plan reads the sizes twice, to add them up and to cut the chunks: each unknown one is told
   once per reading. *)
implement app_search_begin(files) = let
    val () = search_parallel_begin(files)
    val n = ix_file_count(files)
    val () = sizes_unknown_log(files, n, n)
in
    sizes_unknown_log(files, n, n)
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
    rows: &SearchRows >> _
): SearchMerged =
    case+ step of
    | ~SearchStepDone(merged) => let
            val () = too_large_log(merged.too_large)
        in
            merged
        end
    | ~SearchStepRead(n, cursor, planned) =>
        case+ budget_check(budget) of
        | BudgetExhausted() => let
                val () = need_free(n)
                val () = too_large_log(search_merge_cursor_free(cursor))
                val () = search_parallel_cancel()
                val () = println!(
                    "event=search_parallel status=rejected reason=too_many_requests fallback=search_cut"
                )
            in
                @{files = 0, matched = 0, truncated = true, too_large = 0, done = true}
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

(* Catalog record i searched; one without a path in the catalog's text is a file that was not
   searched, which is told. *)
implement search_catalog_file(pf | files, paths, tabs, pattern, i, hits, meta, jumps, rows) = let
    val at = ix_file_row(files, i)
    var path = buffer_make_spare(at.path_length, 1, 1)
in
    case+ ix_file_path(files, paths, i, path) of
    | RangeCopied() => app_search_append_file(pf | path, tabs, pattern, i, hits, meta, jumps, rows)
    | RangeOutside() => let
            val () = buf_free(path)
            val () = println!("event=search_file status=rejected reason=broken_path file=", i)
        in
            @{matches = 0, cut = SearchCutShort()}
        end
end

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
    rows: &SearchRows >> _
): void =
    if left = 0 then
        ()
    else if rows >= SEARCH_RESULT_LIMIT then
        ()
    else let
        val result =
            search_catalog_file(pf | files, paths, tabs, pattern, file, hits, meta, jumps, rows)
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
    rows: &SearchRows >> _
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
    else if search_inflight() <= 0 then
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
    rows: &SearchRows >> _
): void =
    if search_parallel_available() then let
        var map = buf_make(0)
        val () = search_case_map_path((workspace_text_location(pf | )).generated, map)
        val () = app_search_begin(files)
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
    rows: &SearchRows >> _
): void = let
    var files: IxFiles = ix_files_make()
    var paths = buf_make(0)
    var jumps = buf_make(0)
    (* why: a cut catalog is searched as it is *)
    val _ = app_ix_walk_vault(pf | vault, files, paths)
    val tabs = TNil()
    val () = refresh_all(pf | files, paths, query, tabs, pattern, hits, meta, jumps, rows)
    val () = pending_work_publish(tabs_free(tabs))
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
    if buf_len(q) = 0 then
        ()
    else
        case+ app_literal_pattern_default(pf | q) of
        | ~None_vt() => ()
        | ~Some_vt(pattern) => refresh_pattern(pf | pattern, q, vault, hits, meta, rows)
end
