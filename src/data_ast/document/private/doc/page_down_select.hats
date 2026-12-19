(* nlines caret motions: the motions left are the measure. *)
fun page_down_select_n{nD1,tD1:nat}{k:nat} .<k>. (d: !DocOf(nD1, tD1), k: int(k)):<1> void =
    if k > 0 then let
        val () = doc_down_select(d)
    in
        page_down_select_n(d, arith_sub(k, 1))
    end else
        ()

implement doc_page_down_select(d, nlines) = let
    val lines = airlock_int(nlines)
in
    if lines >= 0 then
        page_down_select_n(d, lines)
    else
        println!("event=page_down_select status=rejected reason=negative_lines lines=", nlines)
end

(* The text of d, whole, as the bytes of a write request. *)
implement doc_save_need(d, path, target) = let
    var b = buf_make(DOC_SAVE_BUFFER_INITIAL_BYTES)
    val () = doc_text(d, b)
in
    NeedWrite(target, need_path(path), b)
end

implement doc_saved(a) =
    case+ a of
    ~AnswerWrite(ok) => ok

(* The gap capacity of an empty text that will receive `want` bytes: the bytes plus
   64 spare, and at least 256. *)
fn gap_want(want: Sz):<> [w:nat] int(w) = let
    val room = arith_add(want, 64)
in
    if room > 256 then room else 256
end

(* An empty text with room for n bytes (and the gap that follows it); the caret and the anchor
   are at its start. *)
fun doc_gap_reset{nn,tt:nat}(d: &DocOf(nn, tt) >> DocOf(nn, 0), want: Sz):<1> void =
    case+ d of
    | @DOC(s) => let
            val w = gap_want(want)
            val old = s.gap
            val () = gap_free(old)
            val () = s.gap := gap_make(w)
            val () = s.caret := 0
            val () = s.anchor := 0
        in
            fold@(d)
        end

fun replace_all_raw{k:nat | k <= SZ_MAX}(d: &Doc >> Doc, src: !Buf, n: int(k)):<1> void = let
    val () = doc_gap_reset(d, n)
    val () = d_set_nlines(d, 1)
    val () = d_line_set(d, 0, 0)
    val () = doc_clear_nodes(d)
    val () = doc_visual_put(d, None_vt())
    val () = gap_put(d, src, n)
    val () = d_bump_ver(d)
    val () = rebuild_lines(d)
    val () = ast_parse_all(d)
in
    fold_apply(d)
end

(* A callout written "[!type]-" starts folded: its fold is the line offset the
   region table keys it by. *)
fun fold_closed_callouts{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i)
):<1> void =
    if i >= n then
        ()
    else let
        val () =
            if is_kind(doc_node_kind_at(d, i), KCallout) andalso ieq(doc_node_aux_at(d, i), 2) then
                fold_add(d, doc_line_start(d, doc_line_of(d, doc_node_start_at(d, i))))
            else
                ()
    in
        fold_closed_callouts(d, n, i + 1)
    end

fun fold_closed_callouts_all{n,t:nat}(d: !DocOf(n, t)):<1> void =
    fold_closed_callouts(d, doc_node_count(d), 0)

fun replace_all{k:nat | k <= SZ_MAX}(d: &Doc >> Doc, src: !Buf, n: int(k)):<1> void = let
    val () = put_uhist(d, HNil())
    val () = put_rhist(d, HNil())
    val () = fold_clear(d)
    val () = replace_all_raw(d, src, n)
    val () = fold_closed_callouts_all(d)
in
    fold_apply(d)
end

fun restore_snapshot(d: &Doc >> Doc, snap_b: Buf, snap_c: int):<1> void = let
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

fun wrap_selection{nn,tt:nat}{a,b:nat | a < b; b <= tt}(
    d: &DocOf(nn, tt) >> Doc,
    a: int(a),
    b: int(b),
    pre: string,
    plen: Sz,
    suf: string,
    suflen: Sz
):<1> void = let
    prval () = doc_bounds(d)
    val slen = arith_sub(b, a)
    var sel_buf = buf_make(slen + 1)
    val got = doc_slice_buf(d, a, b, sel_buf, slen)
in
    if got < slen then let
        val () =
            println!("event=wrap status=rejected reason=short_slice wanted=", slen, " got=", got)
    in
        buf_free(sel_buf)
    end else let
        val () = buf_extend(sel_buf, slen)
        val () = remove_cut(d, a, b)
        val () = doc_insert_core_str(d, pre, plen)
        val () = doc_insert_at(d, sel_buf, slen)
        val () = doc_insert_core_str(d, suf, suflen)
        val () = buf_free(sel_buf)
        (* The caret goes to the end of the wrapped text; each step stops at the new text length,
           which is where the move itself would stop. *)
        val t2 = doc_text_len(d)
        val p1 = min(t2, arith_add(a, plen))
        val p2 = min(t2, arith_add(p1, slen))
        val new_pos = min(t2, arith_add(p2, suflen))
    in
        doc_set_caret_move(d, new_pos)
    end
end

fun wrap_at_caret(
    d: &Doc >> Doc,
    a: Sz,
    pre: string,
    plen: Sz,
    suf: string,
    suflen: Sz
):<1> void = let
    val () = doc_insert_core_str(d, pre, plen)
    val () = doc_insert_core_str(d, suf, suflen)
    val mid = arith_add(a, plen)
in
    doc_set_caret_move(d, mid)
end

fun wrap_sized(d: &Doc >> Doc, pre: string, plen: Sz, suf: string, suflen: Sz):<1> void = let
    prval () = doc_bounds(d)
    val sel = doc_selection(d)
in
    if sel.start < sel.finish then
        wrap_selection(d, sel.start, sel.finish, pre, plen, suf, suflen)
    else
        wrap_at_caret(d, sel.start, pre, plen, suf, suflen)
end

implement doc_wrap(d, pre, plen, suf, suflen) = let
    val () = doc_record(d, OpBreak)
in
    case+ text_ix(SZ_BOUND, plen) of
    | @{found = false, at = _} => stored_rejected("beyond_size", "wrap_prefix", plen)
    | @{found = true, at = pl} =>
        case+ text_ix(SZ_BOUND, suflen) of
        | @{found = false, at = _} => stored_rejected("beyond_size", "wrap_suffix", suflen)
        | @{found = true, at = sl} => wrap_sized(d, pre, pl, suf, sl)
end

fun is_markdown_sized(path: string, plen: Sz):<1> bool =
    if plen >= 3
        andalso c_str_byte(path, arith_sub(plen, 3)) = 46
        andalso (c_str_byte(path, arith_sub(plen, 2)) = 109
            orelse c_str_byte(path, arith_sub(plen, 2)) = 77)
        andalso (c_str_byte(path, arith_sub(plen, 1)) = 100
            orelse c_str_byte(path, arith_sub(plen, 1)) = 68)
    then
        true
    else if plen >= 9 andalso c_str_byte(path, arith_sub(plen, 9)) = 46 then
        true
    else
        false

fun is_markdown_path(path: string):<1> bool =
    case+ text_ix(SZ_BOUND, c_strlen(path)) of
    | @{found = false, at = _} => false
    | @{found = true, at = plen} => is_markdown_sized(path, plen)

implement doc_note_admit(b) = let
    val [l:int] l = buf_len(b)
in
    if l >= 0 then let
        val measured = utf8_measure(b, l)
    in
        if ieq(measured.errors, 0) then
            NoteAdmitted(NoteText(b))
        else let
            val () = buf_free(b)
        in
            NoteInvalidUtf8()
        end
    end else let
        val () = buf_free(b)
    in
        NoteInvalidUtf8()
    end
end

implement doc_note_free(note) = let
    val+ ~NoteText(b) = note
in
    buf_free(b)
end

fun install_note(d: &Doc >> Doc, path: string, note: NoteText):<1> void = let
    val+ ~NoteText(b) = note
    val () = doc_set_md(d, toggle_of(is_markdown_path(path)))
    val () = replace_all(d, b, buf_len(b))
    val () = doc_disk_forget(d)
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
fun load_note_read(d: &Doc >> Doc, path: string, r: NoteRead):<1> bool =
    case+ r of
    | ~NoteRead(note) => let
            val () = install_note(d, path, note)
        in
            true
        end
    | ~NoteMissing() => false
    | ~NoteRejected(e) =>
        case+ e of
        | IngressBadUtf8() => let
                val () = println!(
                    "event=doc_read status=rejected reason=bad_utf8 fallback=note_invalid_utf8 path=",
                    path
                )
            in
                false
            end
        | IngressIoFailed() => false
        | IngressMissing() => false
        | IngressTooLarge() => false
        | IngressOutOfRange() => false
        | IngressMalformed() => false

implement doc_load_read(d, path, r) = let
    val () = performance_note(PERF_DOCUMENT_LOADS, 1)
    val res = load_note_read(d, path, r)
    val () =
        if res then
            log_info("DOC", "load_ok", path)
        else
            log_warn("DOC", "load_failed", path)
in
    res
end
