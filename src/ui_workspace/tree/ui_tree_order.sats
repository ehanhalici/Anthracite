staload "mem.sats"
staload "effect/need.sats"
staload "ui_workspace/common/ui_common.sats"

(* The order of one directory's entries in the file tree. Pure: names and times come with
   the listing (effect/need.sats: StampedList). *)

(* The times the listing has to carry for this order. *)
fun tree_sort_stamp(sort: TreeSort):<> StampKind

(* The entries with every directory before every file, each group in the order of sort.
   Names are compared as a Turkish reader orders them (letters by the Turkish alphabet
   without case, I is ı and İ is i; runs of digits by their number; a file's ".md" does not
   take part), and the name order breaks equal times. *)
fun tree_order_entries{n:nat}(xs: StampedList(n), sort: TreeSort):<1> StampedList(n)
