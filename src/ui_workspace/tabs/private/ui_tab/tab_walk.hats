(* One walk for every "act on tab idx" operation: in place over the existing
   cells (@TCons + fold@), tail-recursive, no allocation. A caller supplies the
   action as a local template instance of tab_at$work. The list length n is
   the termination measure; a negative idx (tab_ix: ~1) names no tab and acts on nothing. *)
extern fun{} tab_at$work(
    doc: &Doc >> Doc,
    path: &Buf >> _,
    title: &Buf >> _,
    scroll: &int >> _
): void

fun{} tabs_at_walk{n,i:nat} .<n>. (ts: &TabList(n) >> TabList(n), idx: int(i)): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, scroll, rest) =>
        if idx = 0 then let
            val () = tab_at$work<>(doc, path, title, scroll)
            prval () = fold@(ts)
        in
            ()
        end else let
            val () = tabs_at_walk(rest, idx - 1)
            prval () = fold@(ts)
        in
            ()
        end

fun{} tabs_at(ts: Tabs, idx: int): Tabs = let
    val i = tab_ix(idx)
in
    if i >= 0 then let
        var cells = ts
        val () = tabs_at_walk<>(cells, i)
    in
        cells
    end else
        ts
end

(* Every tab in order. Same contract as tabs_at, action tab_each$work. *)
extern fun{} tab_each$work{nD1,tD1:nat}(
    doc: !DocOf(nD1, tD1),
    path: &Buf >> _,
    title: &Buf >> _,
    scroll: &int >> _
): void

fun{} tabs_each_walk{n:nat} .<n>. (ts: !TabList(n)): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, scroll, rest) => let
            val () = tab_each$work<>(doc, path, title, scroll)
            val () = tabs_each_walk(rest)
            prval () = fold@(ts)
        in
            ()
        end

fun{} tabs_each(ts: !Tabs): void = tabs_each_walk<>(ts)
