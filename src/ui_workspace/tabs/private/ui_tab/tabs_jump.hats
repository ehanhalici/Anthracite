implement tabs_jump_span(ts, idx, line, col, mlen) = let
  implement tab_at$work<>(doc, path, title, scroll) = if ige(line, 0) then doc_jump_loc(doc, line, col, mlen) else ()
in tabs_at<>(ts, idx) end
implement tabs_jump(ts, idx, line, col) = tabs_jump_span(ts, idx, line, col, 0)

(* The cell count left is idx + 1: the walk ends at cell idx; a negative idx
   never matches and finds the default. *)
fun tabs_find_doc_walk{n:nat} .<n>. (left: int(n), ts: !Tabs, idx: int, q: !Buf, from: int, dir: int): int =
  if left = 0 then ~1 else case+ ts of
  | TNil() => ~1
  | TCons(doc, path, title, sc, rest) =>
      if ieq(idx, 0) then ix_doc_find(doc, q, from, dir)
      else tabs_find_doc_walk(left - 1, rest, isub(idx, 1), q, from, dir)

implement tabs_find_doc(ts, idx, q, from, dir) =
  tabs_find_doc_walk(airlock_nat(iadd(imax(0, idx), 1)), ts, idx, q, from, dir)

fun doc_select_rng(doc: !Doc, st: int, en: int): void = let
  val () = doc_reveal(doc, st)
  val () = doc_set_caret_move(doc, st)
  val () = doc_set_caret_extend(doc, en)
in
end

implement tabs_select_range(ts, idx, st, en) = let
  implement tab_at$work<>(doc, path, title, scroll) = if ige(st, 0) then doc_select_rng(doc, st, en) else ()
in tabs_at<>(ts, idx) end

implement tabs_select_word_at(ts, idx, pos) = let
  implement tab_at$work<>(doc, path, title, scroll) = let val _ = doc_select_word_at(doc, pos) in () end
in tabs_at<>(ts, idx) end

fun tabs_find_path_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), ts: !Tabs, p: !Buf, cur: int): int =
  if recursion_fuel_available(recfuel) then (
    case+ ts of
    | TNil() => ~1
    | TCons(doc, path, title, sc, rest) => let
        val found = ieq(c_strcmp(buffer_c_string(path), buffer_c_string(p)), 0)
      in
        if found then cur
        else tabs_find_path_with_fuel(recfuel - 1, rest, p, iadd(cur, 1))
      end
  ) else ~1

implement tabs_find_path(ts, p) = tabs_find_path_with_fuel(airlock_nat(MAX_REC_FUEL), ts, p, 0)

fun tabs_caret_walk{n:nat} .<n>. (left: int(n), ts: !Tabs, idx: int): int =
  if left = 0 then 0 else case+ ts of
  | TNil() => 0
  | TCons(doc, path, title, sc, rest) =>
      if ieq(idx, 0) then doc_caret(doc)
      else tabs_caret_walk(left - 1, rest, isub(idx, 1))

implement tabs_caret(ts, idx) = tabs_caret_walk(airlock_nat(iadd(imax(0, idx), 1)), ts, idx)

fun tabs_anchor_walk{n:nat} .<n>. (left: int(n), ts: !Tabs, idx: int): int =
  if left = 0 then 0 else case+ ts of
  | TNil() => 0
  | TCons(doc, path, title, sc, rest) =>
      if ieq(idx, 0) then doc_anchor(doc)
      else tabs_anchor_walk(left - 1, rest, isub(idx, 1))

implement tabs_anchor(ts, idx) = tabs_anchor_walk(airlock_nat(iadd(imax(0, idx), 1)), ts, idx)

fun tabs_copy_doc_text_with_fuel {recfuel:nat} .<recfuel>. (recfuel: int(recfuel), ts: !Tabs, p: !Buf, dst: &Buf >> _): int =
  if recursion_fuel_available(recfuel) then (
    case+ ts of
    | TNil() => 0
    | TCons(doc, path, title, sc, rest) =>
        if ieq(c_strcmp(buffer_c_string(path), buffer_c_string(p)), 0) then let
          val dlen = doc_len(doc)
          val () = buf_ensure(dst, iadd(dlen, 2))
          val cap = buf_cap(dst)
          val n = doc_slice_buf(doc, 0, dlen, dst, cap)
          val () = buf_set_len(dst, n)
        in
          1
        end
        else tabs_copy_doc_text_with_fuel(recfuel - 1, rest, p, dst)
  ) else 0

implement tabs_copy_doc_text(ts, p, dst) = tabs_copy_doc_text_with_fuel(airlock_nat(MAX_REC_FUEL), ts, p, dst)
