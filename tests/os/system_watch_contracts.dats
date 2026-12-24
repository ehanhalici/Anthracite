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

(* What src/os_linux/watch_linux.dats is known to break; a sentence leaves the list when the backend is mended,
   and is an error until it does.
   directory_moved_out_is_watched_no_more, directory_turned_dot_is_left_out: the watch of a directory stays when
     it leaves the tree or takes a dot name, and its changes are told under the path it had.
   passing_directory_leaves_the_watcher_whole, directory_named_twice_leaves_the_watcher_whole: a new directory that
     is gone when the poll comes to watch it counts as one that could not be watched.
   file_named_tmp_is_told: every path that ends in ".tmp" is taken for a file of the program's own saves.
   renamed_tree_is_not_complete, tree_whose_directory_is_renamed_is_not_complete: nothing tells that the path of
     the root names it no more. *)
implement sentence_known(name) =
    if cstr_same(name, "directory_moved_out_is_watched_no_more") then
        SentenceKnownBroken()
    else if cstr_same(name, "directory_turned_dot_is_left_out") then
        SentenceKnownBroken()
    else if cstr_same(name, "passing_directory_leaves_the_watcher_whole") then
        SentenceKnownBroken()
    else if cstr_same(name, "directory_named_twice_leaves_the_watcher_whole") then
        SentenceKnownBroken()
    else if cstr_same(name, "file_named_tmp_is_told") then
        SentenceKnownBroken()
    else if cstr_same(name, "renamed_tree_is_not_complete") then
        SentenceKnownBroken()
    else if cstr_same(name, "tree_whose_directory_is_renamed_is_not_complete") then
        SentenceKnownBroken()
    else
        SentenceHolds()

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

implement main0() = let
    val before = mem_live()
    var errors: Nat = 0
    val () = watch_contract(argument_at(1), errors)
    val () = sentence("no_buffer_stays", before = mem_live(), errors)
in
    println!("event=system_watch_contracts errors=", errors)
end
