(* The runner of tests/os_win/verify_win_system.py for src/os_win/change_watch_win.dats, in the new and empty directory at
   argv[1]: the contract every backend is held to (tests/os/watch_contract.hats), and what Windows alone has: files that
   come faster than they are read, and an end while the system still writes. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "os/change_watch.sats"
staload "os/changes.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/threads.sats"
staload "os/wake.sats"
staload "os_win/change_watch_c.sats"
#include "./../os/watch_contract.hats"

(* What Wine does otherwise than Windows, when argv[2] says that it is Wine; a program of its own that makes the call and
   prints the records sees the same. Of a tree it tells the changes in the directory itself and in those that came into being
   in it since, but not in those that were there, nor in those of a directory that was moved into it; and it tells of what is
   in a directory that got another name by the name it had. *)
fun wine_known(name: string): SentenceIs =
    if cstr_same(name, "two_watchers_are_told_alike") then
        SentenceKnownBroken()
    else if cstr_same(name, "renamed_directory_is_told_by_its_new_path") then
        SentenceKnownBroken()
    else if cstr_same(name, "directory_moved_in_is_watched") then
        SentenceKnownBroken()
    else if cstr_same(name, "directory_moved_out_is_watched_no_more") then
        SentenceKnownBroken()
    else if cstr_same(name, "directory_named_twice_leaves_the_watcher_whole") then
        SentenceKnownBroken()
    else if cstr_same(name, "directory_turned_dot_is_left_out") then
        SentenceKnownBroken()
    else if cstr_same(name, "another_tree_is_watched_instead") then
        SentenceKnownBroken()
    else
        SentenceHolds()

(* What src/os_win is known to break on Windows: nothing. *)
implement sentence_known(name) =
    if cstr_same(argument_at(2), "wine") then
        wine_known(name)
    else
        SentenceHolds()

(* The wait of the program itself, which does not wait here; an idle watcher has no event. *)
implement wake_has_news(w) = let
    val wake: Wake = change_watch_wake(w)
in
    if wake = the_null_ptr then
        false
    else
        os_wait_one(wake, 0u) = WAIT_OBJECT_0
end

(* Two changes each, of 16 bytes and more: the system keeps 64 KiB of them beside the room of the read. *)
implement changes_too_many() = 5000

(* Windows notes a change before the call that makes it returns; Wine is told by the system below it, a little later. *)
implement changes_settled() = let
    val _ = thread_pause(40000)
in
end

(* ---- A burst ---------------------------------------------------------------------------- *)

(* The digit of v that counts unit, a power of ten. *)
fun digit_pushed{u:pos}(b: &Buf >> _, v: Nat, unit: int(u)): void = let
    val tens = v / unit
in
    if tens >= 0 then buf_push(b, 48 + nmod(tens, 10))
end

fun name_numbered(v: Nat): Buf = let
    var name: Buf = buf_make(32)
    val () = buf_push_cstr(name, "tree/not ")
    val () = digit_pushed(name, v, 10000)
    val () = digit_pushed(name, v, 1000)
    val () = digit_pushed(name, v, 100)
    val () = digit_pushed(name, v, 10)
    val () = digit_pushed(name, v, 1)
    val () = buf_push_cstr(name, ".md")
    val () = buf_terminate(name)
in
    name
end

fun files_made{n:nat} .<n>. (dir: string, n: int(n)): bool =
    if n = 0 then
        true
    else let
        val name = name_numbered(n)
        val made = is_done(made_empty(dir, buf_cstr(name)))
        val () = buf_free(name)
    in
        if made then files_made(dir, n - 1) else false
    end

macdef BURST = 5000

(* 5000 files with no poll between them are more than the system holds: the poll says so, and the watcher says that it is
   not to be believed until the tree is watched anew. *)
fun w_burst_is_told_as_dropped(dir: string, w: !Watcher >> _): bool =
    if files_made(dir, BURST) then let
        val p = polled(w)
        val lost = is_lost(p)
        val () = polled_free(p)
        val complete = change_watch_complete(w)
        val () = watched(w, dir, "tree")
    in
        lost
            andalso not(complete)
            andalso change_watch_complete(w)
            andalso is_quiet(w)
            andalso is_done(saved(dir, "tree/after", "x"))
            andalso tells_once(w, dir, "tree/after")
    end else
        false

(* The same files, polled after every hundred: each is told once. *)
fun hundreds_told{k:nat} .<k>. (dir: string, w: !Watcher >> _, k: int(k)): bool = let
    fun made{n:nat} .<n>. (dir: string, from: Nat, n: int(n)): bool =
        if n = 0 then
            true
        else let
            val name = name_numbered(from + n)
            val done = is_done(made_empty(dir, buf_cstr(name)))
            val () = buf_free(name)
        in
            if done then made(dir, from, n - 1) else false
        end
in
    if k = 0 then
        true
    else if made(dir, 100 * k, 100) then let
        val p = polled(w)
        val whole = told_in_all(p) = 100 andalso not(is_lost(p))
        val () = polled_free(p)
    in
        if whole then
            hundreds_told(dir, w, k - 1)
        else
            false
    end else
        false
end

fun w_polled_burst_loses_nothing(dir: string, w: !Watcher >> _): bool =
    hundreds_told(dir, w, 20) andalso change_watch_complete(w)

(* ---- The end ------------------------------------------------------------------------------- *)

(* Makes and removes files in the tree of the working directory until the file "stop" is there. *)
fun busy{n:nat} .<n>. (n: int(n)): void =
    if n > 0 then
        if not(path_exists("stop")) then let
            val () = effect_free(create_empty_file("busy/tree/a"))
            val () = effect_free(create_empty_file("busy/tree/b"))
            val () = effect_free(unlink_file("busy/tree/a"))
        in
            busy(n - 1)
        end

fun busy_thread(word: ptr): ptr = let
    val () = busy(1000000)
    val () = effect_free(create_empty_file("stopped"))
in
    word
end

fun opened_and_closed{n:nat} .<n>. (dir: string, n: int(n)): bool =
    if n = 0 then
        true
    else let
        var w: Watcher = change_watch_open()
        val () = watched(w, dir, "tree")
        val whole = change_watch_complete(w)
        (* every other time a read is ended while it goes on, and the tree changed under the watcher *)
        val () = (
            if n % 2 = 0 then let
                val+ ~WatchReadOf(changes, _, _) = change_watch_poll(w)
            in
                changes_free(changes)
            end
        ): void
        val () = if n % 3 = 0 then watched(w, dir, "tree")
        val () = change_watch_close(w)
    in
        if whole then
            opened_and_closed(dir, n - 1)
        else
            false
    end

fun seen{k:nat} .<k>. (path: string, left: int(k)): bool =
    if path_exists(path) then
        true
    else if left > 0 then let
        val _ = thread_pause(1000)
    in
        seen(path, left - 1)
    end else
        false

(* The working directory is the root. *)
fun w_closes_while_the_system_writes(root: string): bool =
    if is_done(made_dir(root, "busy")) andalso is_done(made_dir(root, "busy/tree")) then let
        val dir = need_path_in(root, "busy")
        val started =
            case+ thread_start_detached(busy_thread, the_null_ptr) of
            | ThreadStarted() => true
            | ThreadRefused() => false
        val whole = opened_and_closed(buf_cstr(dir), 300)
        val () = buf_free(dir)
        val () = effect_free(create_empty_file("stop"))
    in
        started andalso whole andalso seen("stopped", 20000)
    end else
        false

implement main0() = let
    val before = mem_live()
    val root = argument_at(1)
    var errors: Nat = 0
    val () = watch_contract(root, errors)
    val () = asked_of_watcher(root, "burst_is_told_as_dropped", w_burst_is_told_as_dropped, errors)
    val () =
        asked_of_watcher(root, "polled_burst_loses_nothing", w_polled_burst_loses_nothing, errors)
    val () =
        sentence("closes_while_the_system_writes", w_closes_while_the_system_writes(root), errors)
    val () = sentence("no_buffer_stays", before = mem_live(), errors)
in
    println!("event=win_watch_contracts errors=", errors)
end
