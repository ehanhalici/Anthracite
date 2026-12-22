(* nlines caret motions: the motions left are the measure. *)
fun page_down_select_n{nD1,tD1:nat}{k:nat} .<k>. (d: !DocOf(nD1, tD1), k: int(k)):<1> void =
    if k > 0 then let
        val () = doc_down_select(d)
    in
        page_down_select_n(d, arith_sub(k, 1))
    end else
        ()

implement doc_page_down_select(d, nlines) = page_down_select_n(d, nlines)

(* The text of d, whole, as the bytes of a write request. *)
implement doc_save_need(d, path, target) = let
    var b = buf_make(DOC_SAVE_BUFFER_INITIAL_BYTES)
    val () = doc_text(d, b)
in
    NeedWrite(target, need_path(path), b)
end

implement doc_saved(a) =
    case+ a of
    ~AnswerWrite(r) => r

(* The gap capacity of an empty text that will receive `want` bytes: the bytes plus
   64 spare, and at least 256. *)
fn gap_want(want: Sz):<> [w:nat | w <= SZ_MAX + 64] int(w) = let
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
fun fold_closed_callouts{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i)
):<1> void =
    if i >= n then
        ()
    else let
        prval () = doc_bounds(d)
        val () =
            if is_kind(doc_node_kind_at(d, i), KCallout) andalso doc_node_aux_at(d, i) = 2 then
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

(* The first place in [i, stop] from which the text and the snapshot differ; stop when they agree. *)
fun same_until{n,t,c:nat}{i,e:nat | i <= e; e <= t; e <= c; e <= SZ_MAX} .<e-i>. (
    d: !DocOf(n, t),
    snap: !BufN(c),
    i: int(i),
    stop: int(e)
):<1> [r:nat | i <= r; r <= e] int(r) =
    if i >= stop then
        i
    else if doc_byte_at(d, i) = bufn_get(snap, i) then
        same_until(d, snap, arith_add(i, 1), stop)
    else
        i

(* How many bytes the end of the text (length t) and the end of the snapshot (length m) share, at
   most `most`; the last k are known to agree. *)
fun same_at_end{n,t,c,m:nat | m <= c; m <= SZ_MAX}{k,e:nat | k <= e; e <= t; e <= m} .<e-k>. (
    d: !DocOf(n, t),
    snap: !BufN(c),
    t: int(t),
    m: int(m),
    k: int(k),
    most: int(e)
):<1> [r:nat | k <= r; r <= e] int(r) =
    if k >= most then
        k
    else let
        val back = arith_add(k, 1)
    in
        if doc_byte_at(d, arith_sub(t, back)) = bufn_get(snap, arith_sub(m, back)) then
            same_at_end(d, snap, t, m, back, most)
        else
            k
    end

(* An undo or a redo is one edit too: the bytes between the common start and the common end of the
   text and the snapshot. When equal bytes leave its place open ("ab" to "abab"), it is the one at
   the earlier of the two carets, where the edit was made. *)
fun folds_follow_snapshot{n,t,c:nat}(d: !DocOf(n, t), snap: !BufN(c), snap_c: DocPos):<1> void = let
    prval () = doc_bounds(d)
    val t = doc_text_len(d)
    val m = bufn_len(snap)
    val room = min(t, m)
    val near = min(room, min(doc_caret(d), snap_c))
    val before_caret = same_until(d, snap, 0, near)
    val tail = same_at_end(d, snap, t, m, 0, arith_sub(room, before_caret))
    val at = same_until(d, snap, before_caret, arith_sub(room, tail))
    val del = arith_sub(arith_sub(t, tail), at)
    val ins = arith_sub(arith_sub(m, tail), at)
in
    folds_apply_edit(d, at, del, ins)
end

fun folds_restore{n,t:nat}(d: !DocOf(n, t), snap: !Buf, snap_c: DocPos):<1> void = let
    val () = buf_index_borrow(snap)
    val () = folds_follow_snapshot(d, snap, snap_c)
in
    buf_unindex_borrow(snap)
end

fun restore_snapshot(d: &Doc >> Doc, snap_b: Buf, snap_c: DocPos):<1> void = let
    val () =
        if fold_count(d) > 0 then
            folds_restore(d, snap_b, snap_c)
        else
            ()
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
    val () = doc_text_range(d, a, b, sel_buf)
    val () = remove_cut(d, a, b)
    val () = doc_insert_sized_str(d, pre, plen)
    val () = doc_insert_at(d, sel_buf, slen)
    val () = doc_insert_sized_str(d, suf, suflen)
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

fun wrap_at_caret(
    d: &Doc >> Doc,
    a: Sz,
    pre: string,
    plen: Sz,
    suf: string,
    suflen: Sz
):<1> void = let
    val () = doc_insert_sized_str(d, pre, plen)
    val () = doc_insert_sized_str(d, suf, suflen)
    val mid = arith_add(a, plen)
in
    doc_set_caret_move(d, mid)
end

implement doc_wrap(d, pre, plen, suf, suflen) = let
    val () = doc_record(d, OpBreak)
    prval () = doc_bounds(d)
    val sel = doc_selection(d)
in
    if sel.start < sel.finish then
        wrap_selection(d, sel.start, sel.finish, pre, plen, suf, suflen)
    else
        wrap_at_caret(d, sel.start, pre, plen, suf, suflen)
end

fun is_markdown_sized(path: string, plen: Sz):<1> bool =
    if plen >= 3
        andalso cstr_byte(path, arith_sub(plen, 3)) = 46
        andalso (cstr_byte(path, arith_sub(plen, 2)) = 109
            orelse cstr_byte(path, arith_sub(plen, 2)) = 77)
        andalso (cstr_byte(path, arith_sub(plen, 1)) = 100
            orelse cstr_byte(path, arith_sub(plen, 1)) = 68)
    then
        true
    else if plen >= 9 andalso cstr_byte(path, arith_sub(plen, 9)) = 46 then
        true
    else
        false

(* A path too long to be a size (os/cstr.sats) has no Markdown suffix. *)
fun is_markdown_path(path: string):<1> bool =
    case+ strlen_of(path) of
    | ~StrlenFits(n) => is_markdown_sized(path, n)
    | ~StrlenTooLong() => false

implement doc_note_admit(b) = let
    val [l:int] l = buf_len(b)
in
    if l >= 0 then let
        val measured = utf8_measure(b, l)
    in
        if measured.errors = 0 then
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

implement doc_load_note(d, path, note) = let
    val+ ~NoteText(b) = note
    val () = doc_set_md(d, toggle_of(is_markdown_path(path)))
    val () = replace_all(d, b, buf_len(b))
    val () = doc_disk_forget(d)
in
    buf_free(b)
end

(* A missing, unreadable or invalid note leaves the document unchanged: an empty document saved
   over an existing file would destroy it. *)
implement doc_load_read(d, path, r) =
    case+ r of
    | ~NoteRead(note) => let
            val () = doc_load_note(d, path, note)
        in
            DocLoaded()
        end
    | ~NoteMissing() => DocLoadMissing()
    | ~NoteRejected(e) => DocLoadRejected(e)

implement doc_load_free(load) =
    case+ load of
    | ~DocLoaded() => ()
    | ~DocLoadMissing() => ()
    | ~DocLoadRejected(e) => ()
