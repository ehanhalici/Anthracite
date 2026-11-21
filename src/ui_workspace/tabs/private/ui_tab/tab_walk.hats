(* One walk for every "act on tab idx" operation: in place over the existing
   cells (@TCons + fold@), tail-recursive, no allocation. A caller supplies the
   action as a local template instance of tab_at$work. The counter left is the
   number of cells still allowed, idx + 1 at the start. *)
extern fun{} tab_at$work(doc: !Doc, path: &Buf >> _, title: &Buf >> _, scroll: &int >> _): void

fun{} tabs_at_walk{n:nat} .<n>. (left: int(n), ts: &Tabs >> _, idx: int): void =
  if left = 0 then () else case+ ts of
  | TNil() => ()
  | @TCons(doc, path, title, scroll, rest) =>
    if ieq(idx, 0) then let val () = tab_at$work<>(doc, path, title, scroll) prval () = fold@(ts) in () end
    else let val () = tabs_at_walk(left - 1, rest, isub(idx, 1)) prval () = fold@(ts) in () end

fun{} tabs_at(ts: Tabs, idx: int): Tabs = let
  var cells: Tabs = ts
  val () = if ige(idx, 0) then tabs_at_walk<>(airlock_nat(iadd(idx, 1)), cells, idx) else ()
in cells end

(* Every tab in order, in place (synthetic MAX_REC_FUEL budget: a tab list
   never reaches it). Same contract as tabs_at, action tab_each$work. *)
extern fun{} tab_each$work(doc: !Doc, path: &Buf >> _, title: &Buf >> _, scroll: &int >> _): void

fun{} tabs_each_walk{n:nat} .<n>. (fuel: int(n), ts: !Tabs): void =
  if not(recursion_fuel_available(fuel)) then () else case+ ts of
  | TNil() => ()
  | @TCons(doc, path, title, scroll, rest) => let
      val () = tab_each$work<>(doc, path, title, scroll)
      val () = tabs_each_walk(fuel - 1, rest)
      prval () = fold@(ts)
    in () end

fun{} tabs_each(ts: !Tabs): void = tabs_each_walk<>(airlock_nat(MAX_REC_FUEL), ts)
