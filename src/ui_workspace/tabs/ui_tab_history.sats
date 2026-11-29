staload "mem.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"

macdef MAX_TAB_HISTORY_ENTRIES = 64

(* The length is the termination measure of every walk; callers see the
   existential HistEntryList / TabHistList. *)
datavtype HistEntries(n:int) =
    | HENil(0) of ()
    | {n:nat} HECons(n + 1) of (Buf, int, int, HistEntries(n))

vtypedef HistEntryList = [n:nat] HistEntries(n)

datavtype TabHists(n:int) =
    | THNil(0) of ()
    | {n:nat} THCons(n + 1) of (HistEntryList, int, TabHists(n))

vtypedef TabHistList = [n:nat] TabHists(n)

fun tab_hist_free(hl: TabHistList): void
fun tab_hist_len(hl: !TabHistList): [n:nat] int(n)
fun tab_hist_sync(hl: TabHistList, ts: !Tabs): TabHistList
fun tab_hist_add(hl: TabHistList, path: !Buf, sc: int, caret: int): TabHistList
fun tab_hist_drop(hl: TabHistList, idx: int): TabHistList
fun tab_hist_move(hl: TabHistList, from_i: int, to_i: int): TabHistList
fun tab_hist_clone(hl: TabHistList, idx: int): TabHistList

fun tab_hist_can_back(hl: !TabHistList, idx: int): bool
fun tab_hist_can_forward(hl: !TabHistList, idx: int): bool

fun tab_hist_push(
    hl: TabHistList,
    idx: int,
    cur_path: !Buf,
    cur_sc: int,
    cur_caret: int,
    next_path: !Buf,
    next_sc: int,
    next_caret: int
): TabHistList

fun tab_hist_back(
    hl: TabHistList,
    idx: int,
    cur_path: !Buf,
    cur_sc: int,
    cur_caret: int,
    out_path: &Buf >> _,
    out_sc: &int >> _,
    out_caret: &int >> _
): @(TabHistList, bool)

fun tab_hist_forward(
    hl: TabHistList,
    idx: int,
    cur_path: !Buf,
    cur_sc: int,
    cur_caret: int,
    out_path: &Buf >> _,
    out_sc: &int >> _,
    out_caret: &int >> _
): @(TabHistList, bool)

fun tab_hist_rename_prefix(hl: TabHistList, old_p: !Buf, new_p: !Buf): TabHistList
