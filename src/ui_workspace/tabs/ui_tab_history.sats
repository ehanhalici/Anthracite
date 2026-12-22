staload "mem.sats"
staload "effect/need.sats"
staload "foundation/doc_pixel.sats"
staload "ui_workspace/tabs/ui_tab.sats"

macdef MAX_TAB_HISTORY_ENTRIES = 64

stadef TAB_HISTORY_MAX = 64

(* The length is the termination measure of every walk; callers see the
   existential TabHistList. *)
datavtype HistEntries(n:int) =
    | HENil(0) of ()
    | {n:nat} HECons(n + 1) of (Buf, DocY, Nat, HistEntries(n))

(* A tab's history holds m entries, at least one and at most TAB_HISTORY_MAX, and its cursor c
   stands on one of them. There is one history per tab, so there are at most TABS_MAX. *)
datavtype TabHists(n:int) =
    | THNil(0) of ()
    | {n,m,c:nat | c < m; m <= TAB_HISTORY_MAX; n < TABS_MAX} THCons(n + 1) of (
          HistEntries(m),
          int(c),
          TabHists(n)
      )

vtypedef TabHistList = [n:nat] TabHists(n)

fun tab_hist_free(hl: TabHistList):<1> void
fun tab_hist_len{n:nat}(hl: !TabHists(n)):<> [n <= TABS_MAX] int(n)
fun tab_hist_sync(hl: TabHistList, ts: !Tabs):<1> TabHistList
(* A history for a new last tab; at TABS_MAX histories the list is kept as it is (the tab
   itself was not opened: tabs_add reports it). The same holds for tab_hist_clone. *)
fun tab_hist_add(hl: TabHistList, path: !Buf, sc: DocY, caret: Nat):<1> TabHistList
fun tab_hist_drop(hl: TabHistList, idx: TabIx):<1> TabHistList
fun tab_hist_move(hl: TabHistList, from_i: TabIx, to_i: TabIx):<1> TabHistList
fun tab_hist_clone(hl: TabHistList, idx: TabIx):<1> TabHistList

fun tab_hist_can_back(hl: !TabHistList, idx: TabIx):<> bool
fun tab_hist_can_forward(hl: !TabHistList, idx: TabIx):<> bool

fun tab_hist_push(
    hl: TabHistList,
    idx: TabIx,
    cur_path: !Buf,
    cur_sc: DocY,
    cur_caret: Nat,
    next_path: !Buf,
    next_sc: DocY,
    next_caret: Nat
):<1> TabHistList

fun tab_hist_back(
    hl: TabHistList,
    idx: TabIx,
    cur_path: !Buf,
    cur_sc: DocY,
    cur_caret: Nat,
    out_path: &Buf >> _,
    out_sc: &DocY >> _,
    out_caret: &Nat >> _
):<1> @(TabHistList, bool)

fun tab_hist_forward(
    hl: TabHistList,
    idx: TabIx,
    cur_path: !Buf,
    cur_sc: DocY,
    cur_caret: Nat,
    out_path: &Buf >> _,
    out_sc: &DocY >> _,
    out_caret: &Nat >> _
):<1> @(TabHistList, bool)

fun tab_hist_rename_prefix(hl: TabHistList, old_p: !Buf, new_p: !Buf):<1> TabHistList
