(* Closed-tab document cache (ClosedDocs, ui_tab.sats):
   - reopening an unchanged file after closing its tab loads nothing and
     returns the kept document (same identity, same text);
   - a file changed on disk after closing is loaded again;
   - a note that takes the tab of another (an open at that tab) puts the document it replaces into
     the store, and opening the first one there again finds it, at the same place;
   - ANTHRACITE_TAB_CACHE=0 keeps nothing;
   - a trim keeps an entry whose bytes just fit and drops it one byte below;
   - clearing the cache frees everything (main-thread live bytes balance).
   Also the two tab operations that count bytes within a line: the line prefix and the jump. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "airlock.sats"
staload "mem.sats"
#include "support/test_nat.hats"
staload "flag.sats"
staload "os/files.sats"
staload "os/process.sats"
#include "support/test_files.hats"
staload "os/cstr.sats"
staload "os/diag.sats"
staload "os/selftest_fixture.sats"
staload "data_ast/document/doc.sats"
staload "foundation/work_tally.sats"
staload "core_runtime/work_publish.sats"
staload "core_runtime/performance.sats"
staload "ui_workspace/common/ui_common.sats"
staload "effect/need.sats"
staload "core_runtime/document_log.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "support/test_os_airlock.sats"
staload "ingress/ingress.sats"

(* The shell's side of the tab list's requests (as src/ui_workspace/application/private/ui/
   tab_effects.hats runs them): each request answered through the door. *)
(* The tab list after a put; these contracts read a refusal off the tab count. *)
fun tabs_of(r: TabsPut): Tabs =
    case+ r of
    | ~TabsPutDone(ts) => ts
    | ~TabsPutReplaced(ts, doc, path) => let
            val () = pending_work_publish(doc_free(doc))
            val () = buf_free(path)
        in
            ts
        end
    | ~TabsPutNone(ts, left) => let
            val () = pending_work_publish(left)
        in
            ts
        end
    | ~TabsPutFull(ts, left) => let
            val () = pending_work_publish(left)
        in
            ts
        end

(* The same for an open with a store: the document whose tab another note took is kept. *)
fun tabs_of_kept(pf: !Ingress | r: TabsPut, kept: &ClosedDocs >> _): Tabs =
    case+ r of
    | ~TabsPutReplaced(ts, doc, path) => let
            val stamp = ingress_answer(pf | NeedStamp(need_path_of(path)))
            val () = pending_work_publish(closed_docs_keep(kept, doc, path, stamp))
            val () = buf_free(path)
        in
            ts
        end
    | ~TabsPutDone(ts) => ts
    | ~TabsPutNone(ts, left) => tabs_of(TabsPutNone(ts, left))
    | ~TabsPutFull(ts, left) => tabs_of(TabsPutFull(ts, left))

(* A note for a tab: loaded, its load logged (a note there but not loaded reported), then put. *)
fun tabs_open_note(ts: Tabs, idx: TabIx, path: Buf, a: Answer(nk_note)): TabsPut = let
    var doc: Doc = doc_open()
    val load = doc_load_read(doc, buf_cstr(path), answer_note(a))
    val () =
        if doc_load_log(buf_cstr(path), load) then
            ()
        else (
            case+ load of
            | DocLoaded() => ()
            | DocLoadMissing() => ()
            | DocLoadRejected(e) => report_failure("doc_load", buf_cstr(path))
        )
    val dd = doc
in
    tabs_open_loaded(ts, idx, path, dd, load)
end

fun open_run{s:nat} .<s>. (
    pf: !Ingress | ts: Tabs,
    idx: TabIx,
    path: Buf,
    step: TabOpen(s),
    kept: &ClosedDocs >> _
): Tabs =
    case+ step of
    | ~TabOpenCheck(n) => (
            case+ tabs_open_checked(
                ts,
                idx,
                path,
                toggle_of(closed_docs_on(kept)),
                ingress_answer(pf | n)
            ) of
            | ~TabOpenedDone(r) => tabs_of_kept(pf | r, kept)
            | ~TabOpenedAsk(ts2, p2, next) => open_run(pf | ts2, idx, p2, next, kept)
        )
    | ~TabOpenKept(n) => let
            var left: PendingWork = pending_work_none()
            val opened = tabs_open_kept_stamped(ts, idx, path, kept, ingress_answer(pf | n), left)
            val () = pending_work_publish(left)
        in
            case+ opened of
            | ~TabOpenedDone(r) => tabs_of_kept(pf | r, kept)
            | ~TabOpenedAsk(ts2, p2, next) => open_run(pf | ts2, idx, p2, next, kept)
        end
    | ~TabOpenNote(n) =>
        tabs_of_kept(pf | tabs_open_note(ts, idx, path, ingress_answer(pf | n)), kept)

fun tabs_open_at(pf: !Ingress | ts: Tabs, idx: TabIx, path: Buf, kept: &ClosedDocs >> _): Tabs = let
    val step = tab_open_plan(path, toggle_of(closed_docs_on(kept)))
in
    open_run(pf | ts, idx, path, step, kept)
end

fun tabs_open_kept(pf: !Ingress | ts: Tabs, path: Buf, kept: &ClosedDocs >> _): Tabs =
    tabs_open_at(pf | ts, ~1, path, kept)

(* Whether the write took effect; a failed write is reported (doc_save), as the shell does. *)
fun tabs_save_done(ts: !Tabs, idx: TabIx, a: Answer(nk_write)): bool =
    if ingress_told("selftest", answer_written(a)) then
        true
    else if ilt(idx, 0) orelse ige(idx, tabs_len(ts)) then
        false
    else let
        var path = buf_make(0)
        val () = tabs_get_path(ts, idx, path)
        val () = report_failure("doc_save", buffer_c_string(path))
        val () = buf_free(path)
    in
        false
    end

fun save_run(pf: !Ingress | ts: !Tabs, i: TabIx, step: TabSave): @(bool, bool) =
    case+ step of
    | ~TabSaveNothing(image) => @(true, image)
    | ~TabSaveWrite(n) => @(tabs_save_done(ts, i, ingress_answer(pf | n)), false)
    | ~TabSaveCheck(n) => (
            case+ tabs_save_checked(ts, i, ingress_answer(pf | n)) of
            | ~TabSaveNothing(image) => @(true, image)
            | ~TabSaveWrite(w) => @(tabs_save_done(ts, i, ingress_answer(pf | w)), false)
            | ~TabSaveCheck(again) => let
                    val () = need_free(again)
                in
                    @(false, false)
                end
        )

fun tabs_drop_kept(pf: !Ingress | ts: Tabs, i: TabIx, kept: &ClosedDocs >> _): Tabs = let
    val @(saved, image) = save_run(pf | ts, i, tabs_save_plan(ts, i))
    val stamp = (
        case+ tabs_keep_plan(ts, i, saved, image, kept) of
        | ~None_vt() => None_vt()
        | ~Some_vt(n) => Some_vt(ingress_answer(pf | n))
    ): Option_vt(Answer(nk_stamp))
    var left: PendingWork = pending_work_none()
    val rest = tabs_drop_kept_saved(ts, i, toggle_of(saved), kept, stamp, left)
    val () = pending_work_publish(left)
in
    rest
end

(* mtime has one-second resolution in the stamp used by some file systems. *)
macdef MTIME_STEP_MICROSECONDS = 1100000

fun write_text(path: !Buf, text: string): void = let
    var b = buf_make(0)
    val () = buffer_append_string(b, text)
    val n = buf_len(b)
    val _ = fs_write_buf(buf_cstr(path), b, n)
in
    buf_free(b)
end

fun path_copy(path: !Buf): Buf = let
    val n = buf_len(path)
    var c = buf_make(airlock_int(max(1, n)))
    val () = buffer_append_all(c, path)
in
    c
end

fun head_identity(ts: !Tabs): ptr =
    case+ ts of
    | TNil() => the_null_ptr
    | TCons(d, p, t, s, r) => doc_identity(d)

fun head_length(ts: !Tabs): int =
    case+ ts of
    | TNil() => ~1
    | TCons(d, p, t, s, r) => doc_text_len(d)

(* Opens path in a fresh tab list and reports (document loads, identity, length). *)
fun open_once(pf: !Ingress | path: !Buf, kept: &ClosedDocs >> _): @(int, ptr, int, Tabs) = let
    val () = performance_reset()
    val ts = tabs_open_kept(pf | TNil(), path_copy(path), kept)
in
    @(
        if performance_value(PERF_DOCUMENT_LOADS) = 0ULL then
            0
        else
            1,
        head_identity(ts),
        head_length(ts),
        ts
    )
end

fun cycle(pf: !Ingress | path: !Buf, kept: &ClosedDocs >> _): @(int, ptr, int) = let
    val @(loads, identity, length, ts) = open_once(pf | path, kept)
    val ts = tabs_drop_kept(pf | ts, 0, kept)
    val () = pending_work_publish(tabs_free(ts))
in
    @(loads, identity, length)
end

(* The document loads since the last reset. *)
fun loads(): int =
    if performance_value(PERF_DOCUMENT_LOADS) = 0ULL then
        0
    else
        1

(* Two tabs, first and last. other takes the first tab, then first comes back there: the same
   document, nothing loaded, the last tab untouched. A change of first on disk is seen. *)
fun taken_over(pf: !Ingress | first: !Buf, other: !Buf, kept: &ClosedDocs >> _): bool = let
    val ts = tabs_open_kept(pf | TNil(), path_copy(first), kept)
    val ts = tabs_of(tabs_add(ts, doc_open(), buf_make(0), buf_make(0)))
    val first_id = head_identity(ts)
    val ts = tabs_open_at(pf | ts, 0, path_copy(other), kept)
    val other_id = head_identity(ts)
    val stored = closed_docs_count(kept)
    val () = performance_reset()
    val ts = tabs_open_at(pf | ts, 0, path_copy(first), kept)
    val loaded = loads()
    val back_id = head_identity(ts)
    val back = ieq(loaded, 0) andalso back_id = first_id andalso other_id <> first_id
    val at = tabs_find_path(ts, first)
    val other_at = tabs_find_path(ts, other)
    val count = tabs_len(ts)
    val placed = ieq(at, 0) andalso ieq(other_at, ~1) andalso ieq(count, 2)
    val left = closed_docs_count(kept)
    val ts = tabs_open_at(pf | ts, 0, path_copy(other), kept)
    val () = write_text(first, "# Taken over\nwritten by another program while it was away\n")
    val () = performance_reset()
    val ts = tabs_open_at(pf | ts, 0, path_copy(first), kept)
    val seen = ieq(loads(), 1)
    val () = pending_work_publish(tabs_free(ts))
in
    ieq(stored, 1) andalso ieq(left, 1) andalso back andalso placed andalso seen
end

(* A tab list of one untitled note holding text, its caret at c. *)
fun note_tabs(text: string, c: Nat): Tabs = let
    var b = buf_make(0)
    val () = buffer_append_string(b, text)
    val ts = tabs_of(tabs_add(TNil(), doc_open(), buf_make(0), buf_make(0)))
    val () = buf_index_var(b)
    val n = bufn_len(b)
    val ts = tabs_ins_buf(ts, 0, b, n)
    val () = buf_unindex_var(b)
    val () = buf_free(b)
in
    tabs_set_caret(ts, 0, c)
end

(* tabs_set_line_prefix on text with the caret at c: the new text and the new caret. *)
fun prefix_is{p:nat | p <= LINE_PREFIX_MAX}(
    text: string,
    c: Nat,
    pre: string(p),
    wanted: string,
    wanted_caret: int
): bool = let
    val ts = tabs_set_line_prefix(note_tabs(text, c), 0, pre)
    var got = buf_make(0)
    var want = buf_make(0)
    val () = buffer_append_string(want, wanted)
    var no_path = buf_make(0)
    val found = tabs_copy_doc_text(ts, no_path, got)
    val caret = tabs_caret(ts, 0)
    val same = buffer_equal_from(got, want, 0)
    val ok = ieq(found, 1) andalso same andalso ieq(caret, wanted_caret)
    val () =
        if ok then
            ()
        else
            println!("event=line_prefix status=failed text=", text, " caret=", caret)
    val () = buf_free(got)
    val () = buf_free(want)
    val () = buf_free(no_path)
    val () = pending_work_publish(tabs_free(ts))
in
    ok
end

fun line_prefixes_ok(): bool = let
    val heading = prefix_is("## ab", 4, "- ", "- ab", 3)
    val task = prefix_is("- [x] ab", 2, "# ", "# ab", 2)
    val bullet = prefix_is("* ab", 4, "", "ab", 2)
    val numbered = prefix_is("12. ab", 6, "> ", "> ab", 4)
    val no_blank = prefix_is("-ab", 3, "# ", "# -ab", 5)
    val task_cut = prefix_is("- [x]", 5, "# ", "# [x]", 5)
    val number_cut = prefix_is("x\n1.", 4, "- ", "x\n- 1.", 6)
    val hash_cut = prefix_is("#", 1, "- ", "- #", 3)
    val mark_only = prefix_is("- ", 2, "> ", "> ", 2)
in
    heading
        andalso task
        andalso bullet
        andalso numbered
        andalso no_blank
        andalso task_cut
        andalso number_cut
        andalso hash_cut
        andalso mark_only
end

(* tabs_jump_span in "abc\ndef" from caret 2: the new caret and the flashed bytes
   (0 and 0 when the jump is refused). A negative line, column or length does not type check. *)
fun jump_is(line: Nat, col: Nat, mlen: Nat, caret: int, flash_st: int, flash_en: int): bool = let
    val ts = note_tabs("abc\ndef", 2)
    val () = (
        case+ tabs_jump_span(ts, 0, line, col, mlen, 0LL) of
        | ~TabJumpDone() => ()
        | ~TabJumpNoLines() => ()
        | ~TabJumpLineEndBeforeStart(_) => ()
    ): void
    var st: int = ~1
    var en: int = ~1
    val () =
        case+ ts of
        | TNil() => ()
        | TCons(doc, _, _, _, _) => let
                val _ = doc_get_flash_span(doc, 0LL, st, en)
            in
            end
    val got = tabs_caret(ts, 0)
    val ok = ieq(got, caret) andalso ieq(st, flash_st) andalso ieq(en, flash_en)
    val () =
        if ok then
            ()
        else
            println!("event=tab_jump_case status=failed caret=", got, " st=", st, " en=", en)
    val () = pending_work_publish(tabs_free(ts))
in
    ok
end

fun jumps_ok(): bool = let
    val inside = jump_is(0, 1, 1, 1, 1, 2)
    val match_cut = jump_is(0, 1, 99, 1, 1, 4)
    val col_cut = jump_is(0, 99, 1, 4, 4, 4)
    val last_line = jump_is(9, 1, 1, 5, 5, 6)
in
    inside andalso match_cut andalso col_cut andalso last_line
end

(* The entries left after a trim of a store that holds the note at path . *)
fun trim_left(
    pf: !Ingress | path: !Buf,
    kept: &ClosedDocs >> _,
    count: Nat,
    bytes: TabIx
): int = let
    val _ = cycle(pf | path, kept)
    val () = pending_work_publish(closed_docs_trim(kept, count, bytes))
in
    closed_docs_count(kept)
end

implement main0() = let
    val (pf | ()) = ingress_open()
    var root = buf_make(0)
    val ok = selftest_fixture_open(root)
    val path = need_path_in(buf_cstr(root), "closed-tab.md")
    val () = write_text(path, "# Kept\nfirst version of the note\n")
    val () = performance_enable(1)
    val before = mem_live()
    var kept: ClosedDocs = ClosedNone()
    val @(loads1, id1, len1) = cycle(pf | path, kept)
    val @(loads2, id2, len2) = cycle(pf | path, kept)
    val reused = ieq(loads1, 1) andalso ieq(loads2, 0) andalso id1 = id2 andalso ieq(len1, len2)
    val _ = pause_microseconds(MTIME_STEP_MICROSECONDS)
    val () = write_text(path, "# Changed\nsecond, longer version of the same note\n")
    val @(loads3, id3, len3) = cycle(pf | path, kept)
    val reloaded = ieq(loads3, 1) andalso igt(len3, len2)
    val charge = len3 * 16
    val fits = trim_left(pf | path, kept, 1, test_nat(charge))
    val over = trim_left(pf | path, kept, 1, test_nat(charge - 1))
    val negative = trim_left(pf | path, kept, 1, ~1)
    val none = trim_left(pf | path, kept, 0, test_nat(charge))
    val trimmed = ieq(fits, 1) andalso ieq(over, 0) andalso ieq(negative, 0) andalso ieq(none, 0)
    val other = need_path_in(buf_cstr(root), "taken-over.md")
    val () = write_text(other, "# Other\n")
    val taken = taken_over(pf | path, other, kept)
    val _ = fs_unlink(buf_cstr(other))
    val () = buf_free(other)
    val prefixes = line_prefixes_ok()
    val jumps = jumps_ok()
    (* ANTHRACITE_TAB_CACHE=0 reaches the store as closed_docs_make(false) (read once by the shell). *)
    val () = pending_work_publish(closed_docs_free(kept))
    val () = kept := closed_docs_make(Off)
    val @(a, ida, la) = cycle(pf | path, kept)
    val @(b, idb, lb) = cycle(pf | path, kept)
    val disabled = ieq(a, 1) andalso ieq(b, 1) andalso ieq(closed_docs_count(kept), 0)
    val () = pending_work_publish(closed_docs_free(kept))
    val balanced = ieq(mem_live(), before)
    val () = println!(
        "event=closed_tab_contracts reused=",
        reused,
        " reloaded=",
        reloaded,
        " disabled=",
        disabled,
        " trimmed=",
        trimmed,
        " taken_over=",
        taken,
        " prefixes=",
        prefixes,
        " jumps=",
        jumps,
        " balanced=",
        balanced,
        " loads=",
        loads1,
        ",",
        loads2,
        ",",
        loads3
    )
    val _ = fs_unlink(buf_cstr(path))
    val () = buf_free(path)
    val () = buf_free(root)
    prval () = ingress_close(pf)
in
    if ok
        andalso reused
        andalso reloaded
        andalso disabled
        andalso trimmed
        andalso taken
        andalso prefixes
        andalso jumps
        andalso balanced
    then
        ()
    else
        exit(1)
end
