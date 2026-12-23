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

extern fun{a:vt@ype} tab_get$none():<1> a

fun{a:vt@ype} tabs_get_walk{n,i:nat} .<n>. (ts: !TabList(n), idx: int(i)):<1> a =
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

fn{a:vt@ype} tabs_get(ts: !Tabs, idx: TabIx):<1> a =
    if idx >= 0 then
        tabs_get_walk<a>(ts, idx)
    else
        tab_get$none<a>()

extern fun{} tab_at$work(
    doc: &Doc >> Doc,
    path: &Buf >> _,
    title: &Buf >> _,
    scroll: &DocY >> _
): void

fn{} tabs_at(ts: Tabs, idx: TabIx):<1> Tabs = let
    implement tab_get$work<void> (doc, path, title, scroll) =
        tab_at$work<>(doc, path, title, scroll)

    implement tab_get$none<void> () = ()

    val () = tabs_get<void>(ts, idx)
in
    ts
end

(* A tab past TABS_MAX is not opened: the cells it would have held are freed and the refusal is
   handed to the caller, with the work the document left. *)
fn tabs_full_drop(ts: Tabs, doc: Doc, path: Buf, title: Buf):<1> TabsPut = let
    val left = doc_free(doc)
    val () = buf_free(path)
    val () = buf_free(title)
in
    TabsPutFull(ts, left)
end
