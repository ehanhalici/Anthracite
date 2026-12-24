(* The contract of os/change_watch.sats over the system in memory (tests/os_memory). *)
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
staload "os_memory/memory_act.sats"
staload "os_memory/memory_os.sats"
#include "./watch_contract.hats"
#include "./watch_long.hats"

dynload "os_memory/memory_os.dats"

implement sentence_known(name) = SentenceHolds()

implement wake_has_news(w) = change_watch_wake(w) > 0

implement changes_too_many() = JOURNAL_ROOM

implement changes_settled() = ()

(* The system in memory watches any number of directories, and its journal is full after JOURNAL_ROOM changes, polled
   or not. *)
implement passing_rounds() = 1

implement loss_is() = LossIsMet()

(* A system that gives no watcher gives an idle one; one that gives no watch of a tree does not claim it. *)
fun s_refused_watcher_is_idle(): bool = let
    val () = memory_fails(CallWatch(), 1, FaultNoRoom())
    var w: Watcher = change_watch_open()
    val () = watched(w, "/", "")
    val idle = change_watch_wake(w) = ~1 andalso not(change_watch_complete(w))
    val () = change_watch_close(w)
    var other: Watcher = change_watch_open()
    val () = memory_fails(CallWatch(), 1, FaultNoRight())
    val () = watched(other, "/", "")
    val refused = change_watch_complete(other)
    val () = change_watch_close(other)
in
    idle andalso not(refused)
end

implement main0() = let
    val before = mem_live()
    var errors: Nat = 0
    val () = memory_start()
    val () = sentence("root_is_made", is_done(make_dir("/root")), errors)
    val () = watch_contract("/root", errors)
    (* the journal counts the changes of every sentence *)
    val () = memory_start()
    val () = sentence("root_is_made_again", is_done(make_dir("/root")), errors)
    val () = watch_contract_long("/root", errors)
    val () = sentence("refused_watcher_is_idle", s_refused_watcher_is_idle(), errors)
    val () = memory_start()
    val () = sentence("no_buffer_stays", before = mem_live(), errors)
in
    println!("event=memory_watch_contracts errors=", errors)
end
