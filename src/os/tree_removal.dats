#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "effect/need.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os/tree_removal.sats"

(* The open directories of the removal, innermost first: handle, and name in the one around it (the
   root's: its path). *)
datavtype Walk(int) =
    | WalkEnd(0) of ()
    | {s:nat} WalkIn(s + 1) of (ptr, Buf, Walk(s))

fun walk_free{s:nat} .<s>. (walk: Walk(s)):<1> void =
    case+ walk of
    | ~WalkEnd() => ()
    | ~WalkIn(listing, name, outer) => let
            val () = dir_close(listing)
            val () = buf_free(name)
        in
            walk_free(outer)
        end

(* The directory the innermost one's entries are in: for the root none, its name is a path. *)
fn walk_place{s:nat}(walk: !Walk(s)):<> ptr =
    case+ walk of
    | WalkEnd() => the_null_ptr
    | WalkIn(listing, _, _) => listing

fun cuts_free{n:nat} .<n>. (cuts: Listings(n)):<!wrt> void =
    case+ cuts of
    | ~ListingsWhole() => ()
    | ~ListingCut(_, more) => cuts_free(more)

implement listings_cut_free(cuts) = cuts_free(cuts)

(* The listings that broke off, the last met first, put right way round. *)
fun cuts_turned{n,m:nat} .<n>. (cuts: Listings(n), turned: Listings(m)):<1> ListingsCut =
    case+ cuts of
    | ~ListingsWhole() => turned
    | ~ListingCut(e, before) => cuts_turned(before, ListingCut(e, turned))

fn cuts_told(cuts: ListingsCut):<1> ListingsCut = cuts_turned(cuts, ListingsWhole())

(* Whether the directory is open. The reason it is not is let go: an empty directory needs no listing
   to be removed, and the removal that is tried then says itself whether the directory stays. *)
fn is_opened{l:addr}(opening: DirOpening(l)):<1> bool(l > null) =
    case+ opening of
    | ~DirIsOpen() => true
    | ~DirIsAbsent() => false
    | ~DirNotOpened(_) => false

fn is_dot_name(name: !Buf):<1> bool = let
    val c_name = buf_cstr(name)
in
    cstr_same(c_name, ".") orelse cstr_same(c_name, "..")
end

(* One entry of the innermost directory per step, which the budget bounds. *)
fnx walk_steps{b:nat}{d:pos | d <= TREE_DEPTH_MAX}{s:pos | s <= d} .<b,3>. (
    left: Budget(b),
    walk: Walk(s),
    open_now: int(s),
    depth: int(d),
    cuts: ListingsCut
):<1> TreeRemoval =
    case+ budget_check(left) of
    | BudgetExhausted() => let
            val () = walk_free(walk)
        in
            TreeTooLarge(cuts_told(cuts))
        end
    | BudgetLeft() => let
            val room = bufn_make(DIR_NAME_BYTES)
            val entry = dir_next_entry(walk_place(walk), room, DIR_NAME_BYTES)
            val name = buf_index_close(room)
            val () = buf_trim_nul(name)
            val () = buf_terminate(name)
        in
            case+ entry of
            | ~DirNextEnd() => walk_out(left, walk, open_now, depth, cuts, name)
            | ~DirNextFailed(e) => walk_out(left, walk, open_now, depth, ListingCut(e, cuts), name)
            | ~DirNextSub() => walk_dir(left, walk, open_now, depth, cuts, name)
            | ~DirNextFile() => let
                    (* an entry that stays keeps its directory: the root's removal tells *)
                    val () = effect_free(unlink_in(walk_place(walk), buf_cstr(name)))
                    val () = buf_free(name)
                in
                    walk_steps(budget_spend(left), walk, open_now, depth, cuts)
                end
            | ~DirNextUnknown() => walk_untold(left, walk, open_now, depth, cuts, name)
        end

(* The innermost directory, its entries all met: closed, and removed itself. *)
and walk_out{b,d:pos | d <= TREE_DEPTH_MAX}{s:pos | s <= d} .<b,0>. (
    left: Budget(b),
    walk: Walk(s),
    open_now: int(s),
    depth: int(d),
    cuts: ListingsCut,
    last: Buf
):<1> TreeRemoval = let
    val () = buf_free(last)
    val+ ~WalkIn(listing, name, outer) = walk
    val () = dir_close(listing)
    val gone = remove_dir_in(walk_place(outer), buf_cstr(name))
    val () = buf_free(name)
in
    if open_now > 1 then let
        (* a directory that stays keeps its parent: the root's removal tells *)
        val () = effect_free(gone)
    in
        walk_steps(budget_spend(left), outer, open_now - 1, depth, cuts)
    end else let
        val+ ~WalkEnd() = outer
    in
        TreeWalked(gone, cuts_told(cuts))
    end
end

(* An entry of a kind the listing does not tell. unlink never removes a directory, so one that is still
   there after it is taken as a directory; a link that stays is not entered. *)
and walk_untold{b,d:pos | d <= TREE_DEPTH_MAX}{s:pos | s <= d} .<b,2>. (
    left: Budget(b),
    walk: Walk(s),
    open_now: int(s),
    depth: int(d),
    cuts: ListingsCut,
    name: Buf
):<1> TreeRemoval =
    if is_dot_name(name) then
        walk_dir(left, walk, open_now, depth, cuts, name)
    else
        case+ unlink_in(walk_place(walk), buf_cstr(name)) of
        | ~EffectDone() => let
                val () = buf_free(name)
            in
                walk_steps(budget_spend(left), walk, open_now, depth, cuts)
            end
        | ~EffectFailed(_) => walk_dir(left, walk, open_now, depth, cuts, name)

(* The directory name of the innermost one, entered; one that does not open, or lies too deep, goes when it
   is empty. *)
and walk_dir{b,d:pos | d <= TREE_DEPTH_MAX}{s:pos | s <= d} .<b,1>. (
    left: Budget(b),
    walk: Walk(s),
    open_now: int(s),
    depth: int(d),
    cuts: ListingsCut,
    name: Buf
):<1> TreeRemoval =
    if is_dot_name(name) then let
        val () = buf_free(name)
    in
        walk_steps(budget_spend(left), walk, open_now, depth, cuts)
    end else if open_now < depth then let
        var listing: ptr?
    in
        if is_opened(open_dir_in(walk_place(walk), buf_cstr(name), listing)) then
            walk_steps(budget_spend(left), WalkIn(listing, name, walk), open_now + 1, depth, cuts)
        else
            walk_past(left, walk, open_now, depth, cuts, name)
    end else
        walk_past(left, walk, open_now, depth, cuts, name)

and walk_past{b,d:pos | d <= TREE_DEPTH_MAX}{s:pos | s <= d} .<b,0>. (
    left: Budget(b),
    walk: Walk(s),
    open_now: int(s),
    depth: int(d),
    cuts: ListingsCut,
    name: Buf
):<1> TreeRemoval = let
    (* a directory that stays keeps its parent: the root's removal tells *)
    val () = effect_free(remove_dir_in(walk_place(walk), buf_cstr(name)))
    val () = buf_free(name)
in
    walk_steps(budget_spend(left), walk, open_now, depth, cuts)
end

implement tree_remove(root, depth, entries) = let
    var listing: ptr?
in
    if is_opened(open_dir_in(the_null_ptr, buf_cstr(root), listing)) then
        walk_steps(
            budget_make(entries),
            WalkIn(listing, root, WalkEnd()),
            1,
            depth,
            ListingsWhole()
        )
    else let
        val gone = remove_dir_in(the_null_ptr, buf_cstr(root))
        val () = buf_free(root)
    in
        TreeWalked(gone, ListingsWhole())
    end
end
