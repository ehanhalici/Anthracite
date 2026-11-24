(* Closed-tab document cache (see ClosedDocs in ui_tab.sats). Pure ATS2: the
   only boundary is the stat call, wrapped by os/file_stamp. *)
macdef CLOSED_DOCS_MAX_ENTRIES = 32
macdef CLOSED_DOCS_BUDGET_BYTES = 268435456
(* The walks over the kept list take one step more than the entry limit, so the limit itself is reached. *)
macdef CLOSED_DOCS_WALK_FUEL = 33
(* Rough resident size of a kept document: text plus rows, analyses, layout. *)
macdef CLOSED_DOC_BYTES_PER_TEXT_BYTE = 16
macdef CLOSED_DOC_TEXT_LIMIT_BYTES = 16777216

fun closed_stamp(path: !Buf): Option_vt(FileStamp) = file_stamp(buf_cstr(path))
fun same_stamp(a: FileStamp, b: FileStamp): bool = file_stamp_equal(a, b)

(* A store made with closed_docs_make(false) keeps nothing (the shell read
   ANTHRACITE_TAB_CACHE=0 once, when the application opened). *)
implement closed_docs_make(keep) = if keep then ClosedNone() else ClosedOff()
fun closed_off(kept: !ClosedDocs): bool = case+ kept of
  | ClosedOff() => true | ClosedNone() => false | ClosedKept(_, _, _, _, _) => false

fun closed_docs_free_walk{n:nat} .<n>. (kept: ClosedDocList(n)): void =
  case+ kept of
  | ~ClosedNone() => ()
  | ~ClosedOff() => ()
  | ~ClosedKept(path, stamp, bytes, doc, rest) => let
      val () = buf_free(path) val () = doc_free(doc) in closed_docs_free_walk(rest) end
implement closed_docs_free(kept) = closed_docs_free_walk(kept)

fun closed_count{n,a:nat} .<n>. (left: int(n), kept: !ClosedDocs, acc: int(a)): [c:nat] int(c) =
  if left = 0 then acc else case+ kept of
  | ClosedNone() => acc | ClosedOff() => acc
  | ClosedKept(path, stamp, bytes, doc, rest) => closed_count(left - 1, rest, acc + 1)
implement closed_docs_count(kept) = closed_count(CLOSED_DOCS_WALK_FUEL, kept, 0)

fun closed_drop_all(kept: ClosedDocs): ClosedDocs = let val () = closed_docs_free(kept) in ClosedNone() end
(* Keeps the first entries while both limits hold; frees the rest (in place). *)
fun closed_trim_at{n:nat} .<n>. (left: int(n), kept: &ClosedDocs >> _, count: int, used: int): void =
  if left = 0 then kept := closed_drop_all(kept) else case+ kept of
  | ClosedNone() => ()
  | ClosedOff() => ()
  | @ClosedKept(path, stamp, bytes, doc, rest) =>
    if ige(count, CLOSED_DOCS_MAX_ENTRIES) orelse igt(iadd(used, bytes), CLOSED_DOCS_BUDGET_BYTES)
    then let prval () = fold@(kept) in kept := closed_drop_all(kept) end
    else let val () = closed_trim_at(left - 1, rest, iadd(count, 1), iadd(used, bytes)) prval () = fold@(kept) in () end

(* Removes the entry for `path`; returns its document when the file is unchanged. *)
fun closed_take{n:nat} .<n>. (left: int(n), kept: &ClosedDocs >> _, path: !Buf, now: FileStamp): Option_vt(Doc) =
  if left = 0 then None_vt() else case+ kept of
  | ClosedNone() => None_vt()
  | ClosedOff() => None_vt()
  | @ClosedKept(p, stamp, bytes, doc, rest) =>
    if buffer_equal_from(p, path, 0) then let
      val same = same_stamp(stamp, now)
      prval () = fold@(kept)
    in case+ kept of
      | ~ClosedKept(p2, _, _, found, tail) => let
          val () = buf_free(p2) val () = kept := tail
        in if same then Some_vt(found) else let val () = doc_free(found) in None_vt() end end
      | ~ClosedNone() => let val () = kept := ClosedNone() in None_vt() end
      | ~ClosedOff() => let val () = kept := ClosedOff() in None_vt() end end
    else let val result = closed_take(left - 1, rest, path, now) prval () = fold@(kept) in result end

fun closed_keep(doc: Doc, path: !Buf, kept: &ClosedDocs >> _): void =
  case+ closed_stamp(path) of
  | ~None_vt() => doc_free(doc)
  | ~Some_vt(stamp) => let
      val bytes = imul(imin(doc_text_len(doc), CLOSED_DOC_TEXT_LIMIT_BYTES), CLOSED_DOC_BYTES_PER_TEXT_BYTE)
      val stale = closed_take(CLOSED_DOCS_WALK_FUEL, kept, path, stamp)
      val () = case+ stale of | ~None_vt() => () | ~Some_vt(old) => doc_free(old)
      val () = kept := ClosedKept(buffer_clone(path), stamp, bytes, doc, kept)
    in closed_trim_at(CLOSED_DOCS_WALK_FUEL, kept, 0, 0) end

(* Tab closing as in drop_head: save first; a failed save keeps the tab. *)
fun drop_head_kept(doc: Doc, path: Buf, title: Buf, sc: int, rest: Tabs, kept: &ClosedDocs >> _): Tabs =
  if save_ok(doc, path) then let
    val () = if is_image_file(path) orelse closed_off(kept) then doc_free(doc) else closed_keep(doc, path, kept)
    val () = buf_free(path) val () = buf_free(title)
    val () = seen_int(sc) (* the scroll offset of a closed tab is not kept with its document *)
  in rest end
  else TCons(doc, path, title, sc, rest)

fun drop_kept_at{n:nat} .<n>. (ts: &TabList(n) >> [m:nat] TabList(m), i: int, kept: &ClosedDocs >> _): void =
  case+ ts of
  | TNil() => ()
  | @TCons(_, _, _, _, rest) =>
    if ieq(i, 0) then let prval () = fold@(ts) in case+ ts of
      | ~TCons(doc, path, title, sc, tail) => ts := drop_head_kept(doc, path, title, sc, tail, kept)
      | ~TNil() => ts := TNil() end
    else let val () = drop_kept_at(rest, isub(i, 1), kept) prval () = fold@(ts) in () end
implement tabs_drop_kept(ts, i, kept) = let
  var cells = ts val () = drop_kept_at(cells, i, kept)
in cells end

fun kept_document(path: !Buf, kept: &ClosedDocs >> _): Option_vt(Doc) =
  case+ closed_stamp(path) of
  | ~None_vt() => None_vt()
  | ~Some_vt(now) => closed_take(CLOSED_DOCS_WALK_FUEL, kept, path, now)
implement tabs_open_kept(ts, path, kept) =
  if is_image_file(path) orelse closed_off(kept) then tabs_open(ts, path)
  else case+ kept_document(path, kept) of
  | ~Some_vt(doc) => open_loaded(ts, doc, path)
  | ~None_vt() => tabs_open(ts, path)
