#ifndef ANTHRACITE_WATCH_CONTRACT_HATS
#define ANTHRACITE_WATCH_CONTRACT_HATS

(* The contract of os/change_watch.sats, asked as that of the files is (files_contract.hats). Every sentence
   has a directory of its own with a "tree" in it, which is watched, and room beside it. Every change is made
   through os/files.sats. The runner says what no common word says: whether a wake has news, how many
   changes are more than the system holds, and how long it takes the system to tell of a change. *)
#include "./contract_tools.hats"

(* Whether what change_watch_wake gave would end a wait now. *)
extern fun wake_has_news(w: !Watcher): bool

(* So many changes that a watcher which is not polled loses some. *)
extern fun changes_too_many(): Nat

(* Returns when the changes made so far can be polled. *)
extern fun changes_settled(): void

(* ---- Polls ------------------------------------------------------------------------- *)

(* What one poll gave: the paths, how many it said they are, whether changes were dropped. *)
datavtype Polled =
    {n:nat} PolledOf of (Changes(n), int(n), bool)

fun polled(w: !Watcher >> _): Polled = let
    val () = changes_settled()
    val+ ~WatchReadOf(changes, count, lost) = change_watch_poll(w)
in
    PolledOf(changes, count, lost)
end

fun polled_free(p: Polled): void = let
    val+ ~PolledOf(changes, _, _) = p
in
    changes_free(changes)
end

(* path is that of the change, or lies in the directory that is. *)
fun is_covered_by(path: !Buf, change: !Buf): bool = let
    val size = buf_len(change)
    val length = buf_len(path)
in
    if buf_range_eq(path, 0, change, 0, size) then (
        if length = size then
            true
        else
            buf_byte_is(path, size, 47)
    ) else
        false
end

(* How a path is looked for among the changes: as itself, or as itself or a directory it lies in. *)
datatype LookFor =
    | LookItself
    | LookCovered

fun is_met(path: !Buf, change: !Buf, how: LookFor): bool =
    case+ how of
    | LookItself() => buf_len(path) = buf_len(change) andalso is_covered_by(path, change)
    | LookCovered() => is_covered_by(path, change)

fun changes_met{n:nat} .<n>. (xs: !Changes(n), path: !Buf, how: LookFor, met: Nat): Nat =
    case+ xs of
    | ChangesNil() => met
    | ChangesCons(change, rest) =>
        if is_met(path, change, how) then
            changes_met(rest, path, how, met + 1)
        else
            changes_met(rest, path, how, met)

fun times_met(p: !Polled, dir: string, name: string, how: LookFor): Nat = let
    val path = need_path_in(dir, name)
    val+ PolledOf(changes, _, _) = p
    val met = changes_met(changes, path, how, 0)
    val () = buf_free(path)
in
    met
end

(* How often the poll told of the path. *)
fun told(p: !Polled, dir: string, name: string): Nat = times_met(p, dir, name, LookItself())

fun is_covered(p: !Polled, dir: string, name: string): bool =
    times_met(p, dir, name, LookCovered()) > 0

fun told_in_all(p: !Polled): Nat = let
    val+ PolledOf(_, count, _) = p
in
    count
end

fun is_lost(p: !Polled): bool = let
    val+ PolledOf(_, _, lost) = p
in
    lost
end

(* The poll tells of nothing, and says that nothing was dropped. *)
fun is_quiet(w: !Watcher >> _): bool = let
    val p = polled(w)
    val quiet = told_in_all(p) = 0 andalso not(is_lost(p))
    val () = polled_free(p)
in
    quiet
end

(* The next poll tells of that path once and of nothing else. *)
fun tells_once(w: !Watcher >> _, dir: string, name: string): bool = let
    val p = polled(w)
    val r = told(p, dir, name) = 1 andalso told_in_all(p) = 1 andalso not(is_lost(p))
    val () = polled_free(p)
in
    r
end

(* The next poll tells of that path, whatever else it tells. *)
fun tells_of(w: !Watcher >> _, dir: string, name: string): bool = let
    val p = polled(w)
    val r = told(p, dir, name) > 0 andalso not(is_lost(p))
    val () = polled_free(p)
in
    r
end

(* The next poll tells of both, and drops nothing. *)
fun tells_of_both(w: !Watcher >> _, dir: string, a: string, b: string): bool = let
    val p = polled(w)
    val r = told(p, dir, a) > 0 andalso told(p, dir, b) > 0 andalso not(is_lost(p))
    val () = polled_free(p)
in
    r
end

fun watched(w: !Watcher >> _, dir: string, name: string): void = let
    val path = need_path_in(dir, name)
    val () = change_watch_tree(w, path)
in
    buf_free(path)
end

(* ---- What a watcher is ------------------------------------------------------------------ *)

fun s_idle_watcher_tells_nothing(dir: string): bool = let
    var w: Watcher = change_watch_idle()
    val () = watched(w, dir, "tree")
    val made = is_done(saved(dir, "tree/a", "x"))
    val quiet = is_quiet(w)
    val complete = change_watch_complete(w)
    val news = wake_has_news(w)
    val () = change_watch_close(w)
in
    made andalso quiet andalso not(complete) andalso not(news)
end

fun s_open_watcher_watches_nothing_yet(dir: string): bool = let
    var w: Watcher = change_watch_open()
    val made = is_done(saved(dir, "tree/a", "x"))
    val quiet = is_quiet(w)
    val complete = change_watch_complete(w)
    val () = change_watch_close(w)
in
    made andalso quiet andalso not(complete)
end

fun s_two_watchers_are_told_alike(dir: string): bool = let
    var a: Watcher = change_watch_open()
    var b: Watcher = change_watch_open()
    val () = watched(a, dir, "tree")
    val () = watched(b, dir, ".")
    val made = is_done(saved(dir, "tree/a", "x"))
    val told_a = tells_of(a, dir, "tree/a")
    val told_b = tells_of(b, dir, "./tree/a")
    val () = change_watch_close(a)
    val () = change_watch_close(b)
in
    made andalso told_a andalso told_b
end

(* ---- Changes of files --------------------------------------------------------------------- *)

fun s_quiet_tree_is_complete(dir: string, w: !Watcher >> _): bool =
    is_quiet(w) andalso is_quiet(w) andalso change_watch_complete(w)

(* The program counts the changes of its own writes (effect/need.sats OwnChanges): a save, new or over a
   file, and a rename tell of the new name once, whatever the backend does on the way. *)
fun s_save_is_told_once(dir: string, w: !Watcher >> _): bool =
    is_done(saved(dir, "tree/a", "one"))
        andalso tells_once(w, dir, "tree/a")
        andalso is_done(saved(dir, "tree/a", "two"))
        andalso tells_once(w, dir, "tree/a")
        andalso is_done(made_empty(dir, "tree/b"))
        andalso tells_once(w, dir, "tree/b")
        andalso is_quiet(w)
        andalso change_watch_complete(w)

fun s_removal_is_told(dir: string, w: !Watcher >> _): bool =
    is_done(saved(dir, "tree/a", "one"))
        andalso tells_of(w, dir, "tree/a")
        andalso is_done(unlinked(dir, "tree/a"))
        andalso tells_once(w, dir, "tree/a")
        andalso change_watch_complete(w)

fun names_told(w: !Watcher >> _, dir: string, old: string, new: string): bool = let
    val p = polled(w)
    val r = told(p, dir, old) > 0 andalso told(p, dir, new) = 1 andalso not(is_lost(p))
    val () = polled_free(p)
in
    r
end

fun s_rename_is_told_by_both_names(dir: string, w: !Watcher >> _): bool =
    is_done(saved(dir, "tree/a", "one"))
        andalso is_done(saved(dir, "tree/z", "over"))
        andalso tells_of(w, dir, "tree/a")
        andalso is_done(renamed(dir, "tree/a", "tree/b"))
        andalso names_told(w, dir, "tree/a", "tree/b")
        andalso is_done(renamed_new(dir, "tree/b", "tree/c"))
        andalso names_told(w, dir, "tree/b", "tree/c")
        andalso is_done(renamed(dir, "tree/c", "tree/z"))
        andalso names_told(w, dir, "tree/c", "tree/z")
        andalso change_watch_complete(w)

(* The program takes two changes of a note it swapped for its own (NoteReplaceDone). *)
fun s_swap_is_told_twice_by_each_name(dir: string, w: !Watcher >> _): bool =
    if is_done(saved(dir, "tree/a", "one"))
        andalso is_done(saved(dir, "tree/b", "two"))
        andalso tells_of_both(w, dir, "tree/a", "tree/b")
        andalso is_done(swapped(dir, "tree/a", "tree/b"))
    then let
        val p = polled(w)
        val r =
            told(p, dir, "tree/a") = 2
                andalso told(p, dir, "tree/b") = 2
                andalso told_in_all(p) = 4
                andalso not(is_lost(p))
        val () = polled_free(p)
    in
        r andalso change_watch_complete(w)
    end else
        false

fun s_copy_is_told(dir: string, w: !Watcher >> _): bool =
    is_done(saved(dir, "outside", "one"))
        andalso is_quiet(w)
        andalso is_done(copied(dir, "outside", "tree/a"))
        andalso tells_of(w, dir, "tree/a")
        andalso change_watch_complete(w)

(* ---- Changes of directories ----------------------------------------------------------------- *)

fun s_directory_is_told_and_watched(dir: string, w: !Watcher >> _): bool =
    is_done(made_dir(dir, "tree/d"))
        andalso tells_once(w, dir, "tree/d")
        andalso is_done(saved(dir, "tree/d/a", "x"))
        andalso tells_once(w, dir, "tree/d/a")
        andalso is_done(made_dir(dir, "tree/d/e"))
        andalso tells_once(w, dir, "tree/d/e")
        andalso is_done(saved(dir, "tree/d/e/a", "x"))
        andalso tells_once(w, dir, "tree/d/e/a")
        andalso change_watch_complete(w)

(* What came into a new directory before the poll that tells of it is told by that directory at least: who
   reads the changes looks into a directory that is told. *)
fun s_new_directory_covers_what_it_holds(dir: string, w: !Watcher >> _): bool =
    if is_done(made_dir(dir, "tree/d"))
        andalso is_done(made_dir(dir, "tree/d/e"))
        andalso is_done(saved(dir, "tree/d/e/a", "x"))
    then let
        val p = polled(w)
        val r =
            told(p, dir, "tree/d") > 0
                andalso is_covered(p, dir, "tree/d/e/a")
                andalso not(is_lost(p))
        val () = polled_free(p)
    in
        r
            andalso is_done(saved(dir, "tree/d/e/b", "x"))
            andalso tells_once(w, dir, "tree/d/e/b")
            andalso change_watch_complete(w)
    end else
        false

fun s_removed_directory_is_told(dir: string, w: !Watcher >> _): bool =
    is_done(made_dir(dir, "tree/d"))
        andalso is_done(saved(dir, "tree/d/a", "x"))
        andalso tells_of(w, dir, "tree/d")
        andalso is_done(unlinked(dir, "tree/d/a"))
        andalso is_done(removed_dir(dir, "tree/d"))
        andalso tells_of_both(w, dir, "tree/d/a", "tree/d")
        andalso is_quiet(w)
        andalso change_watch_complete(w)
        andalso is_done(made_dir(dir, "tree/d"))
        andalso tells_once(w, dir, "tree/d")
        andalso is_done(saved(dir, "tree/d/a", "x"))
        andalso tells_once(w, dir, "tree/d/a")
        andalso change_watch_complete(w)

fun s_renamed_directory_is_told_by_its_new_path(dir: string, w: !Watcher >> _): bool =
    is_done(made_dir(dir, "tree/d"))
        andalso is_done(made_dir(dir, "tree/d/e"))
        andalso tells_of(w, dir, "tree/d")
        andalso is_done(renamed(dir, "tree/d", "tree/f"))
        andalso tells_of_both(w, dir, "tree/d", "tree/f")
        andalso is_done(saved(dir, "tree/f/a", "x"))
        andalso tells_once(w, dir, "tree/f/a")
        andalso is_done(saved(dir, "tree/f/e/a", "x"))
        andalso tells_once(w, dir, "tree/f/e/a")
        andalso change_watch_complete(w)

fun s_directory_moved_in_is_watched(dir: string, w: !Watcher >> _): bool =
    is_done(made_dir(dir, "d"))
        andalso is_done(made_dir(dir, "d/e"))
        andalso is_quiet(w)
        andalso is_done(renamed(dir, "d", "tree/d"))
        andalso tells_once(w, dir, "tree/d")
        andalso is_done(saved(dir, "tree/d/e/a", "x"))
        andalso tells_once(w, dir, "tree/d/e/a")
        andalso change_watch_complete(w)

(* It is below the root no more: its changes are none of the tree's. *)
fun s_directory_moved_out_is_watched_no_more(dir: string, w: !Watcher >> _): bool =
    is_done(made_dir(dir, "tree/d"))
        andalso tells_once(w, dir, "tree/d")
        andalso is_done(renamed(dir, "tree/d", "d"))
        andalso tells_once(w, dir, "tree/d")
        andalso is_done(saved(dir, "d/a", "x"))
        andalso is_quiet(w)
        andalso change_watch_complete(w)

(* A directory that comes and goes between two polls hid nothing: its path is told, and every change of the
   tree is. *)
fun s_passing_directory_leaves_the_watcher_whole(dir: string, w: !Watcher >> _): bool =
    is_done(made_dir(dir, "tree/d"))
        andalso is_done(removed_dir(dir, "tree/d"))
        andalso tells_of(w, dir, "tree/d")
        andalso change_watch_complete(w)

(* So does one that is made and gets another name before the poll. *)
fun s_directory_named_twice_leaves_the_watcher_whole(dir: string, w: !Watcher >> _): bool =
    is_done(made_dir(dir, "tree/d"))
        andalso is_done(renamed(dir, "tree/d", "tree/e"))
        andalso tells_of_both(w, dir, "tree/d", "tree/e")
        andalso is_done(saved(dir, "tree/e/a", "x"))
        andalso tells_once(w, dir, "tree/e/a")
        andalso change_watch_complete(w)

(* ---- Names ------------------------------------------------------------------------------------- *)

(* Dot directories are left out, dot files with them, however deep. *)
fun s_dot_names_are_left_out(dir: string, w: !Watcher >> _): bool =
    is_done(made_dir(dir, "tree/sub"))
        andalso tells_once(w, dir, "tree/sub")
        andalso is_done(made_dir(dir, "tree/.hidden"))
        andalso is_done(saved(dir, "tree/.hidden/a", "x"))
        andalso is_done(saved(dir, "tree/.dot", "x"))
        andalso is_done(made_dir(dir, "tree/sub/.git"))
        andalso is_done(saved(dir, "tree/sub/.git/a", "x"))
        andalso is_quiet(w)
        andalso is_done(saved(dir, "tree/.hidden/b", "x"))
        andalso is_quiet(w)
        andalso change_watch_complete(w)

(* A dot directory that was there before, and one that a watched directory turns into. *)
fun s_directory_turned_dot_is_left_out(dir: string, w: !Watcher >> _): bool =
    is_done(made_dir(dir, "tree/d"))
        andalso tells_once(w, dir, "tree/d")
        andalso is_done(renamed(dir, "tree/d", "tree/.d"))
        andalso tells_once(w, dir, "tree/d")
        andalso is_done(saved(dir, "tree/.d/a", "x"))
        andalso is_quiet(w)
        andalso change_watch_complete(w)

(* Only dot names are left out: a file another program names so is one of the tree's. *)
fun s_file_named_tmp_is_told(dir: string, w: !Watcher >> _): bool =
    is_done(saved(dir, "tree/taslak.tmp", "x"))
        andalso tells_of(w, dir, "tree/taslak.tmp")
        andalso change_watch_complete(w)

fun name_told(w: !Watcher >> _, dir: string, name: string): bool =
    is_done(made_dir(dir, name))
        andalso tells_once(w, dir, name)
        andalso is_done(removed_dir(dir, name))
        andalso tells_once(w, dir, name)
        andalso is_done(saved(dir, name, "x"))
        andalso tells_once(w, dir, name)

fun s_names_are_told_byte_for_byte(dir: string, w: !Watcher >> _): bool =
    name_told(w, dir, "tree/Günlük İğdır şöyle ıçık.md")
        andalso name_told(w, dir, "tree/ملاحظات اليوم.md")
        andalso name_told(w, dir, "tree/a b  %s%n.md")
        andalso change_watch_complete(w)

fun s_deep_change_is_told(dir: string, w: !Watcher >> _): bool = let
    fun deeper{n:nat} .<n>. (path: &Buf >> _, n: int(n)): bool =
        if n = 0 then
            true
        else let
            val () = buf_push_cstr(path, "/aşağı")
            val () = buf_terminate(path)
        in
            if is_done(make_dir(buf_cstr(path))) then
                deeper(path, n - 1)
            else
                false
        end

    var path: Buf = need_path_in(dir, "tree")
    val made = deeper(path, 60)
    val told_first = tells_of(w, dir, "tree/aşağı")
    val r =
        made
            andalso told_first
            andalso is_done(saved(buf_cstr(path), "not.md", "x"))
            andalso tells_once(w, buf_cstr(path), "not.md")
            andalso change_watch_complete(w)
    val () = buf_free(path)
in
    r
end

(* ---- The root ------------------------------------------------------------------------------------ *)

fun s_changes_beside_the_tree_are_not_told(dir: string, w: !Watcher >> _): bool =
    is_done(saved(dir, "beside", "x"))
        andalso is_done(made_dir(dir, "tree2"))
        andalso is_done(saved(dir, "tree2/a", "x"))
        andalso is_quiet(w)
        andalso change_watch_complete(w)

fun s_another_tree_is_watched_instead(dir: string, w: !Watcher >> _): bool =
    if is_done(made_dir(dir, "other")) andalso is_done(made_dir(dir, "other/d")) then let
        val () = watched(w, dir, "other")
    in
        change_watch_complete(w)
            andalso is_done(saved(dir, "tree/a", "x"))
            andalso is_quiet(w)
            andalso is_done(saved(dir, "other/d/a", "x"))
            andalso tells_once(w, dir, "other/d/a")
            andalso change_watch_complete(w)
    end else
        false

fun s_slash_after_the_root_changes_no_path(dir: string, w: !Watcher >> _): bool = let
    val () = watched(w, dir, "tree/")
in
    change_watch_complete(w)
        andalso is_done(saved(dir, "tree/a", "x"))
        andalso tells_once(w, dir, "tree/a")
end

fun s_no_tree_is_not_complete(dir: string, w: !Watcher >> _): bool = let
    val () = watched(w, dir, "none")
    val missing = change_watch_complete(w)
    val quiet = is_quiet(w)
    val none = need_path("")
    val () = change_watch_tree(w, none)
    val () = buf_free(none)
    val empty = change_watch_complete(w)
    val () = watched(w, dir, "tree")
    val again = change_watch_complete(w)
in
    not(missing) andalso quiet andalso not(empty) andalso again
end

(* Whether the watcher says after a poll that it does not tell of every change. *)
fun is_incomplete_now(w: !Watcher >> _): bool = let
    val p = polled(w)
    val () = polled_free(p)
in
    not(change_watch_complete(w))
end

fun s_removed_tree_is_not_complete(dir: string, w: !Watcher >> _): bool =
    is_done(removed_dir(dir, "tree"))
        andalso is_incomplete_now(w)
        andalso is_done(made_dir(dir, "tree"))
        andalso is_done(saved(dir, "tree/a", "x"))
        andalso is_incomplete_now(w)

(* The path of the root names nothing now, or another directory: what changes there is not told. *)
fun s_renamed_tree_is_not_complete(dir: string, w: !Watcher >> _): bool =
    is_done(renamed(dir, "tree", "moved"))
        andalso is_done(made_dir(dir, "tree"))
        andalso is_done(saved(dir, "tree/a", "x"))
        andalso is_incomplete_now(w)

fun s_tree_whose_directory_is_renamed_is_not_complete(dir: string, w: !Watcher >> _): bool =
    if is_done(made_dir(dir, "above")) andalso is_done(made_dir(dir, "above/tree")) then let
        val () = watched(w, dir, "above/tree")
    in
        change_watch_complete(w)
            andalso is_done(renamed(dir, "above", "moved"))
            andalso is_incomplete_now(w)
    end else
        false

(* ---- Changes that are dropped, and the wake --------------------------------------------------------- *)

fun renamed_often{n:nat} .<n>. (dir: string, n: int(n)): bool =
    if n = 0 then
        true
    else if is_done(renamed(dir, "tree/a", "tree/b")) then (
        if is_done(renamed(dir, "tree/b", "tree/a")) then
            renamed_often(dir, n - 1)
        else
            false
    ) else
        false

(* More changes than the system holds: the poll says that some were dropped, and from then on the files have to
   be asked, until the tree is watched anew. *)
fun s_dropped_changes_are_told_as_dropped(dir: string, w: !Watcher >> _): bool =
    if is_done(saved(dir, "tree/a", "x")) andalso renamed_often(dir, changes_too_many()) then let
        val p = polled(w)
        val lost = is_lost(p)
        val () = polled_free(p)
        val complete = change_watch_complete(w)
        val later = is_incomplete_now(w)
        val () = watched(w, dir, "tree")
    in
        lost
            andalso not(complete)
            andalso later
            andalso change_watch_complete(w)
            andalso is_quiet(w)
            andalso is_done(saved(dir, "tree/b", "x"))
            andalso tells_once(w, dir, "tree/b")
            andalso change_watch_complete(w)
    end else
        false

fun s_wake_has_news_when_there_are_changes(dir: string, w: !Watcher >> _): bool = let
    val before = wake_has_news(w)
    val made = is_done(saved(dir, "tree/a", "x"))
    val () = changes_settled()
    val now = wake_has_news(w)
    val told = tells_once(w, dir, "tree/a")
    val after = wake_has_news(w)
in
    not(before) andalso made andalso now andalso told andalso not(after)
end

(* ---- The contract --------------------------------------------------------------------------------------- *)

(* The directory of a sentence, with the tree in it. *)
fun place_made(root: string, name: string): Buf = let
    val dir = need_path_in(root, name)
    val () = (
        if is_done(make_dir(buf_cstr(dir))) andalso is_done(made_dir(buf_cstr(dir), "tree")) then
            ()
        else
            println!("event=watch_contract status=failed reason=no_directory path=", buf_cstr(dir))
    ): void
in
    dir
end

fun asked(root: string, name: string, f: string -> bool, errors: &Nat >> _): void = let
    val dir = place_made(root, name)
    val holds = f(buf_cstr(dir))
    val () = buf_free(dir)
in
    sentence(name, holds, errors)
end

(* The sentence f with a watcher of the tree. *)
fun asked_of_watcher(
    root: string,
    name: string,
    f: (string, !Watcher >> _) -> bool,
    errors: &Nat >> _
): void = let
    val dir = place_made(root, name)
    var w: Watcher = change_watch_open()
    val () = watched(w, buf_cstr(dir), "tree")
    val holds = f(buf_cstr(dir), w)
    val () = change_watch_close(w)
    val () = buf_free(dir)
in
    sentence(name, holds, errors)
end

fun watch_contract(root: string, errors: &Nat >> _): void = let
    val () = asked(root, "idle_watcher_tells_nothing", s_idle_watcher_tells_nothing, errors)
    val () =
        asked(root, "open_watcher_watches_nothing_yet", s_open_watcher_watches_nothing_yet, errors)
    val () = asked(root, "two_watchers_are_told_alike", s_two_watchers_are_told_alike, errors)
    val () = asked_of_watcher(root, "quiet_tree_is_complete", s_quiet_tree_is_complete, errors)
    val () = asked_of_watcher(root, "save_is_told_once", s_save_is_told_once, errors)
    val () = asked_of_watcher(root, "removal_is_told", s_removal_is_told, errors)
    val () = asked_of_watcher(
        root,
        "rename_is_told_by_both_names",
        s_rename_is_told_by_both_names,
        errors
    )
    val () = asked_of_watcher(
        root,
        "swap_is_told_twice_by_each_name",
        s_swap_is_told_twice_by_each_name,
        errors
    )
    val () = asked_of_watcher(root, "copy_is_told", s_copy_is_told, errors)
    val () = asked_of_watcher(
        root,
        "directory_is_told_and_watched",
        s_directory_is_told_and_watched,
        errors
    )
    val () = asked_of_watcher(
        root,
        "new_directory_covers_what_it_holds",
        s_new_directory_covers_what_it_holds,
        errors
    )
    val () =
        asked_of_watcher(root, "removed_directory_is_told", s_removed_directory_is_told, errors)
    val () = asked_of_watcher(
        root,
        "renamed_directory_is_told_by_its_new_path",
        s_renamed_directory_is_told_by_its_new_path,
        errors
    )
    val () = asked_of_watcher(
        root,
        "directory_moved_in_is_watched",
        s_directory_moved_in_is_watched,
        errors
    )
    val () = asked_of_watcher(
        root,
        "directory_moved_out_is_watched_no_more",
        s_directory_moved_out_is_watched_no_more,
        errors
    )
    val () = asked_of_watcher(
        root,
        "passing_directory_leaves_the_watcher_whole",
        s_passing_directory_leaves_the_watcher_whole,
        errors
    )
    val () = asked_of_watcher(
        root,
        "directory_named_twice_leaves_the_watcher_whole",
        s_directory_named_twice_leaves_the_watcher_whole,
        errors
    )
    val () = asked_of_watcher(root, "dot_names_are_left_out", s_dot_names_are_left_out, errors)
    val () = asked_of_watcher(
        root,
        "directory_turned_dot_is_left_out",
        s_directory_turned_dot_is_left_out,
        errors
    )
    val () = asked_of_watcher(root, "file_named_tmp_is_told", s_file_named_tmp_is_told, errors)
    val () = asked_of_watcher(
        root,
        "names_are_told_byte_for_byte",
        s_names_are_told_byte_for_byte,
        errors
    )
    val () = asked_of_watcher(root, "deep_change_is_told", s_deep_change_is_told, errors)
    val () = asked_of_watcher(
        root,
        "changes_beside_the_tree_are_not_told",
        s_changes_beside_the_tree_are_not_told,
        errors
    )
    val () = asked_of_watcher(
        root,
        "another_tree_is_watched_instead",
        s_another_tree_is_watched_instead,
        errors
    )
    val () = asked_of_watcher(
        root,
        "slash_after_the_root_changes_no_path",
        s_slash_after_the_root_changes_no_path,
        errors
    )
    val () = asked_of_watcher(root, "no_tree_is_not_complete", s_no_tree_is_not_complete, errors)
    val () = asked_of_watcher(
        root,
        "removed_tree_is_not_complete",
        s_removed_tree_is_not_complete,
        errors
    )
    val () = asked_of_watcher(
        root,
        "renamed_tree_is_not_complete",
        s_renamed_tree_is_not_complete,
        errors
    )
    val () = asked_of_watcher(
        root,
        "tree_whose_directory_is_renamed_is_not_complete",
        s_tree_whose_directory_is_renamed_is_not_complete,
        errors
    )
    val () = asked_of_watcher(
        root,
        "dropped_changes_are_told_as_dropped",
        s_dropped_changes_are_told_as_dropped,
        errors
    )
    val () = asked_of_watcher(
        root,
        "wake_has_news_when_there_are_changes",
        s_wake_has_news_when_there_are_changes,
        errors
    )
in
end

#endif
