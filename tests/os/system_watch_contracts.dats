(* The runner of tests/os/verify_system_contracts.py for the contract of os/change_watch.sats: over the backend
   of the operating system the program is built for, in the new and empty directory at argv[1]. *)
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
staload "os/wake.sats"
staload "os_posix/wait.sats"
#include "./watch_contract.hats"
#include "./watch_long.hats"

(* What src/os_linux/watch_linux.dats is known to break: nothing. A sentence it is found to break is named here
   until the backend is mended, and is an error once it holds. *)
implement sentence_known(name) = SentenceHolds()

(* The wait of the program itself, which does not wait here. *)
implement wake_has_news(w) = let
    var wake: Wake = change_watch_wake(w)
in
    descriptors_wait(~1, wake, 0) > 0
end

(* Two changes each: the queue of the kernel holds 16384 by default (fs.inotify.max_queued_events). *)
implement changes_too_many() = 20000

(* The kernel queues a change before the call that makes it returns. *)
implement changes_settled() = ()

(* 20500 directories: the watcher watches 20000 at once (src/os_linux/watch_state.sats WATCH_LIMIT). *)
implement passing_rounds() = 82

implement loss_is() = LossIsWrong()

(* 130 directories in each of 130 of them: the kernel tells of every watch that goes, and of so many it drops some
   (fs.inotify.max_queued_events is 16384 by default). *)
macdef WIDE = 130

(* The two digits of k in base 16, each a letter from 'a' on. *)
fun letters_put(path: &Buf >> _, k: natLt(256)): void = let
    val () = buf_push(path, 97 + k / 16)
in
    buf_push(path, 97 + nmod(k, 16))
end

fun wide_named(top: string, k: natLt(256)): Buf = let
    var path: Buf = text_buf(top)
    val () = buf_push(path, 47)
    val () = letters_put(path, k)
    val () = buf_terminate(path)
in
    path
end

fun dirs_made{n:nat | n < 256} .<n>. (dir: string, top: string, n: int(n)): bool =
    if n = 0 then
        true
    else let
        val name = wide_named(top, n - 1)
        val done = is_done(made_dir(dir, buf_cstr(name)))
        val () = buf_free(name)
    in
        if done then dirs_made(dir, top, n - 1) else false
    end

fun wide_filled{n:nat | n < 256} .<n>. (dir: string, n: int(n)): bool =
    if n = 0 then
        true
    else let
        val name = wide_named("large", n - 1)
        val done = dirs_made(dir, buf_cstr(name), WIDE)
        val () = buf_free(name)
    in
        if done then wide_filled(dir, n - 1) else false
    end

(* The end of the watches of a large tree is no change of the next one. *)
fun s_small_tree_after_a_large_one(dir: string, w: !Watcher >> _): bool =
    if is_done(made_dir(dir, "large"))
        andalso dirs_made(dir, "large", WIDE)
        andalso wide_filled(dir, WIDE)
    then let
        val () = watched(w, dir, "large")
        val large = change_watch_complete(w)
        val () = watched(w, dir, "tree")
    in
        large
            andalso is_quiet(w)
            andalso change_watch_complete(w)
            andalso is_done(saved(dir, "tree/a", "x"))
            andalso tells_once(w, dir, "tree/a")
            andalso change_watch_complete(w)
    end else
        false

(* The symbolic links the script made (links/to_dir names links/dir). The root may be one, or lie below one: when the
   link gets another name, the path of the root names nothing. *)
fun is_link_missed(links: string, w: !Watcher >> _, root: string): bool = let
    val () = watched(w, links, root)
in
    change_watch_complete(w)
        andalso is_done(renamed(links, "to_dir", "moved"))
        andalso is_incomplete_now(w)
        andalso is_done(renamed(links, "moved", "to_dir"))
end

fun s_link_to_the_root_is_watched_too(links: string): bool = let
    var w: Watcher = change_watch_open()
    val () = watched(w, links, "to_dir")
    val r =
        change_watch_complete(w)
            andalso is_done(made_dir(links, "dir/sub"))
            andalso tells_once(w, links, "to_dir/sub")
            andalso is_done(saved(links, "dir/sub/a", "x"))
            andalso tells_once(w, links, "to_dir/sub/a")
            andalso change_watch_complete(w)
            andalso is_link_missed(links, w, "to_dir")
            andalso is_link_missed(links, w, "to_dir/sub")
    val () = change_watch_close(w)
in
    r
end

(* The root lies below a directory this user may not list (shut, made by the script): what happens in the tree is
   told all the same. *)
fun s_tree_below_a_shut_directory_is_watched(shut: string): bool = let
    var w: Watcher = change_watch_open()
    val () = watched(w, shut, "tree")
    val r =
        change_watch_complete(w)
            andalso is_done(made_dir(shut, "tree/sub"))
            andalso tells_once(w, shut, "tree/sub")
            andalso is_done(saved(shut, "tree/sub/a", "x"))
            andalso tells_once(w, shut, "tree/sub/a")
            andalso change_watch_complete(w)
    val () = change_watch_close(w)
in
    r
end

implement main0() = let
    val before = mem_live()
    var errors: Nat = 0
    val () = watch_contract(argument_at(1), errors)
    val () = watch_contract_long(argument_at(1), errors)
    val () = asked_of_watcher(
        argument_at(1),
        "small_tree_after_a_large_one",
        s_small_tree_after_a_large_one,
        errors
    )
    val links = need_path_in(argument_at(1), "links")
    val () = sentence(
        "link_to_the_root_is_watched_too",
        s_link_to_the_root_is_watched_too(buf_cstr(links)),
        errors
    )
    val () = buf_free(links)
    val shut = need_path_in(argument_at(1), "shut")
    val () = sentence(
        "tree_below_a_shut_directory_is_watched",
        s_tree_below_a_shut_directory_is_watched(buf_cstr(shut)),
        errors
    )
    val () = buf_free(shut)
    val () = sentence("no_buffer_stays", before = mem_live(), errors)
in
    println!("event=system_watch_contracts errors=", errors)
end
