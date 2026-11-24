staload "os/fs_buf.sats"
fun page_down_select_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), k: int, nlines: int): void =
  if left = 0 then () else (
    if k < nlines then let
      val () = doc_down_select(d)
    in
      page_down_select_left(left - 1, d, iadd(k, 1), nlines)
    end else ()
  )

implement doc_page_down_select(d, nlines) = let
  val lines = airlock_int(nlines)
in
  if lines >= 0 then page_down_select_left(lines, d, 0, nlines)
  else println!("event=page_down_select status=rejected reason=negative_lines lines=", nlines)
end

(* The text of d, whole, as the bytes of a write request. *)
implement doc_save_need(d, path, target) = let
  var b = buf_make(DOC_SAVE_BUFFER_INITIAL_BYTES)
  val () = doc_text(d, b)
in NeedWrite(target, need_path(path), b) end

implement doc_saved(a) = case+ a of ~AnswerWrite(ok) => ok

(* The gap capacity of an empty text that will receive `want` bytes: the bytes plus
   64 spare, and at least 256. *)
fun gap_want(want: int): [w:nat] int(w) = let
  val room = airlock_int(iadd(want, 64))
in
  if room > 256 then room else 256
end

(* An empty text with room for n bytes (and the gap that follows it). *)
fun doc_gap_reset{nn,tt:nat}(d: &DocOf(nn, tt) >> DocOf(nn, 0), want: int): void =
  case+ d of
  | @DOC(s) => let
      val w = gap_want(want)
      val old = s.gap
      val () = gap_free(old)
      val () = s.gap := gap_make(w)
    in
      fold@(d)
    end

fun replace_all_raw(d: &Doc >> Doc, src: !Buf, n: int): void = let
  val () = doc_gap_reset(d, n)
  val () = d_set_caret(d, 0)
  val () = d_set_anchor(d, 0)
  val () = d_set_nlines(d, 1)
  val () = d_line_set(d, 0, 0)
  val () = doc_clear_nodes(d)
  val () = doc_visual_put(d, None_vt())
  val () = if igt(n, 0) then gap_put(d, src, n) else ()
  val () = d_bump_ver(d)
  val () = rebuild_lines(d)
  val () = ast_parse_all(d)
in
  fold_apply(d)
end

(* A callout written "[!type]-" starts folded: its fold is the line offset the
   region table keys it by. *)
fun fold_closed_callouts{n,t:nat}{i:nat | i <= n} .<n-i>. (d: !DocOf(n, t), n: int(n), i: int(i)): void =
  if i >= n then ()
  else let
    val () = if is_kind(doc_node_kind_at(d, i), KCallout) andalso ieq(doc_node_aux_at(d, i), 2)
      then fold_add(d, doc_line_start(d, doc_line_of(d, doc_node_start_at(d, i)))) else ()
  in
    fold_closed_callouts(d, n, i + 1)
  end

fun fold_closed_callouts_all{n,t:nat}(d: !DocOf(n, t)): void = fold_closed_callouts(d, doc_node_count(d), 0)

fun replace_all(d: &Doc >> Doc, src: !Buf, n: int): void = let
  val () = put_uhist(d, HNil())
  val () = put_rhist(d, HNil())
  val () = fold_clear(d)
  val () = replace_all_raw(d, src, n)
  val () = fold_closed_callouts_all(d)
in
  fold_apply(d)
end

fun restore_snapshot(d: &Doc >> Doc, snap_b: Buf, snap_c: int): void = let
  val sn = buf_len(snap_b)
  val () = replace_all_raw(d, snap_b, sn)
  val () = doc_set_caret_move(d, snap_c)
  val () = buf_free(snap_b)
in
end

implement doc_undo(d) = let
  var u = take_uhist(d)
in
  case+ u of
  | ~HNil() => put_uhist(d, HNil())
  | ~HCons(snap_b, snap_c, rest_u) => let
      val () = put_uhist(d, rest_u)
      val () = push_redo_current(d)
      val () = restore_snapshot(d, snap_b, snap_c)
    in
      set_last_op_and_reset_count(d, OpNone)
    end
end

implement doc_redo(d) = let
  var r = take_rhist(d)
in
  case+ r of
  | ~HNil() => put_rhist(d, HNil())
  | ~HCons(snap_b, snap_c, rest_r) => let
      val () = put_rhist(d, rest_r)
      val () = push_undo_current(d)
      val () = restore_snapshot(d, snap_b, snap_c)
    in
      set_last_op_and_reset_count(d, OpNone)
    end
end

fun wrap_selection(d: &Doc >> Doc, a: int, b: int, pre: string, plen: int, suf: string, suflen: int): void = let
  val slen = airlock_int(isub(b, a))
in
  if slen < 0 then
    println!("event=wrap status=rejected reason=inverted_selection start=", a, " finish=", b)
  else let
    var sel_buf = buf_make(iadd(slen, 1))
    val got = doc_slice_buf(d, a, b, sel_buf, slen)
  in
    if got < slen then let
      val () = println!("event=wrap status=rejected reason=short_slice wanted=", slen, " got=", got)
    in buf_free(sel_buf) end
    else let
      val () = buf_extend(sel_buf, slen)
      val () = remove_between(d, a, b)
      val () = doc_insert_core_str(d, pre, plen)
      val () = doc_insert_core(d, sel_buf, slen)
      val () = doc_insert_core_str(d, suf, suflen)
      val () = buf_free(sel_buf)
      val new_pos = iadd(a, iadd(plen, iadd(slen, suflen)))
    in
      doc_set_caret_move(d, new_pos)
    end
  end
end

fun wrap_at_caret(d: &Doc >> Doc, a: int, pre: string, plen: int, suf: string, suflen: int): void = let
  val () = doc_insert_core_str(d, pre, plen)
  val () = doc_insert_core_str(d, suf, suflen)
  val mid = iadd(a, plen)
in
  doc_set_caret_move(d, mid)
end

implement doc_wrap(d, pre, plen, suf, suflen) = let
  val () = doc_record(d, OpBreak)
  var a: int = 0
  var b: int = 0
  val () = sel_span(d, a, b)
in
  if igt(b, a) then wrap_selection(d, a, b, pre, plen, suf, suflen)
  else wrap_at_caret(d, a, pre, plen, suf, suflen)
end

fun is_markdown_path(path: string): bool = let
  val plen = c_strlen(path)
in
  if plen >= 3 andalso c_str_byte(path, isub(plen, 3)) = 46 andalso (c_str_byte(path, isub(plen, 2)) = 109 orelse c_str_byte(path, isub(plen, 2)) = 77) andalso (c_str_byte(path, isub(plen, 1)) = 100 orelse c_str_byte(path, isub(plen, 1)) = 68) then true
  else if plen >= 9 andalso c_str_byte(path, isub(plen, 9)) = 46 then true
  else false
end

implement doc_note_admit(b) = let
  val [l:int] l = airlock_int(buf_len(b))
in
  if l >= 0 then let
    val measured = utf8_measure(b, l)
  in
    if ieq(measured.errors, 0) then NoteAdmitted(NoteText(b))
    else let val () = buf_free(b) in NoteInvalidUtf8() end
  end
  else let val () = buf_free(b) in NoteInvalidUtf8() end
end

implement doc_note_free(note) = let val+ ~NoteText(b) = note in buf_free(b) end

fun install_note(d: &Doc >> Doc, path: string, note: NoteText): void = let
  val+ ~NoteText(b) = note
  val () = doc_set_md(d, toggle_of(is_markdown_path(path)))
  val () = replace_all(d, b, buf_len(b))
in
  buf_free(b)
end

implement doc_load_note(d, path, note) = let
  val () = performance_note(PERF_DOCUMENT_LOADS, 1)
  val () = install_note(d, path, note)
in
  log_info("DOC", "load_ok", path)
end

(* A missing, unreadable or invalid note leaves the document unchanged (false): an empty
   document saved over an existing file would destroy it. *)
fun load_note_read(d: &Doc >> Doc, path: string, r: NoteRead): bool =
  case+ r of
  | ~NoteRead(note) => let val () = install_note(d, path, note) in true end
  | ~NoteMissing() => false
  | ~NoteRejected(e) => (case+ e of
    | IngressBadUtf8() => let
        val () = println!("event=doc_read status=rejected reason=bad_utf8 fallback=note_invalid_utf8 path=", path)
      in false end
    | IngressIoFailed() => false | IngressMissing() => false | IngressTooLarge() => false
    | IngressOutOfRange() => false | IngressMalformed() => false)

implement doc_load_read(d, path, r) = let
  val () = performance_note(PERF_DOCUMENT_LOADS, 1)
  val res = load_note_read(d, path, r)
  val () = if res then log_info("DOC", "load_ok", path)
           else log_warn("DOC", "load_failed", path)
in
  res
end

(* ---- Transitional (Ingress phase 6): the core readers below are left only for callers
   not yet moved to doc_load_read / doc_save_need; they go when the last one moves. ---- *)
macdef DOC_LOAD_MAX_BYTES = 50000000
macdef DOC_SAVE_VFS_VBUF_INITIAL_BYTES = 512
macdef DOC_SAVE_PHYSICAL_VBUF_INITIAL_BYTES = 512
macdef DOC_LOAD_VBUF_INITIAL_BYTES = 512
implement doc_save(d, path) = let
  var b = buf_make(DOC_SAVE_BUFFER_INITIAL_BYTES)
  val () = doc_text(d, b)
  val n = buf_len(b)
  val ok = fs_write_buf(path, b, n)
  val () = if ieq(ok, 1) then log_info("DOC", "save_ok", path)
           else log_error("DOC", "save_failed", path)
  val () = buf_free(b)
in
  ok
end

implement doc_save_vfs(d, path) = let
  val plen = c_strlen(path)
in
  if plen <= 0 then 0
  else let
    var vbuf = buf_make(DOC_SAVE_VFS_VBUF_INITIAL_BYTES)
    val () = fs_vfs_buf(path, vbuf, 511)
    val vp = buf_cstr(vbuf)
    val vlen = c_strlen(vp)
    val res = if vlen > 0 then doc_save(d, vp) else 0
    val () = buf_free(vbuf)
  in
    res
  end
end

implement doc_save_physical(d, path) = let
  val plen = c_strlen(path)
in
  if plen <= 0 then 0
  else let
    val res = doc_save(d, path)
    var vbuf = buf_make(DOC_SAVE_PHYSICAL_VBUF_INITIAL_BYTES)
    val () = fs_vfs_buf(path, vbuf, 511)
    val vp = buf_cstr(vbuf)
    val vlen = c_strlen(vp)
    val ul = if igt(vlen, 0) andalso ieq(fs_exists(vp), 1) then fs_unlink(vp) else 0
    val () = if ine(ul, 0) then report_failure("vfs_unlink", vp) else ()
    val () = buf_free(vbuf)
  in
    res
  end
end

fun resolve_load_path(path: string, vbuf: !Buf): string = let
  val () = fs_vfs_buf(path, vbuf, 511)
  val vp = buf_cstr(vbuf)
  val vlen = c_strlen(vp)
  val has_vfs = igt(vlen, 0) andalso ieq(fs_exists(vp), 1) andalso igt(fs_size(vp), 0)
in
  if has_vfs then vp else path
end

(* A failed or short read leaves the document unchanged (false): an empty
   document saved over an existing file would destroy it. *)
fun load_doc_file(d: &Doc >> Doc, path: string, actual_path: string): bool =
  case+ text_file_read_max(actual_path, DOC_LOAD_MAX_BYTES) of
  | ~TextFileError(code) => false
  | ~TextFile(b) => (case+ doc_note_admit(b) of
    | ~NoteAdmitted(note) => let val () = install_note(d, path, note) in true end
    | ~NoteInvalidUtf8() => let
        val () = println!("event=doc_read status=rejected reason=bad_utf8 fallback=note_invalid_utf8 path=", path)
      in false end)

implement doc_load(d, path) = let
  val () = performance_note(PERF_DOCUMENT_LOADS, 1)
  var vbuf = buf_make(DOC_LOAD_VBUF_INITIAL_BYTES)
  val actual_path = resolve_load_path(path, vbuf)
  val res = load_doc_file(d, path, actual_path)
  val () = if res then log_info("DOC", "load_ok", path)
           else log_warn("DOC", "load_failed", path)
  val () = buf_free(vbuf)
in
  res
end

(* Var olan bir dosya yuklenemezse bos belge kaydetmeye yol acmamak icin
   hata raporlanir ve 0 doner. Dosya yoksa (yeni belge) 1 doner. *)

implement doc_load_checked(d, path) = let
  val res = doc_load(d, path)
in
  if res then true
  else if ieq(fs_exists(path), 1) then let
    val () = report_failure("doc_load", path)
  in
    false
  end
  else true
end

