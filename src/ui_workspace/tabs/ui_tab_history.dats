#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"
staload "ui_workspace/common/ui_common.sats"
staload "effect/need.sats"
staload "foundation/doc_pixel.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/tabs/ui_tab_history.sats"

(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict): a tab
   number is parsed once (tab_ix) and every walk counts it down; an entry number is a cursor, on an
   entry by the type of the history (TabHists). *)
#include "foundation/arith_strict.hats"

fn th_clone_buf(src: !Buf):<1> Buf = let
    val n = buf_len(src)
    var dst = buf_make(max(4, n + 4))
    val () = buffer_append_range_of(dst, src, 0, n)
in
    dst
end

fun he_free{n:nat} .<n>. (es: HistEntries(n)):<1> void =
    case+ es of
    | ~HENil() => ()
    | ~HECons(p, _, _, rest) => (buf_free(p); he_free(rest))

fun th_free_m{n:nat} .<n>. (hl: TabHists(n)):<1> void =
    case+ hl of
    | ~THNil() => ()
    | ~THCons(es, _, rest) => (he_free(es); th_free_m(rest))

implement tab_hist_free(hl) = th_free_m(hl)

(* Whether there are more than k entries. *)
fun he_longer{n,k:nat} .<n>. (es: !HistEntries(n), k: int(k)):<> bool(n > k) =
    case+ es of
    | HENil() => false
    | HECons(_, _, _, rest) => if k = 0 then true else he_longer(rest, k - 1)

(* ---- entry lists, in place: every walk below is a tail call over the
   existing cells (@HECons + fold@), so stack use is constant. ---- *)

(* Reverses in place by relinking cells (no allocation). *)
fun he_reverse{n,m:nat} .<n>. (es: HistEntries(n), acc: HistEntries(m)):<!wrt> HistEntries(n + m) =
    case+ es of
    | ~HENil() => acc
    | @HECons(p, sc, c, rest) => let
            val tail = rest
            val () = rest := acc
            prval () = fold@(es)
        in
            he_reverse(tail, es)
        end

fun he_clone_rev{n,m:nat} .<n>. (es: !HistEntries(n), acc: HistEntries(m)):<1> HistEntries(n + m) =
    case+ es of
    | HENil() => acc
    | HECons(p, sc, c, rest) => he_clone_rev(rest, HECons(th_clone_buf(p), sc, c, acc))

fn he_clone{n:nat}(es: !HistEntries(n)):<1> HistEntries(n) =
    he_reverse(he_clone_rev(es, HENil()), HENil())

fun he_append_at{n:nat} .<n>. (
    es: &HistEntries(n) >> HistEntries(n + 1),
    p: Buf,
    sc: DocY,
    c: int
):<!wrt> void =
    case+ es of
    | ~HENil() => es := HECons(p, sc, c, HENil())
    | @HECons(_, _, _, rest) => let
            val () = he_append_at(rest, p, sc, c)
            prval () = fold@(es)
        in
            ()
        end

(* Keeps entries [0, keep_idx], frees the rest. *)
fun he_trunc_after_at{n,k:nat | k < n} .<n>. (
    es: &HistEntries(n) >> HistEntries(k + 1),
    keep_idx: int(k)
):<1> void = let
    val+ @HECons(_, _, _, rest) = es
in
    if keep_idx = 0 then let
        val () = he_free(rest)
        val () = rest := HENil()
        prval () = fold@(es)
    in
        ()
    end else let
        val () = he_trunc_after_at(rest, keep_idx - 1)
        prval () = fold@(es)
    in
        ()
    end
end

(* Entry i takes position (sc, c); a non-empty path replaces its path. *)
fun he_update_at{n,i:nat | i < n} .<n>. (
    es: &HistEntries(n) >> _,
    i: int(i),
    path: !Buf,
    sc: DocY,
    c: int
):<1> void = let
    val+ @HECons(ep, esc, ec, rest) = es
in
    if i = 0 then let
        val () =
            if igt(buf_len(path), 0) then
                (buf_free(ep); ep := th_clone_buf(path))
            else
                ()
        val () = esc := sc
        val () = ec := c
        prval () = fold@(es)
    in
        ()
    end else let
        val () = he_update_at(rest, i - 1, path, sc, c)
        prval () = fold@(es)
    in
        ()
    end
end

fun he_get_at_m{n,i:nat | i < n} .<n>. (
    es: !HistEntries(n),
    i: int(i),
    out_p: &Buf >> _,
    out_sc: &DocY >> _,
    out_c: &int >> _
):<1> void = let
    val+ HECons(ep, esc, ec, rest) = es
in
    if i = 0 then (
        buffer_clear(out_p);
        buffer_append_all(out_p, ep);
        out_sc := esc;
        out_c := ec
    ) else
        he_get_at_m(rest, i - 1, out_p, out_sc, out_c)
end

(* ---- tab lists, in place ---- *)

fn th_bounded{n:nat}(hl: !TabHists(n)):<> [n <= TABS_MAX] void =
    case+ hl of
    | THNil() => ()
    | THCons(_, _, _) => ()

(* The count is at most TABS_MAX (the bound of THCons), so it is counted up in strict
   arithmetic: acc + n stays the count of the whole list. *)
fun th_len_walk{n,a:nat | n + a <= TABS_MAX} .<n>. (hl: !TabHists(n), acc: int(a)):<> int(n + a) =
    case+ hl of
    | THNil() => acc
    | THCons(_, _, rest) => th_len_walk(rest, acc + 1)

implement tab_hist_len(hl) = let
    val () = th_bounded(hl)
in
    th_len_walk(hl, 0)
end

fun th_append_at{n,m,c:nat | c < m; m <= TAB_HISTORY_MAX; n < TABS_MAX} .<n>. (
    hl: &TabHists(n) >> TabHists(n + 1),
    es: HistEntries(m),
    cur: int(c)
):<!wrt> void =
    case+ hl of
    | ~THNil() => hl := THCons(es, cur, THNil())
    | @THCons(_, _, rest) => let
            val () = th_append_at(rest, es, cur)
            prval () = fold@(hl)
        in
            ()
        end

fn th_add_last{n:nat}(hl: TabHists(n), path: !Buf, sc: DocY, caret: int):<1> TabHistList =
    if tab_hist_len(hl) < TABS_MAX then let
        var l = hl
        val () = th_append_at(l, HECons(th_clone_buf(path), sc, caret, HENil()), 0)
    in
        l
    end else
        hl

implement tab_hist_add(hl, path, sc, caret) = th_add_last(hl, path, sc, caret)

fun th_drop_at{n,i:nat} .<n>. (
    hl: &TabHists(n) >> [m:nat | m <= n] TabHists(m),
    idx: int(i)
):<1> void =
    case+ hl of
    | THNil() => ()
    | @THCons(es, c, rest) =>
        if idx = 0 then let
            prval () = fold@(hl)
        in
            case+ hl of
            | ~THCons(es2, _, tail) => (he_free(es2); hl := tail)
            | ~THNil() => hl := THNil()
        end else let
            val () = th_drop_at(rest, idx - 1)
            prval () = fold@(hl)
        in
            ()
        end

implement tab_hist_drop(hl, idx) = let
    val i = tab_ix(idx)
in
    if i >= 0 then let
        var l = hl
        val () = th_drop_at(l, i)
    in
        l
    end else
        hl
end

(* Unlinks cell i (returned as a one-element list); THNil() when i is past the end. *)
fun th_detach_at{n,i:nat} .<n>. (
    hl: &TabHists(n) >> TabHists(n - j),
    i: int(i)
):<!wrt> #[j:nat | j <= 1; j <= n] TabHists(j) =
    case+ hl of
    | THNil() => THNil()
    | @THCons(es, c, rest) =>
        if i = 0 then let
            val tail = rest
            val () = rest := THNil()
            prval () = fold@(hl)
            val one = hl
            val () = hl := tail
        in
            one
        end else let
            val one = th_detach_at(rest, i - 1)
            prval () = fold@(hl)
        in
            one
        end

(* Links a one-element list in front of position i (at the end when i is past it). *)
fun th_insert_at{n,k,i:nat | k <= 1; n + k <= TABS_MAX} .<n>. (
    hl: &TabHists(n) >> TabHists(n + k),
    i: int(i),
    one: TabHists(k)
):<1> void =
    if i = 0 then (
        case+ one of
        | ~THNil() => ()
        | @THCons(_, _, rest) => let
                val () = tab_hist_free(rest)
                val () = rest := hl
                prval () = fold@(one)
            in
                hl := one
            end
    ) else
        case+ hl of
        | ~THNil() => hl := one
        | @THCons(_, _, rest) => let
                val () = th_insert_at(rest, i - 1, one)
                prval () = fold@(hl)
            in
                ()
            end

(* A tab number parsed against the n histories there are: ~1 outside them. *)
fn ix_below{n:nat}(n: int(n), x: int):<> [k:int | ~1 <= k; k < n] int(k) = let
    val k = tab_ix(x)
in
    if k < 0 then ~1 else if k < n then k else ~1
end

implement tab_hist_move(hl, from_i, to_i) =
    if ieq(from_i, to_i) then
        hl
    else let
        val n = tab_hist_len(hl)
        val f = ix_below(n, from_i)
        val t = ix_below(n, to_i)
    in
        if f < 0 then
            hl
        else if t >= 0 then let
            var l = hl
            val one = th_detach_at(l, f)
            val () = th_insert_at(l, t, one)
        in
            l
        end else
            hl
    end

(* A copy of tab idx's history is appended for the cloned tab, which tabs_clone_tab puts last. *)
fun th_clone_at{n,i:nat | n < TABS_MAX} .<n>. (
    hl: &TabHists(n) >> [m:nat | m <= n + 1] TabHists(m),
    idx: int(i)
):<1> void =
    case+ hl of
    | THNil() => ()
    | @THCons(es, c, rest) =>
        if idx = 0 then let
            val () = th_append_at(rest, he_clone(es), c)
            prval () = fold@(hl)
        in
            ()
        end else let
            val () = th_clone_at(rest, idx - 1)
            prval () = fold@(hl)
        in
            ()
        end

fn th_clone_last{n:nat}(hl: TabHists(n), idx: int):<1> TabHistList = let
    val i = tab_ix(idx)
in
    if i < 0 then
        hl
    else if tab_hist_len(hl) < TABS_MAX then let
        var l = hl
        val () = th_clone_at(l, i)
    in
        l
    end else
        hl
end

implement tab_hist_clone(hl, idx) = th_clone_last(hl, idx)

(* One history per tab: extra histories are freed, missing ones start at the tab.
   The tab list length is the termination measure. *)
fun th_sync_at{n,m:nat} .<n>. (
    hl: &TabHists(m) >> [k:nat | k <= n] TabHists(k),
    ts: !TabList(n)
):<1> void =
    case+ ts of
    | TNil() => let
            val () = tab_hist_free(hl)
        in
            hl := THNil()
        end
    | TCons(doc, path, _, sc, trest) =>
        case+ hl of
        | ~THNil() => let
                val () =
                    hl :=
                        THCons(HECons(th_clone_buf(path), sc, doc_caret(doc), HENil()), 0, THNil())
            in
                case+ hl of
                | @THCons(_, _, hrest) => let
                        val () = th_sync_at(hrest, trest)
                        prval () = fold@(hl)
                    in
                        ()
                    end
            end
        | @THCons(_, _, hrest) => let
                val () = th_sync_at(hrest, trest)
                prval () = fold@(hl)
            in
                ()
            end

implement tab_hist_sync(hl, ts) = let
    var l = hl
    val () = th_sync_at(l, ts)
in
    l
end

fun th_can_back_m{n,i:nat} .<n>. (hl: !TabHists(n), idx: int(i)):<> bool =
    case+ hl of
    | THNil() => false
    | THCons(_, c, rest) =>
        if idx = 0 then
            c > 0
        else
            th_can_back_m(rest, idx - 1)

implement tab_hist_can_back(hl, idx) = let
    val i = tab_ix(idx)
in
    if i >= 0 then th_can_back_m(hl, i) else false
end

(* The cursor is on an entry with another after it. *)
fun th_can_fwd_m{n,i:nat} .<n>. (hl: !TabHists(n), idx: int(i)):<> bool =
    case+ hl of
    | THNil() => false
    | THCons(es, c, rest) =>
        if idx = 0 then
            he_longer(es, c + 1)
        else
            th_can_fwd_m(rest, idx - 1)

implement tab_hist_can_forward(hl, idx) = let
    val i = tab_ix(idx)
in
    if i >= 0 then th_can_fwd_m(hl, i) else false
end

(* The entry at the cursor takes the position being left, the entries after it go, and the next
   place is put after it with the cursor on it; the oldest entry goes when there would be
   more than MAX_TAB_HISTORY_ENTRIES. A tab that was empty only becomes the next place. *)
fn he_push_step{m,c:nat | c < m; m <= TAB_HISTORY_MAX}(
    es: &HistEntries(m) >> HistEntries(m2),
    cur: &int(c) >> int(c2),
    cur_p: !Buf,
    cur_sc: DocY,
    cur_c: int,
    next_p: !Buf,
    next_sc: DocY,
    next_c: int
):<1> #[m2,c2:nat | c2 < m2; m2 <= TAB_HISTORY_MAX] void =
    if cur = 0 andalso ieq(buf_len(cur_p), 0) then let
        val () = he_free(es)
        val () = es := HECons(th_clone_buf(next_p), next_sc, next_c, HENil())
    in
        cur := 0
    end else let
        val c = cur
        val () = he_update_at(es, c, cur_p, cur_sc, cur_c)
        val () = he_trunc_after_at(es, c)
        val () = he_append_at(es, th_clone_buf(next_p), next_sc, next_c)
    in
        (* c + 2 entries now *)
        if c + 2 > MAX_TAB_HISTORY_ENTRIES then let
            val+ ~HECons(p, _, _, rest) = es
            val () = buf_free(p)
        in
            es := rest
        end else
            cur := c + 1
    end

fun th_push_at{n,i:nat} .<n>. (
    hl: &TabHists(n) >> _,
    idx: int(i),
    cp: !Buf,
    csc: DocY,
    cc: int,
    np: !Buf,
    nsc: DocY,
    nc: int
):<1> void =
    case+ hl of
    | THNil() => ()
    | @THCons(es, c, rest) =>
        if idx = 0 then let
            val () = he_push_step(es, c, cp, csc, cc, np, nsc, nc)
            prval () = fold@(hl)
        in
            ()
        end else let
            val () = th_push_at(rest, idx - 1, cp, csc, cc, np, nsc, nc)
            prval () = fold@(hl)
        in
            ()
        end

implement tab_hist_push(hl, idx, cp, csc, cc, np, nsc, nc) = let
    val i = tab_ix(idx)
in
    if i >= 0 then let
        var l = hl
        val () = th_push_at(l, i, cp, csc, cc, np, nsc, nc)
    in
        l
    end else
        hl
end

(* The cursor moved by dir when there is an entry there (ok): the entry left takes the position
   (cp, csc, cc), the one reached is read out. The cursor as it was otherwise. *)
fn he_step{m,c:nat | c < m; m <= TAB_HISTORY_MAX}{d:int | d == ~1 || d == 1}(
    es: &HistEntries(m) >> _,
    cur: int(c),
    dir: int(d),
    cp: !Buf,
    csc: DocY,
    cc: int,
    out_p: &Buf >> _,
    out_sc: &DocY >> _,
    out_c: &int >> _,
    ok: &bool >> _
):<1> [k:nat | k < m] int(k) = let
    val target = cur + dir
in
    if target < 0 then
        (ok := false; cur)
    else if he_longer(es, target) then let
        val () = he_update_at(es, cur, cp, csc, cc)
        val () = he_get_at_m(es, target, out_p, out_sc, out_c)
        val () = ok := true
    in
        target
    end else
        (ok := false; cur)
end

(* Moves tab idx's cursor by dir when the target exists; ok reports the move. *)
fun th_step_at{n,i:nat}{d:int | d == ~1 || d == 1} .<n>. (
    hl: &TabHists(n) >> _,
    idx: int(i),
    dir: int(d),
    cp: !Buf,
    csc: DocY,
    cc: int,
    out_p: &Buf >> _,
    out_sc: &DocY >> _,
    out_c: &int >> _,
    ok: &bool >> _
):<1> void =
    case+ hl of
    | THNil() => ok := false
    | @THCons(es, c, rest) =>
        if idx = 0 then let
            val () = c := he_step(es, c, dir, cp, csc, cc, out_p, out_sc, out_c, ok)
            prval () = fold@(hl)
        in
            ()
        end else let
            val () = th_step_at(rest, idx - 1, dir, cp, csc, cc, out_p, out_sc, out_c, ok)
            prval () = fold@(hl)
        in
            ()
        end

fn th_step{d:int | d == ~1 || d == 1}(
    hl: TabHistList,
    idx: int,
    dir: int(d),
    cp: !Buf,
    csc: DocY,
    cc: int,
    out_p: &Buf >> _,
    out_sc: &DocY >> _,
    out_c: &int >> _,
    ok: &bool >> _
):<1> TabHistList = let
    val i = tab_ix(idx)
in
    if i >= 0 then let
        var l = hl
        val () = th_step_at(l, i, dir, cp, csc, cc, out_p, out_sc, out_c, ok)
    in
        l
    end else
        hl
end

implement tab_hist_back(hl, idx, cp, csc, cc, out_p, out_sc, out_c) = let
    var ok: bool = false
    val hl2 = th_step(hl, idx, ~1, cp, csc, cc, out_p, out_sc, out_c, ok)
in
    @(hl2, ok)
end

implement tab_hist_forward(hl, idx, cp, csc, cc, out_p, out_sc, out_c) = let
    var ok: bool = false
    val hl2 = th_step(hl, idx, 1, cp, csc, cc, out_p, out_sc, out_c, ok)
in
    @(hl2, ok)
end

fn he_rename_one(p: Buf, old_p: !Buf, new_p: !Buf):<1> Buf = let
    val tail = tab_path_tail(p, old_p)
in
    if tail < 0 then
        p
    else let
        val np = tab_path_moved(p, tail, old_p, new_p)
        val () = buf_free(p)
    in
        np
    end
end

fun he_rename_at{n:nat} .<n>. (es: &HistEntries(n) >> _, old_p: !Buf, new_p: !Buf):<1> void =
    case+ es of
    | HENil() => ()
    | @HECons(p, _, _, rest) => let
            val () = p := he_rename_one(p, old_p, new_p)
            val () = he_rename_at(rest, old_p, new_p)
            prval () = fold@(es)
        in
            ()
        end

fun th_rename_at{n:nat} .<n>. (hl: &TabHists(n) >> _, old_p: !Buf, new_p: !Buf):<1> void =
    case+ hl of
    | THNil() => ()
    | @THCons(es, _, rest) => let
            val () = he_rename_at(es, old_p, new_p)
            val () = th_rename_at(rest, old_p, new_p)
            prval () = fold@(hl)
        in
            ()
        end

implement tab_hist_rename_prefix(hl, old_p, new_p) = let
    var l = hl
    val () = th_rename_at(l, old_p, new_p)
in
    l
end
