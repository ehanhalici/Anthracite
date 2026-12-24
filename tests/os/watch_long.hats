#ifndef ANTHRACITE_WATCH_LONG_HATS
#define ANTHRACITE_WATCH_LONG_HATS

(* The sentences of the contract of os/change_watch.sats that take many changes; the includer has the others
   (watch_contract.hats), whose words these are written with. *)

(* How many times PASSING_AT_ONCE directories come and go: more in all than the system watches at once. *)
extern fun passing_rounds(): Nat

(* What a poll that says that changes were dropped means where no more were made than a system holds. *)
datatype LossIs =
    | LossIsWrong
    (* the system counts what was polled as well: the tree is watched anew then *)
    | LossIsMet

extern fun loss_is(): LossIs

(* ---- Directories that come and go --------------------------------------------------------- *)

(* The name of the kth directory of a round. *)
fun passing_name(k: natLt(1000)): Buf = let
    var name: Buf = text_buf("tree/geçici")
    val () = buf_push(name, 48 + k / 100)
    val () = buf_push(name, 48 + nmod(k / 10, 10))
    val () = buf_push(name, 48 + nmod(k, 10))
    val () = buf_terminate(name)
in
    name
end

fun passing_done{n:nat | n <= 1000} .<n>. (
    dir: string,
    n: int(n),
    f: (string, string) -> Effected
): bool =
    if n = 0 then
        true
    else let
        val name = passing_name(n - 1)
        val done = is_done(f(dir, buf_cstr(name)))
        val () = buf_free(name)
    in
        if done then
            passing_done(dir, n - 1, f)
        else
            false
    end

macdef PASSING_AT_ONCE = 250

(* So many directories are made, told, removed and told, left times. *)
fun they_pass{n:nat} .<n>. (dir: string, w: !Watcher >> _, left: int(n)): bool =
    if left = 0 then
        true
    else if passing_done(dir, PASSING_AT_ONCE, made_dir)
        andalso tells_of(w, dir, "tree/geçici000")
        andalso is_done(made_empty(dir, "tree/geçici000/a"))
        andalso tells_once(w, dir, "tree/geçici000/a")
        andalso is_done(unlinked(dir, "tree/geçici000/a"))
        andalso passing_done(dir, PASSING_AT_ONCE, removed_dir)
        andalso tells_of(w, dir, "tree/geçici000")
        andalso change_watch_complete(w)
    then
        they_pass(dir, w, left - 1)
    else
        false

(* A directory that is gone takes no place: those that come after as many as a watcher has places for are watched as
   the first ones were. *)
fun s_directories_come_and_go(dir: string, w: !Watcher >> _): bool =
    they_pass(dir, w, passing_rounds())
        andalso is_quiet(w)
        andalso is_done(made_dir(dir, "tree/son"))
        andalso tells_once(w, dir, "tree/son")
        andalso is_done(made_empty(dir, "tree/son/a"))
        andalso tells_once(w, dir, "tree/son/a")
        andalso change_watch_complete(w)

(* Directories and files are made, moved, swapped and removed in an order drawn at random, some of them outside
   the tree or by dot names, and polled now and then. The orders are the same on every run. *)

(* ---- What is drawn ---------------------------------------------------------------------- *)

typedef Seed = natLt(65536)

(* One of 0 .. n-1; the low bits of such a sequence repeat soon and are left out. *)
fun drawn{n:pos}(seed: &Seed >> _, n: int(n)): natLt(n) = let
    val () = seed := nmod(seed * 25173 + 13849, 65536)
in
    nmod(seed / 16, n)
end

fun name_drawn(seed: &Seed >> _): string = let
    val k = drawn(seed, 10)
in
    if k < 3 then
        "/a"
    else if k < 6 then
        "/b"
    else if k < 9 then
        "/c"
    else
        "/.h"
end

fun names_drawn{n:nat} .<n>. (seed: &Seed >> _, path: &Buf >> _, n: int(n)): void =
    if n > 0 then let
        val () = buf_push_cstr(path, name_drawn(seed))
    in
        names_drawn(seed, path, n - 1)
    end else
        buf_terminate(path)

(* A path of up to three names, in the tree more often than beside it. *)
fun path_drawn(seed: &Seed >> _): Buf = let
    val top = (if drawn(seed, 4) = 0 then "out" else "tree"): string
    var path: Buf = text_buf(top)
    val () = names_drawn(seed, path, 1 + drawn(seed, 3))
in
    path
end

(* ---- What the next poll has to tell of -------------------------------------------------- *)

datavtype DueList(int) =
    | DueNone(0) of ()
    | {n:nat} DueOf(n + 1) of (Buf, DueList(n))

vtypedef Due = [n:nat] DueList(n)

(* Whether a name of the path starts with a dot. *)
fun is_hidden_after{n:nat} .<n>. (path: !Buf, i: Nat, left: int(n)): bool =
    if left = 0 then
        false
    else let
        val slash = buf_find_byte(path, i, buf_len(path), 47)
    in
        if slash < 0 then
            false
        else if buf_byte_is(path, slash + 1, 46) then
            true
        else
            is_hidden_after(path, slash + 1, left - 1)
    end

fun is_in_tree(path: !Buf): bool =
    if buf_has_str_at(path, 0, "tree/") then
        not(is_hidden_after(path, 0, 8))
    else
        false

fun due_with(due: Due, path: Buf): Due =
    if is_in_tree(path) then
        DueOf(path, due)
    else let
        val () = buf_free(path)
    in
        due
    end

(* Every path that is due, or a directory it lies in, was told; the list is let go. *)
fun due_is_told(p: !Polled, dir: string, due: Due): bool = let
    fun walk{n:nat} .<n>. (p: !Polled, dir: string, due: DueList(n), whole: bool): bool =
        case+ due of
        | ~DueNone() => whole
        | ~DueOf(path, rest) => let
                val covered = is_covered(p, dir, buf_cstr(path))
                val () =
                    if covered then
                        ()
                    else
                        println!("event=watch_random status=failed untold=", buf_cstr(path))
                val () = buf_free(path)
            in
                walk(p, dir, rest, whole andalso covered)
            end
in
    walk(p, dir, due, true)
end

(* ---- One change ------------------------------------------------------------------------- *)

fun one_path(done: Effected, path: Buf, due: Due): Due =
    if is_done(done) then
        due_with(due, path)
    else let
        val () = buf_free(path)
    in
        due
    end

(* A name that took its own place changed nothing. *)
fun two_paths(done: Effected, a: Buf, b: Buf, due: Due): Due =
    if is_done(done) andalso not(cstr_same(buf_cstr(a), buf_cstr(b))) then
        due_with(due_with(due, a), b)
    else let
        val () = buf_free(a)
        val () = buf_free(b)
    in
        due
    end

(* A change that may well fail: nothing is due then. *)
fun changed(dir: string, seed: &Seed >> _, due: Due): Due = let
    val what = drawn(seed, 16)
    val a = path_drawn(seed)
in
    if what < 6 then
        one_path(made_dir(dir, buf_cstr(a)), a, due)
    else if what < 7 then
        one_path(removed_dir(dir, buf_cstr(a)), a, due)
    else if what < 9 then
        one_path(made_empty(dir, buf_cstr(a)), a, due)
    else if what < 10 then
        one_path(unlinked(dir, buf_cstr(a)), a, due)
    else let
        val b = path_drawn(seed)
    in
        if what < 15 then
            two_paths(renamed(dir, buf_cstr(a), buf_cstr(b)), a, b, due)
        else
            two_paths(swapped(dir, buf_cstr(a), buf_cstr(b)), a, b, due)
    end
end

fun changed_often{n:nat} .<n>. (dir: string, seed: &Seed >> _, due: Due, n: int(n)): Due =
    if n = 0 then
        due
    else
        changed_often(dir, seed, changed(dir, seed, due), n - 1)

(* ---- Whether every directory is known by its path ------------------------------------------ *)

(* The change made in every directory: one of a directory, which unlike a file's waits for no disk. *)
datatype Probe =
    | ProbeMade
    | ProbeRemoved

fun probe_done(probe: Probe, dir: string, name: string): Effected =
    case+ probe of
    | ProbeMade() => made_dir(dir, name)
    | ProbeRemoved() => removed_dir(dir, name)

(* The kth of the paths below top: up to three names, the digits of k in base 5 with 0 for none. None when a name
   would follow none. *)
fun path_numbered(top: string, k: natLt(125)): Option_vt(Buf) = let
    fun put(path: &Buf >> _, digit: natLt(5)): void =
        if digit = 1 then
            buf_push_cstr(path, "/a")
        else if digit = 2 then
            buf_push_cstr(path, "/b")
        else if digit = 3 then
            buf_push_cstr(path, "/c")
        else if digit = 4 then
            buf_push_cstr(path, "/.h")

    val first = nmod(k, 5)
    val second = nmod(k / 5, 5)
    val third = k / 25
in
    if first = 0 andalso second + third > 0 then
        None_vt()
    else if second = 0 andalso third > 0 then
        None_vt()
    else let
        var path: Buf = text_buf(top)
        val () = put(path, first)
        val () = put(path, second)
        val () = put(path, third)
        val () = buf_terminate(path)
    in
        Some_vt(path)
    end
end

(* The probe in the directory path, if there is one; it is due when that is in the tree. *)
fun probed_in(dir: string, probe: Probe, path: Buf, due: Due): Due =
    if is_dir_there(dir, buf_cstr(path)) then let
        var inside: Buf = path
        val () = buf_push_cstr(inside, "/probe")
        val () = buf_terminate(inside)
    in
        one_path(probe_done(probe, dir, buf_cstr(inside)), inside, due)
    end else let
        val () = buf_free(path)
    in
        due
    end

(* The probe in the directory top and in those below it: the first k paths. *)
fun probed{k:nat | k <= 125} .<k>. (
    dir: string,
    probe: Probe,
    top: string,
    k: int(k),
    due: Due
): Due =
    if k = 0 then
        due
    else
        case+ path_numbered(top, k - 1) of
        | ~None_vt() => probed(dir, probe, top, k - 1, due)
        | ~Some_vt(path) => probed(dir, probe, top, k - 1, probed_in(dir, probe, path, due))

(* Every path that is due was told once, and as many as were told; the list is let go. *)
fun due_is_all(p: !Polled, dir: string, due: Due): bool = let
    fun walk{k:nat} .<k>. (p: !Polled, dir: string, due: DueList(k), n: Nat, whole: bool): bool =
        case+ due of
        | ~DueNone() => let
                val all = told_in_all(p)
                val () =
                    if all = n then
                        ()
                    else
                        println!("event=watch_random status=failed due=", n, " told=", all)
            in
                whole andalso all = n
            end
        | ~DueOf(path, rest) => let
                val times = told(p, dir, buf_cstr(path))
                val () =
                    if times = 1 then
                        ()
                    else
                        println!(
                            "event=watch_random status=failed path=",
                            buf_cstr(path),
                            " times=",
                            times
                        )
                val () = buf_free(path)
            in
                walk(p, dir, rest, n + 1, whole andalso times = 1)
            end
in
    walk(p, dir, due, 0, true)
end

datatype RoundIs =
    | RoundHolds
    | RoundBroken
    (* the poll says that changes were dropped: nothing is known of what it did not tell *)
    | RoundLost

fun round_of(holds: bool): RoundIs = if holds then RoundHolds() else RoundBroken()

(* The poll, and whether it told of what is due as f has it; both are let go. *)
fun round_read(p: Polled, dir: string, due: Due, f: (!Polled, string, Due) -> bool): RoundIs = let
    val lost = is_lost(p)
    val told = f(p, dir, due)
    val () = polled_free(p)
in
    if lost then RoundLost() else round_of(told)
end

(* A change in every directory of the tree is told by the path it has now, once, and none made beside the tree
   or behind a dot name is. *)
fun probe_round(dir: string, w: !Watcher >> _, probe: Probe): RoundIs = let
    val beside = probed(dir, probe, "out", 125, DueNone())
    val due = probed(dir, probe, "tree", 125, beside)
in
    round_read(polled(w), dir, due, due_is_all)
end

(* ---- The orders ----------------------------------------------------------------------------- *)

fun change_round(dir: string, w: !Watcher >> _, seed: &Seed >> _): RoundIs = let
    val due = changed_often(dir, seed, DueNone(), 1 + drawn(seed, 12))
in
    round_read(polled(w), dir, due, due_is_told)
end

(* The rounds one after the other as long as they hold. *)
fun next_probe(dir: string, w: !Watcher >> _, was: RoundIs, probe: Probe): RoundIs =
    case+ was of
    | RoundHolds() => probe_round(dir, w, probe)
    | RoundBroken() => RoundBroken()
    | RoundLost() => RoundLost()

(* A tree nothing is known of any more is watched anew. *)
fun is_met_loss(dir: string, w: !Watcher >> _): bool =
    case+ loss_is() of
    | LossIsWrong() => false
    | LossIsMet() => let
            val told = not(change_watch_complete(w))
            val () = watched(w, dir, "tree")
        in
            told andalso change_watch_complete(w)
        end

fun rounds_hold{n:nat} .<n>. (dir: string, w: !Watcher >> _, seed: &Seed >> _, left: int(n)): bool =
    if left = 0 then
        true
    else let
        val before = seed
        val r = change_round(dir, w, seed)
        val r = next_probe(dir, w, r, ProbeMade())
        val r = next_probe(dir, w, r, ProbeRemoved())
        val holds = (
            case+ r of
            | RoundHolds() => change_watch_complete(w)
            | RoundBroken() => false
            | RoundLost() => is_met_loss(dir, w)
        ): bool
    in
        if holds then
            rounds_hold(dir, w, seed, left - 1)
        else let
            val () = println!("event=watch_random status=failed left=", left, " seed=", before)
        in
            false
        end
    end

macdef RANDOM_ROUNDS = 400

fun s_changes_in_any_order(dir: string, w: !Watcher >> _): bool = let
    var seed: Seed = 1
in
    is_done(made_dir(dir, "out")) andalso rounds_hold(dir, w, seed, RANDOM_ROUNDS)
end

fun watch_contract_long(root: string, errors: &Nat >> _): void = let
    val () = asked_of_watcher(root, "directories_come_and_go", s_directories_come_and_go, errors)
in
    asked_of_watcher(root, "changes_in_any_order", s_changes_in_any_order, errors)
end

#endif
