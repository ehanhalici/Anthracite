(* A range kept apart from its text (RangeCopy of ui_common.sats): the ranges its text holds are
   copied, any other takes nothing and is told to the caller, by every reader of a stored range. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "./../support/test_errors.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "os/cstr.sats"
staload "os/process.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_results.sats"
staload "search/results/search_file_cache.sats"
staload "search/parallel/search_parallel.sats"
staload "ui_workspace/application/search_effects.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/search/ui_search.sats"

fun bytes(text: string): Buf = let
    var b = buf_make(0)
    val () = buffer_append_string(b, text)
in
    b
end

fun told(name: string, ok: bool): Nat = let
    val () =
        if ok then
            ()
        else
            println!("event=stored_range_case status=failed name=", name)
in
    test_miss(ok)
end

(* b holds want and is released. *)
fun was(b: Buf, want: string): bool = let
    val same = cstr_same(buffer_c_string(b), want)
    val () = buf_free(b)
in
    same
end

fun copied(r: RangeCopy): bool =
    case+ r of
    | RangeCopied() => true
    | RangeOutside() => false

(* The text is "abcdef" with "xyz" beyond its length: bytes of the buffer, none of the text. *)
fun text_with_rest(): Buf = let
    val b = bytes("abcdefxyz")
    val () = buf_truncate(b, 6)
in
    b
end

fun sized{o,l:int}(name: string, off: int(o), len: int(l), held: bool, want: string): Nat = let
    val text = text_with_rest()
    var dst = bytes("<")
    val r = copied(buffer_append_sized(dst, text, off, len))
    val () = buf_free(text)
    val same = was(dst, want)
in
    told(name, (if held then r else not(r)) andalso same)
end

fun rest(name: string, i: Nat, want: string): Nat = let
    val text = text_with_rest()
    var dst = bytes("<")
    val () = buffer_append_rest(dst, text, i)
    val () = buf_free(text)
in
    told(name, was(dst, want))
end

fun ranges(): Nat =
    sized("whole", 0, 6, true, "<abcdef")
        + sized("middle", 2, 3, true, "<cde")
        + sized("last", 5, 1, true, "<f")
        + sized("empty_at_end", 6, 0, true, "<")
        + sized("one_past_the_end", 0, 7, false, "<")
        + sized("beyond_the_length", 6, 3, false, "<")
        + sized("far_offset", SZ_MAX_VALUE, 1, false, "<")
        + sized("far_length", 1, 2147483647, false, "<")
        + sized("negative_offset", ~1, 2, false, "<")
        + sized("negative_length", 2, ~1, false, "<")
        + rest("rest_whole", 0, "<abcdef")
        + rest("rest_middle", 4, "<ef")
        + rest("rest_at_end", 6, "<")
        + rest("rest_past_the_end", 7, "<")

(* ---- the paths ---- *)
fun names(path: string, dir: string, base: string): Nat = let
    val p = bytes(path)
    var d = bytes("old")
    var b = bytes("old")
    val () = dirname_of(p, d)
    val () = base_name(p, b)
    val () = buf_free(p)
    val dir_ok = was(d, dir)
    val base_ok = was(b, base)
in
    told(path, dir_ok andalso base_ok)
end

fun words4(b: &Buf >> _, w0: int, w1: int, w2: int, w3: int): void = let
    val n = buf_len(b)
    val () = buf_extend(b, arith_add(n, 16))
    val () = buf_index_var(b)
    val () = bufn_reserve(b, 16)
    val () = bufn_set32(b, 0, airlock_int(w0))
    val () = bufn_set32(b, 1, airlock_int(w1))
    val () = bufn_set32(b, 2, airlock_int(w2))
    val () = bufn_set32(b, 3, airlock_int(w3))
in
    buf_unindex_var(b)
end

datatype PathWanted =
    | WantRead
    | WantNone
    | WantBroken

fun row(name: string, at: MetaRow, off: int, len: int, wanted: PathWanted, want: string): Nat = let
    val text = text_with_rest()
    var meta = buf_make(16)
    val () = words4(meta, 0, 0, off, len)
    var dst = bytes("old")
    val r = row_path(text, meta, at, dst)
    val as_wanted =
        case+ r of
        | RowPathRead() => (
                case+ wanted of
                  WantRead() => true
                | WantNone() => false
                | WantBroken() => false
            )
        | RowPathNone() => (
                case+ wanted of
                  WantRead() => false
                | WantNone() => true
                | WantBroken() => false
            )
        | RowPathBroken() => (
                case+ wanted of
                  WantRead() => false
                | WantNone() => false
                | WantBroken() => true
            )
    val () = buf_free(text)
    val () = buf_free(meta)
    val same = was(dst, want)
in
    told(name, as_wanted andalso same)
end

(* The path of a hit, whose header row has match ~1: false, with nothing copied, for a broken one. *)
fun hit(name: string, off: int, len: int, held: bool, want: string): Nat = let
    val text = text_with_rest()
    var meta = buf_make(16)
    val () = words4(meta, ~1, off, len, 1)
    var dst = bytes("old")
    val r = find_hit_file(meta, text, 0, dst)
    val () = buf_free(text)
    val () = buf_free(meta)
    val same = was(dst, want)
in
    told(name, (if held then r else not(r)) andalso same)
end

fun paths(): Nat =
    names("a/b/c.md", "a/b", "c.md")
        + names("c.md", "", "c.md")
        + names("/c.md", "", "c.md")
        + names("a/", "a", "")
        + names("", "", "")
        + row("row_read", 0, 1, 2, WantRead(), "bc")
        + row("row_missing", 1, 1, 2, WantNone(), "")
        + row("row_unselected", ~1, 1, 2, WantNone(), "")
        + row("row_past_the_text", 0, 5, 2, WantBroken(), "")
        + row("row_negative", 0, ~4, 2, WantBroken(), "")
        + hit("hit_read", 1, 3, true, "bcd")
        + hit("hit_past_the_text", 4, 5, false, "")
        + hit("hit_negative", 1, ~3, false, "")

(* ---- a search job whose records name no path ---- *)
fun unsearched{l:addr}{n,i:nat | i < n}(done: !arrayptr(SearchDone, l, n), i: int(i)): bool =
    (arrayptr_get_at_gint<SearchDone>(done, i)).rows = ~1

fun result_unsearched(result: SearchResult): bool = let
    val+ ~SearchResult(stamp, text, store, done, count) = result
    val () = buf_free(text)
    val () = search_store_free(store)
    val ok = (
        if count >= 2 then
            unsearched(done, 0) andalso unsearched(done, 1)
        else
            false
    ): bool
    val () = mem_array_free<SearchDone>(done, i2sz(count))
in
    ok
end

(* A file whose source the run asked for, searched as the worker does it. *)
fun file_searched{b:bool}{r:pos}(
    pf: !Ingress | slot: !option_vt(LiteralPattern, b),
    need: Need(nk_source),
    run: SearchRun(r)
): SearchRun(r - 1) = let
    var cache: FileCache = search_file_cache_make()
    val step = search_job_stamped(slot, cache, run, ingress_answer(pf | need))
    val left = (
        case+ step of
        | ~SearchFileDone(next) => next
        | ~SearchFileRead(read, stamp, next) =>
            search_job_read(slot, cache, next, stamp, ingress_answer(pf | read))
    ): SearchRun(r - 1)
    val () = search_file_cache_free(cache)
in
    left
end

(* The run passes both records without a request. *)
fun passes{b:bool}{r:nat} .<r>. (
    pf: !Ingress | slot: !option_vt(LiteralPattern, b),
    run: SearchRun(r),
    passed: int
): bool =
    case+ search_job_next(slot, run) of
    | ~SearchNextDone(result) => result_unsearched(result) andalso ieq(passed, 2)
    | ~SearchNextPassed(left) => passes(pf | slot, left, passed + 1)
    | ~SearchNextFile(need, left) => passes(pf | slot, file_searched(pf | slot, need, left), passed)

fun job_passes(pf: !Ingress | pattern: LiteralPattern): bool = let
    val records =
        mem_array_make_elt<SearchJobFile>(i2sz(2), @{file = 0, path_offset = 4, path_length = 9})
    val job =
        SearchJob(@{generation = 1, chunk = 0}, bytes("q"), bytes(""), bytes("a.md"), records, 2)
    val slot = Some_vt(pattern)
    val ok = passes(pf | slot, search_job_start(job), 0)
    val () = literal_pattern_release(slot)
in
    ok
end

fun jobs(pf: !Ingress | ): Nat = let
    val q = bytes("q")
    val made = app_literal_pattern(pf | q, argument_at(1))
    val () = buf_free(q)
in
    case+ made of
    | ~None_vt() => told("pattern", false)
    | ~Some_vt(pattern) => told("job_passes_broken_records", job_passes(pf | pattern))
end

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    val errors = ranges() + paths() + jobs(pf | )
    val balanced = ieq(before, mem_live())
    prval () = ingress_close(pf)
    val () = println!("event=stored_range_contracts errors=", errors, " balanced=", balanced)
in
    if igt(errors, 0) orelse not(balanced) then
        exit(1)
    else
        ()
end
