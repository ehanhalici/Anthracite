(* The shell side of the search's requests (search/: literal patterns, the catalog walk, file
   sources, the parallel merge, the indexed match): each request the search returns is
   answered through the door and handed back. The search decides what to read; these
   functions only run its requests. *)
staload "mem.sats"
staload "ingress/ingress.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "search/ix_store.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_results.sats"
staload "search/parallel/search_parallel.sats"

(* The pattern of query, compiled with the case map at map_path (none when it cannot be). *)
fun app_literal_pattern(pf: !Ingress | query: !Buf, map_path: string): Option_vt(LiteralPattern)
(* The same with the generated case map (ui_search search_case_map_path). *)
fun app_literal_pattern_default(pf: !Ingress | query: !Buf): Option_vt(LiteralPattern)
(* The search catalog of the vault (ix_build ix_walk_start); trunc is set when it was cut. *)
fun app_ix_walk_vault(
    pf: !Ingress | vault: !Buf,
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    trunc: &int >> _
): void
(* One file searched in its open tab's text, else in its source (the path is consumed). *)
fun app_search_append_file{n:nat}(
    pf: !Ingress | path: Buf,
    tabs: !TabList(n),
    pattern: !LiteralPattern,
    file: int,
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: &int >> _
): SearchAppendResult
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
    rows: &int >> _
): SearchMerged
(* A whole vault search, waiting for the workers (the selftest and the search contracts). *)
fun app_refresh_search(
    pf: !Ingress | vault: !Buf,
    q: !Buf,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hn: &int >> _
): void
(* The indexed search (ix_match), its notes read through the door. *)
fun app_ix_match_search(
    pf: !Ingress | q: !Buf,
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
): void
(* The search self test (ix_test), its fixture written through the door: 1 when every check passed. *)
fun app_ix_selftest(pf: !Ingress | fixture_root: string): [r:nat | r <= 1] int(r)
