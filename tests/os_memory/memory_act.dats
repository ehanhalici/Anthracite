#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "os/changes.sats"
staload "os_memory/memory_tree.sats"
staload "os_memory/memory_act.sats"

implement act_free(a) = let
    fn two_free(a: Buf, b: Buf):<1> void = let
        val () = buf_free(a)
    in
        buf_free(b)
    end
in
    case+ a of
    | ~ActWrites(p, b) => two_free(p, b)
    | ~ActPuts(p, b) => two_free(p, b)
    | ~ActMakesDir(p) => buf_free(p)
    | ~ActLinks(p, q) => two_free(p, q)
    | ~ActRenames(p, q) => two_free(p, q)
    | ~ActRenamesNew(p, q) => two_free(p, q)
    | ~ActSwaps(p, q) => two_free(p, q)
    | ~ActUnlinks(p) => buf_free(p)
    | ~ActRemovesDir(p) => buf_free(p)
    | ~ActCopies(p, q) => two_free(p, q)
    | ~ActKeeps(p, _, _) => buf_free(p)
end

(* ---- The journal --------------------------------------------------------------- *)

fun noted_free{n:nat} .<n>. (xs: Noted(n)):<1> void =
    case+ xs of
    | ~NotedNil() => ()
    | ~NotedCons(_, path, rest) => let
            val () = buf_free(path)
        in
            noted_free(rest)
        end

implement journal_make() = JournalOf(NotedNil(), 0, 0, 0)

implement journal_free(j) = let
    val+ ~JournalOf(noted, _, _, _) = j
in
    noted_free(noted)
end

implement journal_latest(j) = let
    val+ JournalOf(_, _, latest, _) = j
in
    latest
end

(* One more change; the full journal is emptied, and this change is dropped with the others. *)
fn noted(j: !Journal >> _, path: Buf):<1> void = let
    val+ @JournalOf(held, count, latest, dropped) = j
    val number = (
        if latest < SZ_MAX_VALUE then
            latest + 1
        else
            latest
    ): Sz
    val () = latest := number
in
    if count < JOURNAL_ROOM then let
        val () = held := NotedCons(number, path, held)
        val () = count := count + 1
        prval () = fold@(j)
    in
    end else let
        val () = noted_free(held)
        val () = buf_free(path)
        val () = held := NotedNil()
        val () = count := 0
        val () = dropped := number
        prval () = fold@(j)
    in
    end
end

fun noted_after{n,k:nat | n + k <= 1024} .<n>. (
    xs: !Noted(n),
    since: Sz,
    changes: Changes(k),
    k: int(k)
):<1> [m:nat | m <= n + k] @(Changes(m), int(m)) =
    case+ xs of
    | NotedNil() => @(changes, k)
    | NotedCons(number, path, rest) =>
        if number <= since then
            @(changes, k)
        else
            noted_after(rest, since, ChangesCons(need_path_of(path), changes), k + 1)

implement journal_after(j, since) = let
    val+ JournalOf(held, _, _, dropped) = j
    val @(changes, count) = noted_after(held, since, ChangesNil(), 0)
in
    WatchReadOf(changes, count, dropped > since)
end

(* ---- The changes --------------------------------------------------------------- *)

fn entry_noted(t: !Tree, j: !Journal >> _, id: NodeId):<1> void = noted(j, tree_path(t, id))

(* A new entry where there is none. *)
fn entry_made(
    t: !Tree >> _,
    j: !Journal >> _,
    path: string,
    kind: NodeKind,
    bytes: Buf
):<1> bool = let
    val @(dir, name) = tree_place(t, path)
in
    if dir <= NO_NODE then let
        val () = buf_free(name)
        val () = buf_free(bytes)
    in
        false
    end else if tree_in(t, dir, name) > NO_NODE then let
        val () = buf_free(name)
        val () = buf_free(bytes)
    in
        false
    end else let
        val id = tree_add(t, dir, name, kind, bytes)
        val () = entry_noted(t, j, id)
    in
        true
    end
end

(* The entry of that number is gone. *)
fn entry_dropped(t: !Tree >> _, j: !Journal >> _, id: NodeId):<1> void = let
    val () = entry_noted(t, j, id)
in
    tree_drop(t, id)
end

fn put(t: !Tree >> _, j: !Journal >> _, path: string, bytes: Buf):<1> bool = let
    val there = tree_at(t, path, LinkItself())
in
    case+ tree_is(t, there) of
    | IsNothing() => entry_made(t, j, path, NodeFile(), bytes)
    | IsDir() => let
            val () = buf_free(bytes)
        in
            false
        end
    | IsFile() => let
            val () = tree_drop(t, there)
        in
            entry_made(t, j, path, NodeFile(), bytes)
        end
    | IsLink() => let
            val () = tree_drop(t, there)
        in
            entry_made(t, j, path, NodeFile(), bytes)
        end
end

fn written(t: !Tree >> _, j: !Journal >> _, path: string, bytes: Buf):<1> bool = let
    val there = tree_at(t, path, LinkFollowed())
in
    case+ tree_is(t, there) of
    | IsFile() => let
            val () = tree_rewrite(t, there, bytes)
            val () = entry_noted(t, j, there)
        in
            true
        end
    | IsNothing() => entry_made(t, j, path, NodeFile(), bytes)
    | IsLink() => entry_made(t, j, path, NodeFile(), bytes)
    | IsDir() => let
            val () = buf_free(bytes)
        in
            false
        end
end

(* The entry of that number under the name of path, where nothing is any more. *)
fn entry_moved(t: !Tree >> _, j: !Journal >> _, id: NodeId, path: string):<1> bool = let
    val @(dir, name) = tree_place(t, path)
in
    if dir <= NO_NODE then let
        val () = buf_free(name)
    in
        false
    end else if tree_is_below(t, dir, id) then let
        (* a directory does not go into itself *)
        val () = buf_free(name)
    in
        false
    end else let
        val () = entry_noted(t, j, id)
        val () = tree_move(t, id, dir, name)
        val () = entry_noted(t, j, id)
    in
        true
    end
end

fn renamed_new(t: !Tree >> _, j: !Journal >> _, src: string, dst: string):<1> bool = let
    val id = tree_at(t, src, LinkItself())
in
    if id <= ROOT_NODE then
        false
    else if tree_at(t, dst, LinkItself()) > NO_NODE then
        false
    else
        entry_moved(t, j, id, dst)
end

(* Over a file or a link a file or a link goes; a directory only to a name that is free. *)
fn renamed_over(t: !Tree >> _, j: !Journal >> _, id: NodeId, there: NodeId, dst: string):<1> bool =
    case+ tree_is(t, id) of
    | IsNothing() => false
    | IsDir() => false
    | IsFile() => let
            val () = tree_drop(t, there)
        in
            entry_moved(t, j, id, dst)
        end
    | IsLink() => let
            val () = tree_drop(t, there)
        in
            entry_moved(t, j, id, dst)
        end

fn renamed(t: !Tree >> _, j: !Journal >> _, src: string, dst: string):<1> bool = let
    val id = tree_at(t, src, LinkItself())
    val there = tree_at(t, dst, LinkItself())
in
    if id <= ROOT_NODE then
        false
    else if id = there then
        true
    else
        case+ tree_is(t, there) of
        | IsNothing() => entry_moved(t, j, id, dst)
        | IsDir() => false
        | IsFile() => renamed_over(t, j, id, there, dst)
        | IsLink() => renamed_over(t, j, id, there, dst)
end

(* Both are there and neither lies in the other. The program counts on how often a path is told of
   (effect/need.sats OwnChanges): twice for each of the two. *)
fn swapped(t: !Tree >> _, j: !Journal >> _, a: string, b: string):<1> bool = let
    val one = tree_at(t, a, LinkItself())
    val other = tree_at(t, b, LinkItself())
    val apart = (
        if one <= ROOT_NODE then
            false
        else if other <= ROOT_NODE then
            false
        else if tree_is_below(t, one, other) then
            false
        else
            not(tree_is_below(t, other, one))
    ): bool
in
    if apart then let
        val @(dir_a, name_a) = tree_place(t, a)
        val @(dir_b, name_b) = tree_place(t, b)
        val () = entry_noted(t, j, one)
        val () = entry_noted(t, j, other)
        val () = tree_move(t, one, dir_b, name_b)
        val () = tree_move(t, other, dir_a, name_a)
        val () = entry_noted(t, j, one)
        val () = entry_noted(t, j, other)
    in
        true
    end else
        false
end

fn unlinked(t: !Tree >> _, j: !Journal >> _, path: string):<1> bool = let
    val id = tree_at(t, path, LinkItself())
in
    case+ tree_is(t, id) of
    | IsNothing() => false
    | IsDir() => false
    | IsFile() => let
            val () = entry_dropped(t, j, id)
        in
            true
        end
    | IsLink() => let
            val () = entry_dropped(t, j, id)
        in
            true
        end
end

fn dir_removed(t: !Tree >> _, j: !Journal >> _, path: string):<1> bool = let
    val id = tree_at(t, path, LinkItself())
in
    case+ tree_is(t, id) of
    | IsNothing() => false
    | IsFile() => false
    | IsLink() => false
    | IsDir() =>
        if id <= ROOT_NODE then
            false
        else if tree_is_empty(t, id) then let
            val () = entry_dropped(t, j, id)
        in
            true
        end else
            false
end

fn copied(t: !Tree >> _, j: !Journal >> _, src: string, dst: string):<1> bool = let
    val id = tree_at(t, src, LinkItself())
in
    case+ tree_is(t, id) of
    | IsNothing() => false
    | IsDir() => false
    | IsLink() => false
    | IsFile() =>
        case+ tree_bytes(t, id) of
        | ~None_vt() => false
        | ~Some_vt(bytes) => entry_made(t, j, dst, NodeFile(), bytes)
end

fn kept(t: !Tree >> _, path: string, seconds: llint, nanoseconds: SubSecond):<1> bool = let
    val id = tree_at(t, path, LinkFollowed())
in
    case+ tree_is(t, id) of
    | IsNothing() => false
    | IsLink() => false
    | IsDir() => let
            val () = tree_keep(t, id, seconds, nanoseconds)
        in
            true
        end
    | IsFile() => let
            val () = tree_keep(t, id, seconds, nanoseconds)
        in
            true
        end
end

(* The answer, once the path is let go. *)
fn answered(path: Buf, r: bool):<1> bool = let
    val () = buf_free(path)
in
    r
end

fn answered_both(a: Buf, b: Buf, r: bool):<1> bool = let
    val () = buf_free(a)
in
    answered(b, r)
end

implement act_done(t, j, a) =
    case+ a of
    | ~ActWrites(p, bytes) => let
            val r = written(t, j, buf_cstr(p), bytes)
        in
            answered(p, r)
        end
    | ~ActPuts(p, bytes) => let
            val r = put(t, j, buf_cstr(p), bytes)
        in
            answered(p, r)
        end
    | ~ActMakesDir(p) => let
            val r = entry_made(t, j, buf_cstr(p), NodeDir(), need_path(""))
        in
            answered(p, r)
        end
    | ~ActLinks(target, p) => let
            val r = entry_made(t, j, buf_cstr(p), NodeLink(), target)
        in
            answered(p, r)
        end
    | ~ActRenames(p, q) => let
            val r = renamed(t, j, buf_cstr(p), buf_cstr(q))
        in
            answered_both(p, q, r)
        end
    | ~ActRenamesNew(p, q) => let
            val r = renamed_new(t, j, buf_cstr(p), buf_cstr(q))
        in
            answered_both(p, q, r)
        end
    | ~ActSwaps(p, q) => let
            val r = swapped(t, j, buf_cstr(p), buf_cstr(q))
        in
            answered_both(p, q, r)
        end
    | ~ActUnlinks(p) => let
            val r = unlinked(t, j, buf_cstr(p))
        in
            answered(p, r)
        end
    | ~ActRemovesDir(p) => let
            val r = dir_removed(t, j, buf_cstr(p))
        in
            answered(p, r)
        end
    | ~ActCopies(p, q) => let
            val r = copied(t, j, buf_cstr(p), buf_cstr(q))
        in
            answered_both(p, q, r)
        end
    | ~ActKeeps(p, seconds, nanoseconds) => let
            val r = kept(t, buf_cstr(p), seconds, nanoseconds)
        in
            answered(p, r)
        end
