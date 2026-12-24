(* A directory removed with everything below it, over os/files.sats. *)
staload "mem.sats"
staload "effect/need.sats"

(* The listings that broke off, the first met first. An entry such a listing did not tell of keeps its
   directory, so the end of the removal tells of it too. *)
datavtype Listings(int) =
    | ListingsWhole(0) of ()
    | {n:nat} ListingCut(n + 1) of (IngressError, Listings(n))

vtypedef ListingsCut = [n:nat] Listings(n)

fun listings_cut_free{n:nat}(cuts: Listings(n)):<!wrt> void

datavtype TreeRemoval =
    (* what came of the removal of root itself: done means that nothing of the tree is left *)
    | TreeWalked of (Effected, ListingsCut)
    (* more entries than were allowed: part of the tree is gone *)
    | TreeTooLarge of ListingsCut

stadef TREE_DEPTH_MAX = 1073741824

macdef TREE_DEPTH_MAX = 1073741824

typedef TreeDepth = [d:pos | d <= TREE_DEPTH_MAX] int(d)

(* Each directory is listed and every entry ("." and ".." skipped) removed where the listing meets
   it: a subdirectory with its tree, anything else by its name, so a symbolic link goes and what it
   names stays. Every entry is meant in the directory that is open (open_dir_in), not by a path:
   a directory another program moves away or puts a link in place of leads nowhere else. An entry
   that cannot be removed is passed over and the walk goes on; its directory is then not empty,
   so neither that directory nor any above it goes.
   At most depth directories are open below each other, root among them: one that lies deeper goes when it is
   empty. A root that is a symbolic link is refused, untouched. *)
fun tree_remove(root: Buf, depth: TreeDepth, entries: Nat):<1> TreeRemoval
