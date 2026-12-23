(* The shell side of the search's requests (search/: literal patterns, the catalog walk, file
   sources, the parallel merge): each request the search returns is
   answered through the door and handed back. The search decides what to read; these
   functions only run its requests. *)
staload "mem.sats"
staload "ingress/ingress.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "search/ix_store.sats"
staload "search/ix_build.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_results.sats"
staload "search/parallel/search_parallel.sats"

(* The pattern of query, compiled with the case map at map_path (none when it cannot be). *)
fun app_literal_pattern(pf: !Ingress | query: !Buf, map_path: string): Option_vt(LiteralPattern)
(* The same with the generated case map (ui_search search_case_map_path). *)
fun app_literal_pattern_default(pf: !Ingress | query: !Buf): Option_vt(LiteralPattern)

(* Whether the walk left notes of the vault out of the catalog (a directory too long or too deep, a
   table that is full, too many requests). *)
fun is_catalog_cut(cover: IxCover):<> bool
(* The search catalog of the vault (ix_build ix_walk_start) and whether it holds every note. *)
fun app_ix_walk_vault(pf: !Ingress | vault: !Buf, ixf: &IxFiles >> _, ixp: &Buf >> _): IxCover
(* The line of a file whose source was too large to search; nothing for the other cuts. *)
fun search_cut_log(cut: SearchCut): void
(* One file searched in its open tab's text, else in its source (the path is consumed). *)
fun app_search_append_file{n:nat}(
    pf: !Ingress | path: Buf,
    tabs: !TabList(n),
    pattern: !LiteralPattern,
    file: Nat,
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _
): SearchAppendResult
(* Catalog record i searched (app_search_append_file). *)
fun search_catalog_file{n,k:nat}{i:nat | i < k}(
    pf: !Ingress | files: !IxFilesOf(k),
    paths: !Buf,
    tabs: !TabList(n),
    pattern: !LiteralPattern,
    i: int(i),
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _
): SearchAppendResult
(* Starts a parallel search over files (search_parallel_begin), the sizes it does not know logged. *)
fun app_search_begin(files: !IxFiles): void
(* One step of a parallel search (search_parallel_step), its requests answered. *)
fun app_search_parallel_step(
    pf: !Ingress | files: !IxFiles,
    paths: !Buf,
    query: !Buf,
    case_map: !Buf,
    tabs: !Tabs,
    pattern: !LiteralPattern,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _
): SearchMerged
(* A whole vault search, waiting for the workers (the selftest and the search contracts). *)
fun app_refresh_search(
    pf: !Ingress | vault: !Buf,
    q: !Buf,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hn: &natLte(200) >> _
): void
