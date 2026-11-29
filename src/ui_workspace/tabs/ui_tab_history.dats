#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "data_ast/document/doc.sats"
staload "ui_workspace/common/ui_common.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/tabs/ui_tab_history.sats"

fun th_clone_buf(src: !Buf): Buf = let
    val n = buf_len(src)
    var dst = buf_make(imax(4, iadd(n, 4)))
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

fun he_len_m{n:nat} .<n>. (es: !HistEntries(n), acc: int): int =
    case+ es of
    | HENil() => acc
    | HECons(_, _, _, rest) => he_len_m(rest, iadd(acc, 1))

fun he_len(es: !HistEntryList): int = he_len_m(es, 0)

fun th_len_m{n,a:nat} .<n>. (hl: !TabHists(n), acc: int(a)): int(n + a) =
    case+ hl of
    | THNil() => acc
    | THCons(_, _, rest) => th_len_m(rest, acc + 1)

implement tab_hist_len(hl) = th_len_m(hl, 0)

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
fun he_trunc_after_at{n:nat} .<n>. (
    es: &HistEntries(n) >> [m:nat] HistEntries(m),
    keep_idx: int
): void =
    case+ es of
    | HENil() => ()
    | @HECons(_, _, _, rest) =>
        if ile(keep_idx, 0) then let
            val () = he_free(rest)
            val () = rest := HENil()
            prval () = fold@(es)
        in
            ()
        end else let
            val () = he_trunc_after_at(rest, isub(keep_idx, 1))
            prval () = fold@(es)
        in
            ()
        end

(* Entry i takes position (sc, c); a non-empty path replaces its path. *)
fun he_update_at{n:nat} .<n>. (
    es: &HistEntries(n) >> _,
    i: int,
    path: !Buf,
    sc: int,
    c: int
): void =
    case+ es of
    | HENil() => ()
    | @HECons(ep, esc, ec, rest) =>
        if ieq(i, 0) then let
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
            val () = he_update_at(rest, isub(i, 1), path, sc, c)
            prval () = fold@(es)
        in
            ()
        end

fun he_get_at_m{n:nat} .<n>. (
    es: !HistEntries(n),
    i: int,
    out_p: &Buf >> _,
    out_sc: &int >> _,
    out_c: &int >> _
): bool =
    case+ es of
    | HENil() => false
    | HECons(ep, esc, ec, rest) =>
        if ieq(i, 0) then (
            buffer_clear(out_p);
            buffer_append_all(out_p, ep);
            out_sc := esc;
            out_c := ec;
            true
        ) else
            he_get_at_m(rest, isub(i, 1), out_p, out_sc, out_c)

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

fun th_drop_at{n:nat} .<n>. (hl: &TabHists(n) >> [m:nat] TabHists(m), idx: int): void =
    case+ hl of
    | THNil() => ()
    | @THCons(es, c, rest) =>
        if ieq(idx, 0) then let
            prval () = fold@(hl)
        in
            case+ hl of
            | ~THCons(es2, _, tail) => (he_free(es2); hl := tail)
            | ~THNil() => hl := THNil()
        end else let
            val () = th_drop_at(rest, isub(idx, 1))
            prval () = fold@(hl)
        in
            ()
        end

implement tab_hist_drop(hl, idx) = let
    var l = hl
    val () = th_drop_at(l, idx)
in
    l
end

(* Unlinks cell i (returned as a one-element list); THNil() when i is past the end. *)
fun th_detach_at{n:nat} .<n>. (hl: &TabHists(n) >> [m:nat] TabHists(m), i: int): TabHistList =
    case+ hl of
    | THNil() => THNil()
    | @THCons(es, c, rest) =>
        if ieq(i, 0) then let
            val tail = rest
            val () = rest := THNil()
            prval () = fold@(hl)
            val one = hl
            val () = hl := tail
        in
            one
        end else let
            val one = th_detach_at(rest, isub(i, 1))
            prval () = fold@(hl)
        in
            one
        end

(* Links a one-element list in front of position i (at the end when i is past it). *)
fun th_insert_at{n,k:nat} .<n>. (
    hl: &TabHists(n) >> [m:nat] TabHists(m),
    i: int,
    one: TabHists(k)
): void =
    if ieq(i, 0) then (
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
                val () = th_insert_at(rest, isub(i, 1), one)
                prval () = fold@(hl)
            in
                ()
            end
    )

implement tab_hist_move(hl, from_i, to_i) =
    if ieq(from_i, to_i) then
        hl
    else let
        val n = tab_hist_len(hl)
    in
        if ige(from_i, 0) andalso ilt(from_i, n) andalso ige(to_i, 0) andalso ilt(to_i, n) then let
            var l = hl
            val one = th_detach_at(l, from_i)
            val () = th_insert_at(l, to_i, one)
        in
            l
        end else
            hl
    end

(* A copy of tab idx's history is appended for the cloned tab, which tabs_clone_tab puts last. *)
fun th_clone_at{n:nat} .<n>. (hl: &TabHists(n) >> [m:nat] TabHists(m), idx: int): void =
    case+ hl of
    | THNil() => ()
    | @THCons(es, c, rest) =>
        if ieq(idx, 0) then let
            val () = th_append_at(rest, he_clone(es), c)
            prval () = fold@(hl)
        in
            ()
        end else let
            val () = th_clone_at(rest, isub(idx, 1))
            prval () = fold@(hl)
        in
            ()
        end

implement tab_hist_clone(hl, idx) = let
    var l = hl
    val () = th_clone_at(l, idx)
in
    l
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

fun th_can_back_m{n:nat} .<n>. (hl: !TabHists(n), idx: int): bool =
    case+ hl of
    | THNil() => false
    | THCons(_, c, rest) =>
        if ieq(idx, 0) then
            igt(c, 0)
        else
            th_can_back_m(rest, isub(idx, 1))

implement tab_hist_can_back(hl, idx) = th_can_back_m(hl, idx)

fun th_can_fwd_m{n:nat} .<n>. (hl: !TabHists(n), idx: int): bool =
    case+ hl of
    | THNil() => false
    | THCons(es, c, rest) =>
        if ieq(idx, 0) then
            ilt(iadd(c, 1), he_len(es))
        else
            th_can_fwd_m(rest, isub(idx, 1))

implement tab_hist_can_forward(hl, idx) = th_can_fwd_m(hl, idx)

fun he_trim_oldest(es: HistEntryList, cur: &int >> _): HistEntryList =
    if ile(he_len(es), MAX_TAB_HISTORY_ENTRIES) then
        es
    else
        case+ es of
        | ~HENil() => HENil()
        | ~HECons(p, _, _, rest) => let
                val () = buf_free(p)
                val () =
                    if igt(cur, 0) then
                        cur := isub(cur, 1)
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
        val () = he_update_at(e, cur, cur_p, cur_sc, cur_c)
        val () = he_trunc_after_at(e, cur)
        val () = he_append_at(e, th_clone_buf(next_p), next_sc, next_c)
        var nc: int = iadd(cur, 1)
        val e4 = he_trim_oldest(e, nc)
        val () = cur := nc
    in
        e4
    end

fun th_push_at{n:nat} .<n>. (
    hl: &TabHists(n) >> _,
    idx: int,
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
        if ieq(idx, 0) then let
            var cur: int = c
            val () = es := he_push_step(es, cur, cp, csc, cc, np, nsc, nc)
            val () = c := cur
            prval () = fold@(hl)
        in
            ()
        end else let
            val () = th_push_at(rest, isub(idx, 1), cp, csc, cc, np, nsc, nc)
            prval () = fold@(hl)
        in
            ()
        end

implement tab_hist_push(hl, idx, cp, csc, cc, np, nsc, nc) = let
    var l = hl
    val () = th_push_at(l, idx, cp, csc, cc, np, nsc, nc)
in
    l
end

(* Moves tab idx's cursor by dir when the target exists; ok reports the move. *)
fun th_step_at{n:nat} .<n>. (
    hl: &TabHists(n) >> _,
    idx: int,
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
        if ieq(idx, 0) then let
            val target = iadd(c, dir)
            val inside = ige(target, 0) andalso ilt(target, he_len(es))
            val () =
                if inside then
                    he_update_at(es, c, cp, csc, cc)
                else
                    ()
            val () = ok := (
                if inside then
                    he_get_at_m(es, target, out_p, out_sc, out_c)
                else
                    false
            )
            val () = if inside then c := target else ()
            prval () = fold@(hl)
        in
            ()
        end else let
            val () = th_step_at(rest, isub(idx, 1), dir, cp, csc, cc, out_p, out_sc, out_c, ok)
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
    var l = hl
    val () = th_step_at(l, idx, dir, cp, csc, cc, out_p, out_sc, out_c, ok)
in
    l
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

fun th_has_prefix(p: !Buf, pfx: !Buf): bool = let
    val plen = buf_len(p)
    val xlen = buf_len(pfx)
in
    if ilt(plen, xlen) orelse ile(xlen, 0) then
        false
    else if ieq(plen, xlen) then
        buf_range_eq(p, 0, pfx, 0, xlen)
    else
        buf_byte_is(p, xlen, CHAR_SLASH) andalso buf_range_eq(p, 0, pfx, 0, xlen)
end

fun th_append_suffix(np: &Buf >> _, p: !Buf, olen: int, plen: int): void =
    if igt(plen, olen) then
        buffer_append_range(np, p, olen, plen)
    else
        ()

fun he_rename_one(p: Buf, old_p: !Buf, new_p: !Buf): Buf =
    if not(th_has_prefix(p, old_p)) then
        p
    else let
        val plen = buf_len(p)
        val olen = buf_len(old_p)
        var np = buf_make(imax(4, iadd(buf_len(new_p), isub(plen, olen))))
        val () = buffer_append_all(np, new_p)
        val () = th_append_suffix(np, p, olen, plen)
        val () = buf_free(p)
    in
        np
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
