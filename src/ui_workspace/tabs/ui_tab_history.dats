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
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/tabs/ui_tab_history.sats"

(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict): a tab
   or entry number is parsed once (tab_ix) and every walk counts it down. The two cursor steps
   (+1 when an entry is pushed, +-1 when one is stepped to) stay iadd: a cursor is a stored int,
   no list bound proves it. *)
#include "foundation/arith_strict.hats"

fun th_clone_buf(src: !Buf): Buf = let
    val n = buf_len(src)
    var dst = buf_make(imax(4, n + 4))
    val () = buffer_append_range(dst, src, 0, n)
in
    dst
end

fun he_free{n:nat} .<n>. (es: HistEntries(n)): void =
    case+ es of
    | ~HENil() => ()
    | ~HECons(p, _, _, rest) => (buf_free(p); he_free(rest))

fun th_free_m{n:nat} .<n>. (hl: TabHists(n)): void =
    case+ hl of
    | ~THNil() => ()
    | ~THCons(es, _, rest) => (he_free(es); th_free_m(rest))

implement tab_hist_free(hl) = th_free_m(hl)

(* Whether there are more than k entries. *)
fun he_longer{n,k:nat} .<n>. (es: !HistEntries(n), k: int(k)): bool =
    case+ es of
    | HENil() => false
    | HECons(_, _, _, rest) => if k = 0 then true else he_longer(rest, k - 1)

(* Whether there are entries after the one at c. *)
fun he_after{n,c:nat} .<n>. (es: !HistEntries(n), c: int(c)): bool =
    case+ es of
    | HENil() => false
    | HECons(_, _, _, rest) =>
        if c = 0 then
            he_longer(rest, 0)
        else
            he_after(rest, c - 1)

(* A cursor read as an entry number: a negative one is entry 0. *)
fun cursor_at(c: int): [k:nat] int(k) = let
    val k = tab_ix(c)
in
    if k >= 0 then k else 0
end

(* ---- entry lists, in place: every walk below is a tail call over the
   existing cells (@HECons + fold@), so stack use is constant. ---- *)

(* Reverses in place by relinking cells (no allocation). *)
fun he_reverse{n,m:nat} .<n>. (es: HistEntries(n), acc: HistEntries(m)): HistEntries(n + m) =
    case+ es of
    | ~HENil() => acc
    | @HECons(p, sc, c, rest) => let
            val tail = rest
            val () = rest := acc
            prval () = fold@(es)
        in
            he_reverse(tail, es)
        end

fun he_clone_rev{n,m:nat} .<n>. (es: !HistEntries(n), acc: HistEntries(m)): HistEntries(n + m) =
    case+ es of
    | HENil() => acc
    | HECons(p, sc, c, rest) => he_clone_rev(rest, HECons(th_clone_buf(p), sc, c, acc))

fun he_clone{n:nat}(es: !HistEntries(n)): HistEntries(n) =
    he_reverse(he_clone_rev(es, HENil()), HENil())

fun he_append_at{n:nat} .<n>. (
    es: &HistEntries(n) >> HistEntries(n + 1),
    p: Buf,
    sc: int,
    c: int
): void =
    case+ es of
    | ~HENil() => es := HECons(p, sc, c, HENil())
    | @HECons(_, _, _, rest) => let
            val () = he_append_at(rest, p, sc, c)
            prval () = fold@(es)
        in
            ()
        end

(* Keeps entries [0, keep_idx], frees the rest. *)
fun he_trunc_after_at{n,k:nat} .<n>. (
    es: &HistEntries(n) >> [m:nat] HistEntries(m),
    keep_idx: int(k)
): void =
    case+ es of
    | HENil() => ()
    | @HECons(_, _, _, rest) =>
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

(* Entry i takes position (sc, c); a non-empty path replaces its path. *)
fun he_update_at{n,i:nat} .<n>. (
    es: &HistEntries(n) >> _,
    i: int(i),
    path: !Buf,
    sc: int,
    c: int
): void =
    case+ es of
    | HENil() => ()
    | @HECons(ep, esc, ec, rest) =>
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

(* A negative entry number names no entry: nothing is updated. *)
fun he_update{n:nat}(es: &HistEntries(n) >> _, i: int, path: !Buf, sc: int, c: int): void = let
    val k = tab_ix(i)
in
    if k >= 0 then
        he_update_at(es, k, path, sc, c)
    else
        ()
end

fun he_get_at_m{n,i:nat} .<n>. (
    es: !HistEntries(n),
    i: int(i),
    out_p: &Buf >> _,
    out_sc: &int >> _,
    out_c: &int >> _
): bool =
    case+ es of
    | HENil() => false
    | HECons(ep, esc, ec, rest) =>
        if i = 0 then (
            buffer_clear(out_p);
            buffer_append_all(out_p, ep);
            out_sc := esc;
            out_c := ec;
            true
        ) else
            he_get_at_m(rest, i - 1, out_p, out_sc, out_c)

(* ---- tab lists, in place ---- *)

fun th_append_at{n:nat} .<n>. (
    hl: &TabHists(n) >> TabHists(n + 1),
    es: HistEntryList,
    cur: int
): void =
    case+ hl of
    | ~THNil() => hl := THCons(es, cur, THNil())
    | @THCons(_, _, rest) => let
            val () = th_append_at(rest, es, cur)
            prval () = fold@(hl)
        in
            ()
        end

implement tab_hist_add(hl, path, sc, caret) = let
    var l = hl
    val () = th_append_at(l, HECons(th_clone_buf(path), sc, caret, HENil()), 0)
in
    l
end

fun th_drop_at{n,i:nat} .<n>. (hl: &TabHists(n) >> [m:nat] TabHists(m), idx: int(i)): void =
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
fun th_detach_at{n,i:nat} .<n>. (hl: &TabHists(n) >> [m:nat] TabHists(m), i: int(i)): TabHistList =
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
fun th_insert_at{n,k,i:nat} .<n>. (
    hl: &TabHists(n) >> [m:nat] TabHists(m),
    i: int(i),
    one: TabHists(k)
): void =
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
    ) else (
        case+ hl of
        | ~THNil() => hl := one
        | @THCons(_, _, rest) => let
                val () = th_insert_at(rest, i - 1, one)
                prval () = fold@(hl)
            in
                ()
            end
    )

(* A tab number parsed against the n histories there are: ~1 outside them. *)
fn ix_below{n:nat}(n: int(n), x: int): [k:int | ~1 <= k; k < n] int(k) = let
    val k = tab_ix(x)
in
    if k >= 0 then (if k < n then k else ~1) else ~1
end

implement tab_hist_move(hl, from_i, to_i) =
    if ieq(from_i, to_i) then
        hl
    else let
        val n = tab_hist_len(hl)
        val f = ix_below(n, from_i)
        val t = ix_below(n, to_i)
    in
        if f >= 0 then (
            if t >= 0 then let
                var l = hl
                val one = th_detach_at(l, f)
                val () = th_insert_at(l, t, one)
            in
                l
            end else
                hl
        ) else
            hl
    end

(* A copy of tab idx's history is appended for the cloned tab, which tabs_clone_tab puts last. *)
fun th_clone_at{n,i:nat} .<n>. (hl: &TabHists(n) >> [m:nat] TabHists(m), idx: int(i)): void =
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

implement tab_hist_clone(hl, idx) = let
    val i = tab_ix(idx)
in
    if i >= 0 then let
        var l = hl
        val () = th_clone_at(l, i)
    in
        l
    end else
        hl
end

(* One history per tab: extra histories are freed, missing ones start at the tab.
   The tab list length is the termination measure. *)
fun th_sync_at{n,m:nat} .<n>. (hl: &TabHists(m) >> [k:nat] TabHists(k), ts: !TabList(n)): void =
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

fun th_can_back_m{n,i:nat} .<n>. (hl: !TabHists(n), idx: int(i)): bool =
    case+ hl of
    | THNil() => false
    | THCons(_, c, rest) =>
        if idx = 0 then
            igt(c, 0)
        else
            th_can_back_m(rest, idx - 1)

implement tab_hist_can_back(hl, idx) = let
    val i = tab_ix(idx)
in
    if i >= 0 then th_can_back_m(hl, i) else false
end

(* The cursor is on an entry with another after it. *)
fun th_can_fwd_m{n,i:nat} .<n>. (hl: !TabHists(n), idx: int(i)): bool =
    case+ hl of
    | THNil() => false
    | THCons(es, c, rest) =>
        if idx = 0 then let
            val k = tab_ix(c)
        in
            if k >= 0 then he_after(es, k) else false
        end else
            th_can_fwd_m(rest, idx - 1)

implement tab_hist_can_forward(hl, idx) = let
    val i = tab_ix(idx)
in
    if i >= 0 then th_can_fwd_m(hl, i) else false
end

fun he_trim_oldest(es: HistEntryList, cur: &int >> _): HistEntryList =
    if not(he_longer(es, MAX_TAB_HISTORY_ENTRIES)) then
        es
    else
        case+ es of
        | ~HENil() => HENil()
        | ~HECons(p, _, _, rest) => let
                val () = buf_free(p)
                val k = tab_ix(cur)
                val () =
                    if k >= 1 then
                        cur := k - 1
                    else
                        println!(
                            "event=tab_history_trim status=rejected reason=cursor_on_dropped_entry cursor=",
                            cur
                        )
            in
                rest
            end

fun he_push_step(
    es: HistEntryList,
    cur: &int >> _,
    cur_p: !Buf,
    cur_sc: int,
    cur_c: int,
    next_p: !Buf,
    next_sc: int,
    next_c: int
): HistEntryList =
    if ieq(cur, 0) andalso ieq(buf_len(cur_p), 0) then let
        val () = he_free(es)
    in
        HECons(th_clone_buf(next_p), next_sc, next_c, HENil())
    end else let
        var e = es
        val () = he_update(e, cur, cur_p, cur_sc, cur_c)
        val () = he_trunc_after_at(e, cursor_at(cur))
        val () = he_append_at(e, th_clone_buf(next_p), next_sc, next_c)
        var nc: int = iadd(cur, 1)
        val e4 = he_trim_oldest(e, nc)
        val () = cur := nc
    in
        e4
    end

fun th_push_at{n,i:nat} .<n>. (
    hl: &TabHists(n) >> _,
    idx: int(i),
    cp: !Buf,
    csc: int,
    cc: int,
    np: !Buf,
    nsc: int,
    nc: int
): void =
    case+ hl of
    | THNil() => ()
    | @THCons(es, c, rest) =>
        if idx = 0 then let
            var cur: int = c
            val () = es := he_push_step(es, cur, cp, csc, cc, np, nsc, nc)
            val () = c := cur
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

(* Moves tab idx's cursor by dir when the target exists; ok reports the move. *)
fun th_step_at{n,i:nat} .<n>. (
    hl: &TabHists(n) >> _,
    idx: int(i),
    dir: int,
    cp: !Buf,
    csc: int,
    cc: int,
    out_p: &Buf >> _,
    out_sc: &int >> _,
    out_c: &int >> _,
    ok: &bool >> _
): void =
    case+ hl of
    | THNil() => ok := false
    | @THCons(es, c, rest) =>
        if idx = 0 then let
            val target = iadd(c, dir)
            val t = tab_ix(target)
            val inside = (if t >= 0 then he_longer(es, t) else false)
            val () =
                if inside then
                    he_update(es, c, cp, csc, cc)
                else
                    ()
            val () = ok := (
                if inside then
                    he_get_at_m(es, cursor_at(target), out_p, out_sc, out_c)
                else
                    false
            )
            val () = if inside then c := target else ()
            prval () = fold@(hl)
        in
            ()
        end else let
            val () = th_step_at(rest, idx - 1, dir, cp, csc, cc, out_p, out_sc, out_c, ok)
            prval () = fold@(hl)
        in
            ()
        end

fun th_step(
    hl: TabHistList,
    idx: int,
    dir: int,
    cp: !Buf,
    csc: int,
    cc: int,
    out_p: &Buf >> _,
    out_sc: &int >> _,
    out_c: &int >> _,
    ok: &bool >> _
): TabHistList = let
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

fun th_append_suffix(np: &Buf >> _, p: !Buf, olen: int, plen: int): void =
    if igt(plen, olen) then
        buffer_append_range(np, p, olen, plen)
    else
        ()

fun he_rename_one(p: Buf, old_p: !Buf, new_p: !Buf): Buf = let
    val tail = tab_path_tail(p, old_p)
in
    if tail < 0 then
        p
    else let
        val plen = buf_len(p)
        val olen = buf_len(old_p)
        var np = buf_make(imax(4, buf_len(new_p) + tail))
        val () = buffer_append_all(np, new_p)
        val () = th_append_suffix(np, p, olen, plen)
        val () = buf_free(p)
    in
        np
    end
end

fun he_rename_at{n:nat} .<n>. (es: &HistEntries(n) >> _, old_p: !Buf, new_p: !Buf): void =
    case+ es of
    | HENil() => ()
    | @HECons(p, _, _, rest) => let
            val () = p := he_rename_one(p, old_p, new_p)
            val () = he_rename_at(rest, old_p, new_p)
            prval () = fold@(es)
        in
            ()
        end

fun th_rename_at{n:nat} .<n>. (hl: &TabHists(n) >> _, old_p: !Buf, new_p: !Buf): void =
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
