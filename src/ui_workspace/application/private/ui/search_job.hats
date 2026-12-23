implement search_job_clear(s) = let
    val () =
        if search_active() then
            search_parallel_cancel()
        else
            ()
    val old = s.search_pattern
    val () = s.search_pattern := None_vt()
    val () = literal_pattern_release(old)
    val () = s.search_state := SEARCH_IDLE
    val () = s.search_cursor := 0
    val () = s.search_skipped := false
in
    ()
end

fun search_doc_stamp{n,i:nat} .<n>. (tabs: !TabList(n), index: int(i)): SearchDocumentStamp =
    case+ tabs of
    | TNil() => @{document = the_null_ptr, generation = ~1}
    | TCons(doc, path, title, scroll, rest) =>
        if index = 0 then
            @{document = doc_identity(doc), generation = doc_parse_generation(doc)}
        else
            search_doc_stamp(rest, arith_sub(index, 1))

(* A negative index names no tab: the stamp of no document. *)
fun search_doc_stamp_of(tabs: !Tabs, index: TabIx): SearchDocumentStamp =
    if index >= 0 then
        search_doc_stamp(tabs, index)
    else
        @{document = the_null_ptr, generation = ~1}

fun search_results_clear(s: &App_record >> _): void = let
    val () = buffer_clear(s.hits)
    val () = buffer_clear(s.hmeta)
    val () = buffer_clear(s.hjump)
    val () = buf_zero(s.ixq)
    val () = s.hn := 0
    val () = s.hscroll := 0
in
    s.selected_search_row := ~1
end

fun search_catalog_list(pf: !Ingress | s: &App_record >> _): void = let
    val () = ix_files_clear(s.ixf)
    val () = buffer_clear(s.ixp)
    val reach = app_ix_walk_vault(pf | s.vault, s.ixf, s.ixp)
    val () = s.search_skipped := is_catalog_cut(reach)
in
    s.search_catalog := (
        if is_catalog_cut(reach) then
            CatalogCut
        else
            CatalogWhole
    )
end

(* The vault's files for a new query: listed again unless the watcher tells of every change and has
   told of none since they were (external_apply). It leaves out the dot names the listing leaves
   out, and the text of a note is read when it is searched. *)
fun search_catalog_prepare(pf: !Ingress | s: &App_record >> _): void =
    if ingress_watch_complete(s.watch) then
        case+ s.search_catalog of
        | CatalogStale() => search_catalog_list(pf | s)
        | CatalogWhole() => s.search_skipped := false
        | CatalogCut() => s.search_skipped := true
    else
        search_catalog_list(pf | s)

fun search_job_begin(pf: !Ingress | s: &App_record >> _): void = let
    val () = search_job_clear(s)
    val () = search_results_clear(s)
    val () = s.search_document := pane_of(s.focus, s.active, s.righti)
    val () = s.search_source := search_doc_stamp_of(s.tabs, s.search_document)
in
    if buf_len(s.query) = 0 then
        ()
    else
        case+ app_literal_pattern_default(pf | s.query) of
        | ~None_vt() => s.search_state := SEARCH_UNAVAILABLE
        | ~Some_vt(pattern) => let
                val old = s.search_pattern
                val () = s.search_pattern := Some_vt(pattern)
                val () = literal_pattern_release(old)
                val () =
                    if is_scope_vault(s.scope) then
                        search_catalog_prepare(pf | s)
                    else
                        ()
                (* Vault scope with workers: every catalog chunk is queued now and merged
       in catalog order as workers finish (search_parallel_frame). *)
                val () =
                    if is_scope_vault(s.scope) andalso search_parallel_available() then
                        app_search_begin(s.ixf)
                    else
                        ()
            in
                s.search_state := SEARCH_RUNNING
            end
end

(* The document of tab index. *)
fun append_search_document{n,i:nat} .<n>. (
    tabs: !TabList(n),
    index: int(i),
    pattern: !LiteralPattern,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _
): SearchAppendResult =
    case+ tabs of
    | TNil() => @{matches = 0, cut = SearchWhole()}
    | TCons(doc, path, title, scroll, rest) =>
        if index > 0 then
            append_search_document(rest, arith_sub(index, 1), pattern, hits, meta, jumps, rows)
        else let
            var source: Buf = buf_make(doc_text_len(doc))
            val length = doc_text_len(doc)
            val copied = doc_slice_buf(doc, 0, length, source, length)
            val () = buf_extend(source, copied)
            val result = search_append_matches(source, path, pattern, 0, hits, meta, jumps, rows)
            val () = search_cut_log(result.cut)
            val () = buf_free(source)
        in
            result
        end

(* The cursor is a record id: a record the catalog does not hold is a file that was not
   searched (truncated, so the run ends as partial). *)
fun append_search_file{n:nat}(
    pf: !Ingress | files: !IxFilesOf(n),
    paths: !Buf,
    tabs: !Tabs,
    pattern: !LiteralPattern,
    file: Sz,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _
): SearchAppendResult =
    case+ ix_file_ix(files, file) of
    | ~Some_vt(i) => let
            val at = ix_file_row(files, i)
            var path = buffer_make_spare(at.path_length, 1, 1)
            val () = buffer_append_sized(path, paths, at.path_offset, at.path_length)
            val result =
                app_search_append_file(pf | path, tabs, pattern, file, hits, meta, jumps, rows)
        in
            result
        end
    | ~None_vt() => @{matches = 0, cut = SearchCutShort()}

fun search_with_pattern{b:bool}(
    pf: !Ingress | slot: !option_vt(LiteralPattern, b),
    scope: SearchScope,
    document: TabIx,
    file: Sz,
    files: !IxFiles,
    paths: !Buf,
    tabs: !Tabs,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _
): SearchAppendResult =
    case+ slot of
    | None_vt() => @{matches = 0, cut = SearchCutShort()}
    | Some_vt(pattern) =>
        if is_scope_document(scope) then let
            val index = (if document >= 0 then document else 0): intGte(0)
        in
            append_search_document(tabs, index, pattern, hits, meta, jumps, rows)
        end else
            append_search_file(pf | files, paths, tabs, pattern, file, hits, meta, jumps, rows)

(* The cursor after files more records.
   clamp: the catalog holds fewer records than Sz counts, so no search reaches the end. *)
fun search_cursor_after(cursor: Sz, files: Nat): Sz =
    if files <= SZ_MAX_VALUE - cursor then
        cursor + files
    else
        SZ_MAX_VALUE

fun search_process_one(pf: !Ingress | s: &App_record >> _): void = let
    val result = search_with_pattern(
        pf | s.search_pattern,
        s.scope,
        s.search_document,
        s.search_cursor,
        s.ixf,
        s.ixp,
        s.tabs,
        s.hits,
        s.hmeta,
        s.hjump,
        s.hn
    )
    val () =
        if is_search_cut(result.cut) then
            s.search_skipped := true
        else
            ()
in
    s.search_cursor := search_cursor_after(s.search_cursor, 1)
end

fun search_total(s: &App_record >> _): Nat =
    if is_scope_document(s.scope) then
        1
    else
        ix_file_total(s.ixf)

fun search_drain{n:nat} .<n>. (
    pf: !Ingress | left: int(n),
    s: &App_record >> _,
    deadline: Deadline
): void =
    if left = 0 then
        ()
    else let
        val total = search_total(s)
    in
        if s.search_cursor >= total orelse s.hn >= SEARCH_RESULT_LIMIT then
            s.search_state := (
                if s.search_skipped orelse s.hn >= SEARCH_RESULT_LIMIT then
                    SEARCH_PARTIAL
                else
                    SEARCH_IDLE
            )
        else if ingress_now(pf | ) >= deadline then
            ()
        else let
            val () = search_process_one(pf | s)
        in
            search_drain(pf | left - 1, s, deadline)
        end
    end

fun search_refresh_document(pf: !Ingress | s: &App_record >> _): void =
    if not(is_scope_document(s.scope) andalso buf_len(s.query) > 0) then
        ()
    else let
        val index = pane_of(s.focus, s.active, s.righti)
        val current = search_doc_stamp_of(s.tabs, index)
        val changed =
            current.document <> s.search_source.document
                orelse current.generation <> s.search_source.generation
    in
        if changed then search_job_begin(pf | s) else ()
    end

fun search_parallel_with{b:bool}(
    pf: !Ingress | slot: !option_vt(LiteralPattern, b),
    files: !IxFiles,
    paths: !Buf,
    query: !Buf,
    map: !Buf,
    tabs: !Tabs,
    hits: &Buf >> _,
    meta: &Buf >> _,
    jumps: &Buf >> _,
    rows: &SearchRows >> _
): SearchMerged =
    case+ slot of
    | None_vt() => let
            val () = search_parallel_cancel()
        in
            @{files = 0, matched = 0, truncated = true, too_large = 0, done = true}
        end
    | Some_vt(pattern) => app_search_parallel_step(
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

(* One frame of a parallel vault search: merge what workers finished. *)
fun search_parallel_frame(pf: !Ingress | s: &App_record >> _): void = let
    var map = buf_make(0)
    val () = search_case_map_path((workspace_text_location(pf | )).generated, map)
    val step = search_parallel_with(
        pf | s.search_pattern,
        s.ixf,
        s.ixp,
        s.query,
        map,
        s.tabs,
        s.hits,
        s.hmeta,
        s.hjump,
        s.hn
    )
    val () = buf_free(map)
    val () = s.search_cursor := search_cursor_after(s.search_cursor, step.files)
    val () =
        if step.truncated then
            s.search_skipped := true
        else
            ()
in
    if step.done then
        s.search_state := (
            if s.search_skipped orelse s.hn >= SEARCH_RESULT_LIMIT then
                SEARCH_PARTIAL
            else
                SEARCH_IDLE
        )
    else
        ()
end

fun search_job_step(pf: !Ingress | s: &App_record >> _): void =
    if is_side_search(s.side) then let
        val () = search_refresh_document(pf | s)
    in
        if not(is_search_running(s.search_state)) then
            ()
        else if is_scope_vault(s.scope) andalso search_active() then
            search_parallel_frame(pf | s)
        else
            search_drain(pf | MAX_INDEX_FILES + 1, s, ingress_now(pf | ) + SEARCH_WORK_BUDGET_NS)
    end else
        ()
