fun replace_loaded(ts: Tabs, idx: int, doc: Doc, path: Buf): Tabs = let
  var title = buf_make(REPLACE_LOADED_TITLE_INITIAL_BYTES)
  val () = base_name_no_md(path, title)
in
  tabs_replace(ts, idx, doc, path, title)
end

fun replace_image(ts: Tabs, idx: int, path: Buf): Tabs = let
  val p = buffer_c_string(path)
  val ok = fs_exists(p)
in
  if ieq(ok, 1) then let
    val doc = doc_open()
  in
    replace_loaded(ts, idx, doc, path)
  end else let
    val () = buf_free(path)
  in
    ts
  end
end

fun tabs_replace_path(ts: Tabs, idx: int, path: Buf): Tabs =
  if is_image_path(path) then replace_image(ts, idx, path)
  else let
    val doc = doc_open()
    val ok = doc_load_checked(doc, buffer_c_string(path))
  in
    if ok then replace_loaded(ts, idx, doc, path)
    else let
      val () = doc_free(doc)
      val () = buf_free(path)
    in
      ts
    end
  end

implement tabs_open_at(ts, idx, path) =
  if ige(idx, 0) andalso ilt(idx, tabs_len(ts)) then
    tabs_replace_path(ts, idx, path)
  else
    tabs_open(ts, path)


(* In place: unlinks cell i and returns it as a one-element list (TNil() past the end). *)
fun tabs_detach_at{f:nat} .<f>. (fuel: int(f), ts: &Tabs >> _, i: int): Tabs =
  if not(recursion_fuel_available(fuel)) then TNil() else case+ ts of
  | TNil() => TNil()
  | @TCons(_, _, _, _, rest) =>
    if ieq(i, 0) then let val tail = rest val () = rest := TNil() prval () = fold@(ts)
      val one = ts val () = ts := tail in one end
    else let val one = tabs_detach_at(fuel - 1, rest, isub(i, 1)) prval () = fold@(ts) in one end
implement tabs_detach(ts, i) = let
  var cells = ts val one = tabs_detach_at(airlock_nat(MAX_REC_FUEL), cells, i)
in PAIR(one, cells) end

implement tabs_link(one, ts) =
  case+ one of
  | ~TNil() => ts
  | ~TCons(doc, path, title, sc, rest) => let
      val () = tabs_free(rest)
    in
      TCons(doc, path, title, sc, ts)
    end

(* In place: links one in front of position i (at the end past it), as tabs_link. *)
fun tabs_insert_at{f:nat} .<f>. (fuel: int(f), ts: &Tabs >> _, i: int, one: Tabs): void =
  if not(recursion_fuel_available(fuel)) then tabs_free(one)
  else if ieq(i, 0) then let val cells = ts in ts := tabs_link(one, cells) end
  else case+ ts of
  | ~TNil() => ts := one
  | @TCons(_, _, _, _, rest) => let val () = tabs_insert_at(fuel - 1, rest, isub(i, 1), one) prval () = fold@(ts) in () end
implement tabs_insert(ts, i, one) = let
  var cells = ts val () = tabs_insert_at(airlock_nat(MAX_REC_FUEL), cells, i, one)
in cells end

implement tabs_move(ts, from_i, to_i) =
  if ieq(from_i, to_i) then ts
  else let
    val n = tabs_len(ts)
  in
    if from_i >= 0 andalso from_i < n andalso to_i >= 0 andalso to_i < n then let
      val+ ~PAIR(one, rest) = tabs_detach(ts, from_i)
    in
      tabs_insert(rest, to_i, one)
    end else ts
  end

fun clone_doc(d: !Doc): Doc = let
  val d2 = doc_open()
  var text = buf_make(iadd(doc_len(d), 16))
  val () = doc_text(d, text)
  val () = doc_insert(d2, buf_ptr(text), buf_len(text))
  val () = buf_free(text)
  val () = doc_set_caret_move(d2, doc_caret(d))
  val () = doc_set_md(d2, doc_is_md(d))
in
  d2
end

fun clone_buf(src: !Buf): Buf = let
  val len = buf_len(src)
  var dst = buf_make(iadd(len, 16))
  val () = buffer_append_range(dst, src, 0, len)
  val res = dst
in
  res
end

(* A copy of tab idx is appended after the last tab. *)
fun tabs_clone_at{f:nat} .<f>. (fuel: int(f), ts: &Tabs >> _, idx: int): void =
  if not(recursion_fuel_available(fuel)) then () else case+ ts of
  | TNil() => ()
  | @TCons(doc, path, title, sc, rest) =>
    if ieq(idx, 0) then let
      val () = rest := tabs_append(rest, clone_doc(doc), clone_buf(path), clone_buf(title), sc)
      prval () = fold@(ts)
    in () end
    else let val () = tabs_clone_at(fuel - 1, rest, isub(idx, 1)) prval () = fold@(ts) in () end
implement tabs_clone_tab(ts, idx) = let
  var cells = ts val () = tabs_clone_at(airlock_nat(MAX_REC_FUEL), cells, idx)
in cells end

implement tabs_toggle(ts, idx, ni) = let
  implement tab_at$work<>(doc, path, title, scroll) = if ige(ni, 0) then doc_toggle(doc, ni) else ()
in tabs_at<>(ts, idx) end

implement tabs_toggle_deep(ts, idx, ni) = let
  implement tab_at$work<>(doc, path, title, scroll) = if ige(ni, 0) then doc_toggle_deep(doc, ni) else ()
in tabs_at<>(ts, idx) end

implement tabs_toggle_task(ts, idx, ni) = let
  implement tab_at$work<>(doc, path, title, scroll) = if ige(ni, 0) then doc_toggle_task(doc, ni) else ()
in tabs_at<>(ts, idx) end

fun doc_jump_loc(d: !Doc, line: int, col: int, mlen: int): void = let
  val target=imin(imax(0,line),imax(0,isub(doc_nlines(d),1)))
  val ls = doc_line_start(d, target)
  val finish=if ilt(iadd(target,1),doc_nlines(d)) then doc_line_start(d,iadd(target,1)) else doc_len(d)
  val caret = iadd(ls,imin(imax(0,isub(finish,ls)),imax(0,col)))
  val mend = iadd(caret,imin(imax(0,isub(finish,caret)),imax(0,mlen)))
  val () = doc_reveal(d, caret)
  val () = doc_set_caret_move(d, caret)
  val () = doc_request_jump(d,target)
  val () = doc_set_flash_span(d,target,caret,mend,mono_ns()+UI_NAVIGATION_FLASH_NS)
in
end

