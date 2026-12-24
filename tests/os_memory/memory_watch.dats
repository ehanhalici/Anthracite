(* os/change_watch.sats over the journal of the system in memory. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "os/change_watch.sats"
staload "os/changes.sats"
staload "os/wake.sats"
staload "os_memory/os_linux/watch_state.sats"
staload "os_memory/memory_tree.sats"
staload "os_memory/memory_act.sats"
staload "os_memory/memory_os.sats"

macdef SLASH = 47
macdef DOT = 46

(* Whether the system answers the call; every call is asked once. *)
fn is_given(call: MemoryCall): bool = let
    val given = (
        case+ call_begins(call) of
        | CallGoes() => true
        | CallFails() => false
        | CallNotAllowed() => false
    ): bool
    val () = call_ends()
in
    given
end

(* The directory at path, or NO_NODE. *)
fn dir_at(path: !Buf): NodeId = let
    val (lent | tree) = tree_lent()
    prval (at, give_back) = lent
    val id = (
        if buf_len(path) > 0 then
            tree_at(!tree, buf_cstr(path), LinkFollowed())
        else
            NO_NODE
    ): NodeId
    val is = tree_is(!tree, id)
    prval () = give_back(at)
in
    case+ is of
    | IsDir() => id
    | IsFile() => NO_NODE
    | IsLink() => NO_NODE
    | IsNothing() => NO_NODE
end

fn path_of(id: NodeId): Buf = let
    val (lent | tree) = tree_lent()
    prval (at, give_back) = lent
    val path = tree_path(!tree, id)
    prval () = give_back(at)
in
    path
end

fn changes_after(since: Sz): WatchRead = let
    val (lent | journal) = journal_lent()
    prval (at, give_back) = lent
    val read = journal_after(!journal, since)
    prval () = give_back(at)
in
    read
end

implement change_watch_idle() = WatcherIdle()

implement change_watch_open() =
    if is_given(CallWatch()) then
        WatcherOf(need_path(""), NO_NODE, memory_changes(), WatchedPart())
    else let
        val () = println!("event=watch status=unavailable reason=memory")
    in
        WatcherIdle()
    end

implement change_watch_close(w) =
    case+ w of
    | ~WatcherIdle() => ()
    | ~WatcherOf(root, _, _, _) => buf_free(root)

(* The path without a '/' at its end; a lone one stays. *)
fn root_named(root: !Buf): Buf = let
    val size = buf_len(root)
in
    if size > 1 then (
        if buf_byte_is(root, size - 1, SLASH) then
            buf_part(root, 0, size - 1)
        else
            need_path_of(root)
    ) else
        need_path_of(root)
end

implement change_watch_tree(w, root) =
    case+ w of
    | WatcherIdle() => ()
    | @WatcherOf(given, node, since, all) => let
            val () = buf_free(given)
            val () = given := root_named(root)
            val () = node := dir_at(given)
            val () = since := memory_changes()
            val watched = (
                if node > NO_NODE then
                    is_given(CallWatch())
                else
                    false
            ): bool
            val () =
                if watched then
                    all := WatchedWhole()
                else
                    all := WatchedPart()
            prval () = fold@(w)
        in
        end

(* ---- Which changes are the watcher's --------------------------------------------- *)

(* Where in path the part below the directory above starts; ~1 when path does not lie in it. *)
fn below_start(path: !Buf, above: !Buf): [r:int | r >= ~1; r <= SZ_MAX] int(r) = let
    val size = buf_len(above)
in
    if not(buf_byte_is(path, size, SLASH)) then
        ~1
    else if size >= buf_len(path) then
        ~1
    else if buf_range_eq(path, 0, above, 0, size) then
        size + 1
    else
        ~1
end

(* Whether a part of the path from i on has a dot name. *)
fun is_hidden_from{k:nat} .<k>. (path: !Buf, i: Sz, left: int(k)): bool =
    if left = 0 then
        false
    else if buf_byte_is(path, i, DOT) then
        true
    else let
        val cut = buf_find_byte(path, i, buf_len(path), SLASH)
    in
        if cut < 0 then
            false
        else
            is_hidden_from(path, cut + 1, left - 1)
    end

macdef PARTS_MAX = 20000

(* The change of path as the watcher tells it: below the root as that was given. None for one that is not
   in the tree or is hidden. *)
fn change_told(path: !Buf, above: !Buf, given: !Buf): Option_vt(Buf) = let
    val start = below_start(path, above)
in
    if start < 0 then
        None_vt()
    else if is_hidden_from(path, start, PARTS_MAX) then
        None_vt()
    else let
        val name = buf_part(path, start, buf_len(path))
        val told = need_path_in(buf_cstr(given), buf_cstr(name))
        val () = buf_free(name)
    in
        Some_vt(told)
    end
end

fun changes_told{n,k:nat | n + k <= SZ_MAX} .<n>. (
    xs: Changes(n),
    above: !Buf,
    given: !Buf,
    told: Changes(k),
    k: int(k)
): [m:nat | m <= n + k] @(Changes(m), int(m)) =
    case+ xs of
    | ~ChangesNil() => @(told, k)
    | ~ChangesCons(path, rest) => let
            val change = change_told(path, above, given)
            val () = buf_free(path)
        in
            case+ change of
            | ~None_vt() => changes_told(rest, above, given, told, k)
            | ~Some_vt(p) => changes_told(rest, above, given, ChangesCons(p, told), k + 1)
        end

(* The changes since the last poll that the watcher tells of. *)
fn watcher_read(given: !Buf, node: Sz, since: Sz): WatchRead = let
    val+ ~WatchReadOf(changes, held, lost) = changes_after(since)
in
    if held > SZ_MAX_VALUE then let
        (* more than a journal holds *)
        val () = changes_free(changes)
    in
        WatchReadOf(ChangesNil(), 0, true)
    end else let
        val above = path_of(node)
        val @(told, count) = changes_told(changes, above, given, ChangesNil(), 0)
        val () = buf_free(above)
    in
        WatchReadOf(told, count, lost)
    end
end

fn no_news(): WatchRead = WatchReadOf(ChangesNil(), 0, false)

implement change_watch_poll(w) =
    case+ w of
    | WatcherIdle() => no_news()
    | @WatcherOf(given, node, since, all) =>
        if node <= NO_NODE then let
            prval () = fold@(w)
        in
            no_news()
        end else let
            val+ ~WatchReadOf(changes, count, dropped) = watcher_read(given, node, since)
            val lost = (if is_given(CallPoll()) then dropped else true): bool
            val () = since := memory_changes()
            (* the root is watched for as long as its path names it *)
            val here = dir_at(given) = node
            val () =
                if lost then
                    all := WatchedPart()
                else if here then
                    ()
                else
                    all := WatchedPart()
            prval () = fold@(w)
        in
            WatchReadOf(changes, count, lost)
        end

implement change_watch_complete(w) =
    case+ w of
    | WatcherIdle() => false
    | WatcherOf(_, _, _, all) =>
        case+ all of
        | WatchedWhole() => true
        | WatchedPart() => false

(* A wake is a number here: 1 when there are changes to poll, 0 when there are none, ~1 for a watcher that
   never has any. *)
implement change_watch_wake(w) =
    case+ w of
    | WatcherIdle() => ~1
    | WatcherOf(given, node, since, _) =>
        if node <= NO_NODE then
            0
        else let
            val+ ~WatchReadOf(changes, count, lost) = watcher_read(given, node, since)
            val () = changes_free(changes)
        in
            if lost then 1 else if count > 0 then 1 else 0
        end
