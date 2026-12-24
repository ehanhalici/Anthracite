(* The directory of a self test (os/files.sats make_temp_dir): made new under /tmp, the configuration
   directory of the process unless one is named already, and removed when the process exits. The first
   directory made is the one removed; ANTHRACITE_KEEP_SELFTEST_DIR, set to anything, keeps it. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "effect/need.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os_posix/files_c.sats"
#include "foundation/checked_ix.hats"

(* ---- The removal ----

   src/ingress removes a directory the user names; it lies above this one and holds the capability of the
   door, so what a process makes for itself is removed here. Every entry is meant in the directory that is
   open, never by a path, and a symbolic link goes itself: nothing outside the directory is reached. What
   cannot be removed is passed over and keeps the directories it lies in. *)

(* The directories a removal has open below each other, and the entries it meets, at most. *)
stadef WALK_DEPTH = 64

macdef WALK_DEPTH = 64

#define WALK_ENTRIES_MAX 16777216

(* The open directories, the innermost first: its listing, and its name in the one around it (the
   outermost's: its path). *)
datavtype Walk(int) =
    | WalkEnd(0) of ()
    | {s:nat} WalkIn(s + 1) of (ptr, Buf, Walk(s))

fun walk_free{s:nat} .<s>. (walk: Walk(s)): void =
    case+ walk of
    | ~WalkEnd() => ()
    | ~WalkIn(listing, name, outer) => let
            val () = dir_close(listing)
            val () = buf_free(name)
        in
            walk_free(outer)
        end

(* The end of a removal that is only tried: an entry that stays keeps its directory, and that is all that
   comes of it. *)
fn tried_free(r: Effected): void =
    case+ r of
    | ~EffectDone() => ()
    | ~EffectFailed(_) => ()

(* The directory the innermost one is in; for the outermost none, its name is a path. *)
fn walk_place{s:nat}(walk: !Walk(s)): ptr =
    case+ walk of
    | WalkEnd() => the_null_ptr
    | WalkIn(listing, _, _) => listing

(* Whether the directory name in place is open now. *)
fn opens(place: ptr, name: string, listing: &ptr? >> ptr(l)): #[l:agez] bool(l > null) =
    case+ open_dir_in(place, name, listing) of
    | ~DirIsOpen() => true
    | ~DirIsAbsent() => false
    | ~DirNotOpened(_) => false

fn is_dot_name(name: !Buf): bool = let
    val c_name = buf_cstr(name)
in
    cstr_same(c_name, ".") orelse cstr_same(c_name, "..")
end

(* One entry of the innermost directory per step. *)
fnx walk_steps{b:nat}{s:nat | s <= WALK_DEPTH} .<b,3>. (
    left: Budget(b),
    walk: Walk(s),
    depth: int(s)
): void =
    case+ budget_check(left) of
    | BudgetExhausted() => walk_free(walk)
    | BudgetLeft() => (
            case+ walk of
            | ~WalkEnd() => ()
            | WalkIn(_, _, _) => walk_entry(left, walk, depth)
        )

and walk_entry{b,s:pos | s <= WALK_DEPTH} .<b,2>. (
    left: Budget(b),
    walk: Walk(s),
    depth: int(s)
): void = let
    val room = bufn_make(DIR_NAME_BYTES)
    val entry = dir_next_entry(walk_place(walk), room, DIR_NAME_BYTES)
    val name = buf_index_close(room)
    val () = buf_trim_nul(name)
    val () = buf_terminate(name)
in
    case+ entry of
    | ~DirNextEnd() => walk_out(left, walk, depth, name)
    (* what was not listed keeps the directory, whose own removal then does nothing *)
    | ~DirNextFailed(_) => walk_out(left, walk, depth, name)
    | ~DirNextSub() =>
        if is_dot_name(name) then let
            val () = buf_free(name)
        in
            walk_steps(budget_spend(left), walk, depth)
        end else
            walk_into(left, walk, depth, name)
    | ~DirNextFile() => let
            val () = tried_free(unlink_in(walk_place(walk), buf_cstr(name)))
            val () = buf_free(name)
        in
            walk_steps(budget_spend(left), walk, depth)
        end
    | ~DirNextUnknown() =>
        if is_dot_name(name) then let
            val () = buf_free(name)
        in
            walk_steps(budget_spend(left), walk, depth)
        end else
            (* unlink never removes a directory: what is still there may be one *)
            case+ unlink_in(walk_place(walk), buf_cstr(name)) of
            | ~EffectDone() => let
                    val () = buf_free(name)
                in
                    walk_steps(budget_spend(left), walk, depth)
                end
            | ~EffectFailed(_) => walk_into(left, walk, depth, name)
end

(* The innermost directory, read to its end: closed and removed. *)
and walk_out{b,s:pos | s <= WALK_DEPTH} .<b,1>. (
    left: Budget(b),
    walk: Walk(s),
    depth: int(s),
    last: Buf
): void = let
    val () = buf_free(last)
    val+ ~WalkIn(listing, name, outer) = walk
    val () = dir_close(listing)
    val () = tried_free(remove_dir_in(walk_place(outer), buf_cstr(name)))
    val () = buf_free(name)
in
    walk_steps(budget_spend(left), outer, depth - 1)
end

(* The directory name of the innermost one, entered; one that does not open, or lies too deep, goes when it
   is empty. *)
and walk_into{b,s:pos | s <= WALK_DEPTH} .<b,1>. (
    left: Budget(b),
    walk: Walk(s),
    depth: int(s),
    name: Buf
): void =
    if depth < WALK_DEPTH then let
        var listing: ptr?
    in
        if opens(walk_place(walk), buf_cstr(name), listing) then
            walk_steps(budget_spend(left), WalkIn(listing, name, walk), depth + 1)
        else
            walk_past(left, walk, depth, name)
    end else
        walk_past(left, walk, depth, name)

and walk_past{b,s:pos | s <= WALK_DEPTH} .<b,0>. (
    left: Budget(b),
    walk: Walk(s),
    depth: int(s),
    name: Buf
): void = let
    val () = tried_free(remove_dir_in(walk_place(walk), buf_cstr(name)))
    val () = buf_free(name)
in
    walk_steps(budget_spend(left), walk, depth)
end

(* The directory whose path is in name with everything below it. *)
fn directory_removed(name: Buf): void = let
    var listing: ptr?
in
    if opens(the_null_ptr, buf_cstr(name), listing) then
        walk_steps(budget_make(WALK_ENTRIES_MAX), WalkIn(listing, name, WalkEnd()), 1)
    else let
        val () = tried_free(remove_dir_in(the_null_ptr, buf_cstr(name)))
    in
        buf_free(name)
    end
end

(* ---- The directory ---- *)

macdef SELFTEST_TEMPLATE = "/tmp/anthracite-selftest-XXXXXX"

(* Whether the user asked to keep the directory: the variable is set, and not empty. *)
fn is_kept(): bool = let
    val kept = environment_value("ANTHRACITE_KEEP_SELFTEST_DIR")
in
    if stropt_is_some(kept) then
        not(cstr_is_empty(stropt_unsome(kept)))
    else
        false
end

(* The bytes at p from the one numbered i on, up to a NUL. *)
fun path_pushed{l:addr}{i:nat | i <= SELFTEST_DIR_BYTES} .<SELFTEST_DIR_BYTES-i>. (
    at: !array_v(byte, l, SELFTEST_DIR_BYTES) | p: ptr(l),
    i: int(i),
    path: &Buf >> _
): void =
    if i < SELFTEST_DIR_BYTES then let
        val c = byte_nat(!p.[i])
    in
        if c > 0 then let
            val () = buf_push(path, c)
        in
            path_pushed(at | p, i + 1, path)
        end
    end

fn path_kept_told(): Buf = let
    val (lent | cell) = selftest_dir_cell()
    prval (at, give_back) = lent
    var path: Buf = buf_make(SELFTEST_DIR_BYTES)
    val () = path_pushed(at | cell, 0, path)
    prval () = give_back(at)
    val () = buf_terminate(path)
in
    path
end

(* What the process runs when it exits (os_atexit). *)
fun selftest_dir_exit(): void =
    if is_kept() then
        ()
    else
        directory_removed(path_kept_told())

(* The bytes of s from i on, and a NUL, at p. *)
fun path_kept{l:addr}{n:nat | n < SELFTEST_DIR_BYTES}{i:nat | i <= n} .<n-i>. (
    at: !array_v(byte, l, SELFTEST_DIR_BYTES) | p: ptr(l),
    s: string(n),
    n: int(n),
    i: int(i)
):<!wrt> void =
    if i < n then let
        val () = !p.[i] := byte_of_int(str_byte(s, i))
    in
        path_kept(at | p, s, n, i + 1)
    end else
        !p.[i] := byte_of_int(0)

fn is_first{l:addr}(at: !array_v(byte, l, SELFTEST_DIR_BYTES) | p: ptr(l)):<> bool =
    byte_nat(!p.[0]) = 0

(* The first directory of the process is the one its exit removes. Without the call at exit it stays
   under /tmp, as one that is kept does. *)
fn removal_asked{n:nat | n < SELFTEST_DIR_BYTES}(path: string(n), n: int(n)):<!wrt> void = let
    val (lent | cell) = selftest_dir_cell()
    prval (at, give_back) = lent
    val () =
        if is_first(at | cell) then
            if int_word(os_atexit(selftest_dir_exit)) = 0 then path_kept(at | cell, path, n, 0)
    prval () = give_back(at)
in
end

(* The template and its NUL into dst, whose room holds them. *)
fun template_put{c,n:nat | n < c; n < SELFTEST_DIR_BYTES}{i:nat | i <= n} .<n-i>. (
    dst: !BufN(c),
    s: string(n),
    n: int(n),
    i: int(i)
):<!wrt> void =
    if i < n then let
        val () = bufn_set(dst, i, str_byte(s, i))
    in
        template_put(dst, s, n, i + 1)
    end else
        bufn_set(dst, i, 0)

(* The new directory whose path is at dst, taken for the self test: its configuration is there, never the
   user's own. *)
fn directory_taken(path: string):<!wrt> Effected =
    if int_word(os_setenv("ANTHRACITE_CONFIG_DIR", path, 0)) = 0 then let
        val path = airlock_string(path)
        val length = string1_length(path)
        val () = if length < i2sz(SELFTEST_DIR_BYTES) then removal_asked(path, sz2i(length))
    in
        EffectDone()
    end else let
        (* no action: a self test without a configuration of its own does not start *)
        val () = seen_int(int_word(os_rmdir(path)))
    in
        EffectFailed(IngressIoFailed())
    end

(* The path of the new directory is at dst, whose room holds the template. *)
fn directory_made{c:nat | c >= SELFTEST_DIR_BYTES}(dst: !BufN(c)):<!wrt> Effected = let
    val template = SELFTEST_TEMPLATE
    val () = template_put(dst, template, sz2i(string1_length(template)), 0)
    val path = os_mkdtemp(bufn_ptr(dst))
in
    if stropt_is_some(path) then
        directory_taken(stropt_unsome(path))
    else
        EffectFailed(IngressIoFailed())
end

(* A failure leaves no path behind. *)
fn path_or_none{c:pos}(dst: !BufN(c), made: Effected):<!wrt> Effected =
    case+ made of
    | ~EffectDone() => EffectDone()
    | ~EffectFailed(e) => let
            val () = bufn_set(dst, 0, 0)
        in
            EffectFailed(e)
        end

fn directory_in{c:nat}(dst: !BufN(c)):<!wrt> Effected = let
    val room = bufn_capacity(dst)
in
    if room >= SELFTEST_DIR_BYTES then
        path_or_none(dst, directory_made(dst))
    else
        EffectFailed(IngressIoFailed())
end

implement make_temp_dir(dst) = let
    val () = buf_index_borrow(dst)
    val made = directory_in(dst)
    val () = buf_unindex_borrow(dst)
in
    made
end
