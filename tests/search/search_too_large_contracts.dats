#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "ui_workspace/application/search_effects.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
staload "search/ix_store.sats"
staload "search/literal/literal_search.sats"
staload "search/parallel/search_parallel.sats"
staload "search/results/search_results.sats"

(* A note open in a tab may be larger than a source the search reads: nothing in it is searched, the
   search ends as cut short, and the shell writes one line a search (the cmake test counts them). *)

macdef PAUSE_MICROSECONDS = 50
macdef PAUSES = 200000

fn bytes(text: string): Buf = let
    var b = buf_make(0)
    val () = buffer_append_string(b, text)
in
    b
end

fun fill{n:nat} .<n>. (b: &Buf >> _, left: int(n)): void =
    if left = 0 then
        ()
    else let
        val () = buf_push(b, 97)
    in
        fill(b, left - 1)
    end

fn letters{n:nat | n <= 16777217}(n: int(n)): Buf = let
    var b = buf_make(n)
    val () = fill(b, n)
in
    b
end

fn is_too_large(cut: SearchCut): bool =
    case+ cut of
    | SearchWhole() => false
    | SearchCutShort() => false
    | SearchSourceTooLarge() => true

(* The last size that is searched, and the first that is not. *)
fn collected{n:nat | n <= 16777217}(
    pattern: !LiteralPattern,
    size: int(n),
    searched: bool
): int = let
    val source = letters(size)
    var ranges = buf_make(0)
    val found = literal_collect(pattern, source, ranges, 2)
    val () = buf_free(source)
    val () = buf_free(ranges)
in
    case+ found.source of
    | LiteralSearched() =>
        if searched andalso ieq(found.count, 2) then
            0
        else
            1
    | LiteralSourceTooLarge() =>
        if searched orelse ine(found.count, 0) then
            1
        else
            0
end

fn note_load(d: &Doc >> Doc, name: string, b: Buf): void =
    case+ doc_note_admit(b) of
    | ~NoteAdmitted(note) => doc_load_note(d, name, note)
    | ~NoteInvalidUtf8() => ()

fn tab_of(name: string): Tabs = let
    var d: Doc = doc_open()
    val () = note_load(d, name, letters(LITERAL_SOURCE_LIMIT_BYTES + 1))
in
    TCons(d, bytes(name), bytes(name), 0LL, TNil())
end

fn one_by_one(pf: !Ingress | pattern: !LiteralPattern, tabs: !Tabs, name: string): int = let
    var hits = buf_make(0)
    var meta = buf_make(0)
    var jumps = buf_make(0)
    var rows: SearchRows = 0
    val r = app_search_append_file(pf | bytes(name), tabs, pattern, 0, hits, meta, jumps, rows)
    val () = buf_free(hits)
    val () = buf_free(meta)
    val () = buf_free(jumps)
in
    if is_too_large(r.cut) andalso ieq(r.matches, 0) andalso ieq(rows, 0) then
        0
    else
        1
end

(* The steps of a run until it is done; 0 when some file was too large. *)
fun steps{n:nat} .<n>. (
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
    rows: &SearchRows >> _,
    errors: int
): int =
    if left = 0 then
        1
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
        val seen = (
            if step.truncated andalso ieq(step.too_large, 1) then
                0
            else
                errors
        ): int
    in
        if step.done then
            seen
        else let
            val () = answer_paused(ingress_answer(pf | NeedPause(PAUSE_MICROSECONDS)))
        in
            steps(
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
                rows,
                seen
            )
        end
    end

fn by_workers(
    pf: !Ingress | pattern: !LiteralPattern,
    query: !Buf,
    tabs: !Tabs,
    name: string
): int = let
    var files = ix_files_make()
    val paths = bytes(name)
    val map = bytes(argument_at(1))
    val length = buf_len(paths)
    (* why: the id of the only record *)
    val _ = ix_file_add(files, 0, length, SizeKnown(1))
    var hits = buf_make(0)
    var meta = buf_make(0)
    var jumps = buf_make(0)
    var rows: SearchRows = 0
    val () = app_search_begin(files)
    val errors =
        steps(pf | PAUSES, files, paths, query, map, tabs, pattern, hits, meta, jumps, rows, 1)
    val () = ix_files_free(files)
    val () = buf_free(paths)
    val () = buf_free(map)
    val () = buf_free(hits)
    val () = buf_free(meta)
    val () = buf_free(jumps)
in
    errors
end

fn cases(pf: !Ingress | pattern: LiteralPattern, query: !Buf): int = let
    val name = "/yok/büyük.md"
    val tabs = tab_of(name)
    val at_limit = collected(pattern, LITERAL_SOURCE_LIMIT_BYTES, true)
    val past_limit = collected(pattern, LITERAL_SOURCE_LIMIT_BYTES + 1, false)
    val () = println!("event=search_too_large search=one_by_one")
    val sequential = one_by_one(pf | pattern, tabs, name)
    val () = println!("event=search_too_large search=workers")
    val parallel = by_workers(pf | pattern, query, tabs, name)
    val () = pending_work_publish(tabs_free(tabs))
    val () = literal_pattern_free(pattern)
in
    at_limit + past_limit + sequential + parallel
end

fun main_with(pf: !Ingress | ): void = let
    val query = bytes("aa")
    val errors = (
        case+ app_literal_pattern(pf | query, argument_at(1)) of
        | ~None_vt() => 1
        | ~Some_vt(pattern) => cases(pf | pattern, query)
    ): int
    val () = buf_free(query)
in
    println!("event=search_too_large errors=", errors)
end

implement main0() = let
    val (pf | ()) = ingress_open()
    val () = main_with(pf | )
    prval () = ingress_close(pf)
in
    ()
end
