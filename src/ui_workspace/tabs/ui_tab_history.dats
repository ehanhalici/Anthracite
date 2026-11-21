#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "data_ast/document/doc.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/tabs/ui_tab_history.sats"

fun th_clone_buf(src: !Buf): Buf = let
  val n = buf_len(src)
  var dst = buf_make(imax(4, iadd(n, 4)))
  val () = buffer_append_range(dst, src, 0, n)
in
  dst
end

fun he_free_exhausted(es: HistEntryList): void = let val ()=anth_die_drop(es) in anth_die_void() end
fun th_free_exhausted(hl: TabHistList): void = let val ()=anth_die_drop(hl) in anth_die_void() end

fun he_free_m {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), es: HistEntryList): void =
  if recursion_fuel_available(recfuel) then (
    case+ es of
    | ~HENil() => ()
    | ~HECons(p, _, _, rest) => (buf_free(p); he_free_m(recfuel - 1, rest))
  ) else he_free_exhausted(es)

fun he_free(es: HistEntryList): void = he_free_m(airlock_nat(MAX_REC_FUEL), es)

fun th_free_m {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), hl: TabHistList): void =
  if recursion_fuel_available(recfuel) then (
    case+ hl of
    | ~THNil() => ()
    | ~THCons(es, _, rest) => (he_free(es); th_free_m(recfuel - 1, rest))
  ) else th_free_exhausted(hl)

implement tab_hist_free(hl) = th_free_m(airlock_nat(MAX_REC_FUEL), hl)

fun he_len_exhausted(es: !HistEntryList): int = anth_die_int()
fun th_len_exhausted(hl: !TabHistList): int = anth_die_int()
fun he_get_at_exhausted(es: !HistEntryList): bool = anth_die_bool()

fun he_len_m {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), es: !HistEntryList, acc: int): int =
  if recursion_fuel_available(recfuel) then (
    case+ es of
    | HENil() => acc
    | HECons(_, _, _, rest) => he_len_m(recfuel - 1, rest, iadd(acc, 1))
  ) else he_len_exhausted(es)

fun he_len(es: !HistEntryList): int = he_len_m(airlock_nat(MAX_REC_FUEL), es, 0)

fun th_len_m {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), hl: !TabHistList, acc: int): int =
  if recursion_fuel_available(recfuel) then (
    case+ hl of
    | THNil() => acc
    | THCons(_, _, rest) => th_len_m(recfuel - 1, rest, iadd(acc, 1))
  ) else th_len_exhausted(hl)

implement tab_hist_len(hl) = th_len_m(airlock_nat(MAX_REC_FUEL), hl, 0)

(* ---- entry lists, in place: every walk below is a tail call over the
   existing cells (@HECons + fold@), so stack use is constant. ---- *)

(* Reverses in place by relinking cells (no allocation). *)
fun he_reverse{f:nat} .<f>. (fuel: int(f), es: HistEntryList, acc: HistEntryList): HistEntryList =
  if recursion_fuel_available(fuel) then (case+ es of
    | ~HENil() => acc
    | @HECons(p, sc, c, rest) => let val tail = rest val () = rest := acc prval () = fold@(es)
      in he_reverse(fuel - 1, tail, es) end)
  else let val () = anth_die_drop(es) in acc end

fun he_clone_rev{f:nat} .<f>. (fuel: int(f), es: !HistEntryList, acc: HistEntryList): HistEntryList =
  if recursion_fuel_available(fuel) then (case+ es of
    | HENil() => acc
    | HECons(p, sc, c, rest) => he_clone_rev(fuel - 1, rest, HECons(th_clone_buf(p), sc, c, acc)))
  else acc

fun he_clone(es: !HistEntryList): HistEntryList =
  he_reverse(airlock_nat(MAX_REC_FUEL), he_clone_rev(airlock_nat(MAX_REC_FUEL), es, HENil()), HENil())

fun he_append_at{f:nat} .<f>. (fuel: int(f), es: &HistEntryList >> _, p: Buf, sc: int, c: int): void =
  if recursion_fuel_available(fuel) then (case+ es of
    | ~HENil() => es := HECons(p, sc, c, HENil())
    | @HECons(_, _, _, rest) => let val () = he_append_at(fuel - 1, rest, p, sc, c) prval () = fold@(es) in () end)
  else anth_die_drop(p)

(* Keeps entries [0, keep_idx], frees the rest. *)
fun he_trunc_after_at{f:nat} .<f>. (fuel: int(f), es: &HistEntryList >> _, keep_idx: int): void =
  if recursion_fuel_available(fuel) then (case+ es of
    | HENil() => ()
    | @HECons(_, _, _, rest) =>
      if ile(keep_idx, 0) then let val () = he_free(rest) val () = rest := HENil() prval () = fold@(es) in () end
      else let val () = he_trunc_after_at(fuel - 1, rest, isub(keep_idx, 1)) prval () = fold@(es) in () end)
  else ()

(* Entry i takes position (sc, c); a non-empty path replaces its path. *)
fun he_update_at{f:nat} .<f>. (fuel: int(f), es: &HistEntryList >> _, i: int, path: !Buf, sc: int, c: int): void =
  if recursion_fuel_available(fuel) then (case+ es of
    | HENil() => ()
    | @HECons(ep, esc, ec, rest) =>
      if ieq(i, 0) then let
        val () = if igt(buf_len(path), 0) then (buf_free(ep); ep := th_clone_buf(path)) else ()
        val () = esc := sc val () = ec := c prval () = fold@(es)
      in () end
      else let val () = he_update_at(fuel - 1, rest, isub(i, 1), path, sc, c) prval () = fold@(es) in () end)
  else ()

fun he_get_at_m {recfuel:nat} .<recfuel>. (
  recfuel: int(recfuel), es: !HistEntryList, i: int,
  out_p: &Buf >> _, out_sc: &int >> _, out_c: &int >> _
): bool =
  if recursion_fuel_available(recfuel) then (
    case+ es of
    | HENil() => false
    | HECons(ep, esc, ec, rest) =>
        if ieq(i, 0) then (
          buffer_clear(out_p);
          buffer_append_all(out_p, ep);
          out_sc := esc; out_c := ec; true
        ) else he_get_at_m(recfuel - 1, rest, isub(i, 1), out_p, out_sc, out_c)
  ) else he_get_at_exhausted(es)

(* ---- tab lists, in place ---- *)

fun th_append_at{f:nat} .<f>. (fuel: int(f), hl: &TabHistList >> _, es: HistEntryList, cur: int): void =
  if recursion_fuel_available(fuel) then (case+ hl of
    | ~THNil() => hl := THCons(es, cur, THNil())
    | @THCons(_, _, rest) => let val () = th_append_at(fuel - 1, rest, es, cur) prval () = fold@(hl) in () end)
  else anth_die_drop(es)

implement tab_hist_add(hl, path, sc, caret) = let
  var l = hl
  val () = th_append_at(airlock_nat(MAX_REC_FUEL), l, HECons(th_clone_buf(path), sc, caret, HENil()), 0)
in l end

fun th_drop_at{f:nat} .<f>. (fuel: int(f), hl: &TabHistList >> _, idx: int): void =
  if recursion_fuel_available(fuel) then (case+ hl of
    | THNil() => ()
    | @THCons(es, c, rest) =>
      if ieq(idx, 0) then let val tail = rest val () = he_free(es) val () = free@(hl) in hl := tail end
      else let val () = th_drop_at(fuel - 1, rest, isub(idx, 1)) prval () = fold@(hl) in () end)
  else ()

implement tab_hist_drop(hl, idx) = let var l = hl val () = th_drop_at(airlock_nat(MAX_REC_FUEL), l, idx) in l end

fun th_can_back_exhausted(hl: !TabHistList): bool = anth_die_bool()
fun th_can_fwd_exhausted(hl: !TabHistList): bool = anth_die_bool()

(* Unlinks cell i (returned as a one-element list); THNil() when i is past the end. *)
fun th_detach_at{f:nat} .<f>. (fuel: int(f), hl: &TabHistList >> _, i: int): TabHistList =
  if recursion_fuel_available(fuel) then (case+ hl of
    | THNil() => THNil()
    | @THCons(es, c, rest) =>
      if ieq(i, 0) then let val tail = rest val () = rest := THNil() prval () = fold@(hl)
        val one = hl val () = hl := tail in one end
      else let val one = th_detach_at(fuel - 1, rest, isub(i, 1)) prval () = fold@(hl) in one end)
  else THNil()

(* Links a one-element list in front of position i (at the end when i is past it). *)
fun th_insert_at{f:nat} .<f>. (fuel: int(f), hl: &TabHistList >> _, i: int, one: TabHistList): void =
  if not(recursion_fuel_available(fuel)) then tab_hist_free(one)
  else if ieq(i, 0) then (case+ one of
    | ~THNil() => ()
    | @THCons(_, _, rest) => let val () = tab_hist_free(rest) val () = rest := hl prval () = fold@(one) in hl := one end)
  else (case+ hl of
    | ~THNil() => hl := one
    | @THCons(_, _, rest) => let val () = th_insert_at(fuel - 1, rest, isub(i, 1), one) prval () = fold@(hl) in () end)

implement tab_hist_move(hl, from_i, to_i) =
  if ieq(from_i, to_i) then hl
  else let val n = tab_hist_len(hl) in
    if ige(from_i, 0) andalso ilt(from_i, n) andalso ige(to_i, 0) andalso ilt(to_i, n) then let
      var l = hl
      val one = th_detach_at(airlock_nat(MAX_REC_FUEL), l, from_i)
      val () = th_insert_at(airlock_nat(MAX_REC_FUEL), l, to_i, one)
    in l end else hl
  end

(* A copy of tab idx's history is appended for the cloned tab, which tabs_clone_tab puts last. *)
fun th_clone_at{f:nat} .<f>. (fuel: int(f), hl: &TabHistList >> _, idx: int): void =
  if recursion_fuel_available(fuel) then (case+ hl of
    | THNil() => ()
    | @THCons(es, c, rest) =>
      if ieq(idx, 0) then let
        val () = th_append_at(airlock_nat(MAX_REC_FUEL), rest, he_clone(es), c) prval () = fold@(hl) in () end
      else let val () = th_clone_at(fuel - 1, rest, isub(idx, 1)) prval () = fold@(hl) in () end)
  else ()

implement tab_hist_clone(hl, idx) = let var l = hl val () = th_clone_at(airlock_nat(MAX_REC_FUEL), l, idx) in l end

(* One history per tab: extra histories are freed, missing ones start at the tab. *)
fun th_sync_at{f:nat} .<f>. (fuel: int(f), hl: &TabHistList >> _, ts: !Tabs): void =
  if not(recursion_fuel_available(fuel)) then () else case+ ts of
  | TNil() => let val () = tab_hist_free(hl) in hl := THNil() end
  | TCons(doc, path, _, sc, trest) => let
      val () = case+ hl of
        | ~THNil() => hl := THCons(HECons(th_clone_buf(path), sc, doc_caret(doc), HENil()), 0, THNil())
        | THCons(_, _, _) => ()
    in case+ hl of
      | THNil() => ()
      | @THCons(_, _, hrest) => let val () = th_sync_at(fuel - 1, hrest, trest) prval () = fold@(hl) in () end end

implement tab_hist_sync(hl, ts) = let var l = hl val () = th_sync_at(airlock_nat(MAX_REC_FUEL), l, ts) in l end

fun th_can_back_m {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), hl: !TabHistList, idx: int): bool =
  if recursion_fuel_available(recfuel) then (
    case+ hl of
    | THNil() => false
    | THCons(_, c, rest) =>
        if ieq(idx, 0) then igt(c, 0) else th_can_back_m(recfuel - 1, rest, isub(idx, 1))
  ) else th_can_back_exhausted(hl)

implement tab_hist_can_back(hl, idx) = th_can_back_m(airlock_nat(MAX_REC_FUEL), hl, idx)

fun th_can_fwd_m {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), hl: !TabHistList, idx: int): bool =
  if recursion_fuel_available(recfuel) then (
    case+ hl of
    | THNil() => false
    | THCons(es, c, rest) =>
        if ieq(idx, 0) then ilt(iadd(c, 1), he_len(es))
        else th_can_fwd_m(recfuel - 1, rest, isub(idx, 1))
  ) else th_can_fwd_exhausted(hl)

implement tab_hist_can_forward(hl, idx) = th_can_fwd_m(airlock_nat(MAX_REC_FUEL), hl, idx)

fun he_trim_oldest(es: HistEntryList, cur: &int >> _): HistEntryList =
  if ile(he_len(es), MAX_TAB_HISTORY_ENTRIES) then es
  else case+ es of
    | ~HENil() => HENil()
    | ~HECons(p, _, _, rest) => (buf_free(p); cur := imax(0, isub(cur, 1)); rest)

fun he_push_step(
  es: HistEntryList, cur: &int >> _,
  cur_p: !Buf, cur_sc: int, cur_c: int,
  next_p: !Buf, next_sc: int, next_c: int
): HistEntryList =
  if ieq(cur, 0) andalso ieq(buf_len(cur_p), 0) then let
    val () = he_free(es)
  in
    HECons(th_clone_buf(next_p), next_sc, next_c, HENil())
  end else let
    var e = es
    val () = he_update_at(airlock_nat(MAX_REC_FUEL), e, cur, cur_p, cur_sc, cur_c)
    val () = he_trunc_after_at(airlock_nat(MAX_REC_FUEL), e, cur)
    val () = he_append_at(airlock_nat(MAX_REC_FUEL), e, th_clone_buf(next_p), next_sc, next_c)
    var nc: int = iadd(cur, 1)
    val e4 = he_trim_oldest(e, nc)
    val () = cur := nc
  in
    e4
  end

fun th_push_at{f:nat} .<f>. (fuel: int(f), hl: &TabHistList >> _, idx: int,
  cp: !Buf, csc: int, cc: int, np: !Buf, nsc: int, nc: int): void =
  if recursion_fuel_available(fuel) then (case+ hl of
    | THNil() => ()
    | @THCons(es, c, rest) =>
      if ieq(idx, 0) then let
        var cur: int = c
        val () = es := he_push_step(es, cur, cp, csc, cc, np, nsc, nc)
        val () = c := cur prval () = fold@(hl)
      in () end
      else let val () = th_push_at(fuel - 1, rest, isub(idx, 1), cp, csc, cc, np, nsc, nc) prval () = fold@(hl) in () end)
  else ()

implement tab_hist_push(hl, idx, cp, csc, cc, np, nsc, nc) = let
  var l = hl val () = th_push_at(airlock_nat(MAX_REC_FUEL), l, idx, cp, csc, cc, np, nsc, nc)
in l end

(* Moves tab idx's cursor by dir when the target exists; ok reports the move. *)
fun th_step_at{f:nat} .<f>. (fuel: int(f), hl: &TabHistList >> _, idx: int, dir: int,
  cp: !Buf, csc: int, cc: int,
  out_p: &Buf >> _, out_sc: &int >> _, out_c: &int >> _, ok: &bool >> _): void =
  if not(recursion_fuel_available(fuel)) then ok := false else case+ hl of
  | THNil() => ok := false
  | @THCons(es, c, rest) =>
    if ieq(idx, 0) then let
      val target = iadd(c, dir)
      val inside = ige(target, 0) andalso ilt(target, he_len(es))
      val () = if inside then he_update_at(airlock_nat(MAX_REC_FUEL), es, c, cp, csc, cc) else ()
      val () = ok := (if inside then he_get_at_m(airlock_nat(MAX_REC_FUEL), es, target, out_p, out_sc, out_c) else false)
      val () = if inside then c := target else ()
      prval () = fold@(hl)
    in () end
    else let val () = th_step_at(fuel - 1, rest, isub(idx, 1), dir, cp, csc, cc, out_p, out_sc, out_c, ok) prval () = fold@(hl) in () end

fun th_step(hl: TabHistList, idx: int, dir: int, cp: !Buf, csc: int, cc: int,
  out_p: &Buf >> _, out_sc: &int >> _, out_c: &int >> _, ok: &bool >> _): TabHistList = let
  var l = hl val () = th_step_at(airlock_nat(MAX_REC_FUEL), l, idx, dir, cp, csc, cc, out_p, out_sc, out_c, ok)
in l end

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

fun th_prefix_eq_m {rem:nat} .<rem>. (p: !Buf, pfx: !Buf, i: int, rem: int(rem)): bool =
  if rem = 0 then true
  else if ieq(buf_get(p, i), buf_get(pfx, i)) then th_prefix_eq_m(p, pfx, iadd(i, 1), rem - 1)
  else false

fun th_has_prefix(p: !Buf, pfx: !Buf): bool = let
  val plen = buf_len(p)
  val xlen = buf_len(pfx)
in
  if ilt(plen, xlen) orelse ile(xlen, 0) then false
  else if ieq(plen, xlen) then th_prefix_eq_m(p, pfx, 0, airlock_nat(xlen))
  else ieq(buf_get(p, xlen), CHAR_SLASH) andalso th_prefix_eq_m(p, pfx, 0, airlock_nat(xlen))
end

fun th_append_suffix(np: &Buf >> _, p: !Buf, olen: int, plen: int): void =
  if igt(plen, olen) then buffer_append_range(np, p, olen, plen) else ()

fun he_rename_one(p: Buf, old_p: !Buf, new_p: !Buf): Buf =
  if not(th_has_prefix(p, old_p)) then p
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

fun he_rename_at{f:nat} .<f>. (fuel: int(f), es: &HistEntryList >> _, old_p: !Buf, new_p: !Buf): void =
  if recursion_fuel_available(fuel) then (case+ es of
    | HENil() => ()
    | @HECons(p, _, _, rest) => let
        val () = p := he_rename_one(p, old_p, new_p)
        val () = he_rename_at(fuel - 1, rest, old_p, new_p) prval () = fold@(es)
      in () end)
  else ()

fun th_rename_at{f:nat} .<f>. (fuel: int(f), hl: &TabHistList >> _, old_p: !Buf, new_p: !Buf): void =
  if recursion_fuel_available(fuel) then (case+ hl of
    | THNil() => ()
    | @THCons(es, _, rest) => let
        val () = he_rename_at(airlock_nat(MAX_REC_FUEL), es, old_p, new_p)
        val () = th_rename_at(fuel - 1, rest, old_p, new_p) prval () = fold@(hl)
      in () end)
  else ()

implement tab_hist_rename_prefix(hl, old_p, new_p) = let
  var l = hl val () = th_rename_at(airlock_nat(MAX_REC_FUEL), l, old_p, new_p)
in l end
