(* One walk for every "act on tab idx" operation: in place over the existing
   cells (@TCons + fold@), no allocation. A caller supplies the action as a local template
   instance: tab_get$work for an action that hands a value back (a is its type, tab_get$none
   the value when idx names no tab: negative, or past the end), tab_at$work for one that
   returns nothing (tabs_at gives the list back). The list length n is the termination
   measure. A local instance captures plain values only: an action that writes through a
   by-reference or linear argument of its caller stays a walk of its own. *)
extern fun{a:vt@ype} tab_get$work(
    doc: &Doc >> Doc,
    path: &Buf >> _,
    title: &Buf >> _,
    scroll: &DocY >> _
): a

extern fun{a:vt@ype} tab_get$none(): a

fun{a:vt@ype} tabs_get_walk{n,i:nat} .<n>. (ts: !TabList(n), idx: int(i)): a =
    case+ ts of
    | TNil() => tab_get$none<a>()
    | @TCons(doc, path, title, scroll, rest) =>
        if idx = 0 then let
            val r = tab_get$work<a>(doc, path, title, scroll)
            prval () = fold@(ts)
        in
            r
        end else let
            val r = tabs_get_walk<a>(rest, idx - 1)
            prval () = fold@(ts)
        in
            r
        end

fun{a:vt@ype} tabs_get(ts: !Tabs, idx: int): a = let
    val i = tab_ix(idx)
in
    if i >= 0 then
        tabs_get_walk<a>(ts, i)
    else
        tab_get$none<a>()
end

extern fun{} tab_at$work(
    doc: &Doc >> Doc,
    path: &Buf >> _,
    title: &Buf >> _,
    scroll: &DocY >> _
): void

fun{} tabs_at(ts: Tabs, idx: int): Tabs = let
    implement tab_get$work<void> (doc, path, title, scroll) =
        tab_at$work<>(doc, path, title, scroll)

    implement tab_get$none<void> () = ()

    val () = tabs_get<void>(ts, idx)
in
    ts
end

(* A slice that did not fit the buffer it was read into: the one report of the module. *)
fun report_length_outside_capacity(): void =
    println!("event=buf_length status=failed reason=length_outside_capacity")

(* A tab past TABS_MAX is not opened: the one report of it, and the cells it would have held. *)
fun report_tabs_full(): void =
    println!("event=tab_open status=rejected reason=tab_limit limit=", TABS_MAX)

fun tabs_full_drop(doc: Doc, path: Buf, title: Buf): void = let
    val () = report_tabs_full()
    val () = doc_free(doc)
    val () = buf_free(path)
in
    buf_free(title)
end
