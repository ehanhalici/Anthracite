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

(* The n bytes of src as the whole text, with room for the gap that follows them, and its folds; the
   caret and the anchor are at its start. *)
fun text_replace{nn,tt:nat}{k:nat | k <= SZ_MAX}(
    d: &DocOf(nn, tt) >> DocOf(nn, k),
    src: !Buf,
    n: int(k),
    folds: FoldColumn(k)
):<1> void =
    case+ d of
    | @DOC(s) => let
            val w = gap_want(n)
            val old = s.gap
            val () = gap_free(old)
            val () = s.gap := gap_make(w)
            val () = gap_insert(s.gap, src, n)
            val () = fold_column_free(s.folds)
            val () = s.folds := folds
            val () = s.caret := 0
            val () = s.anchor := 0
        in
            fold@(d)
        end

(* The whole text and its folds replaced; the foldability is left to the caller. *)
fun replace_all_raw{k:nat | k <= SZ_MAX}(
    d: &Doc >> Doc,
    src: !Buf,
    n: int(k),
    folds: FoldColumn(k)
):<1> void = let
    val () = text_replace(d, src, n, folds)
    val () = d_lines_reset(d)
    val () = doc_clear_nodes(d)
    val () = doc_visual_put(d, None_vt())
    val () = d_bump_ver(d)
    val () = rebuild_lines(d)
in
    ast_parse_all(d)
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
    val () = replace_all_raw(d, src, n, FoldsNone())
    val () = fold_apply(d)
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

(* What turns the text of t bytes into a snapshot of `length` bytes: del bytes at `at` give way to
   ins bytes, the rest is alike. *)
typedef SnapshotEdit(t:int) = [a,x,y,m:nat |
    a + x <= t;
    a + y <= m;
    m <= DOC_TEXT_MAX;
    t - x == m - y
] @{
    at = int(a),
    del = int(x),
    ins = int(y),
    length = int(m)
}

(* An undo or a redo is one edit too: the bytes between the common start and the common end of the
   text and the snapshot. When equal bytes leave its place open ("ab" to "abab"), it is the one at
   the earlier of the two carets, where the edit was made. *)
fun snapshot_edit_in{n,t,c:nat}(
    d: !DocOf(n, t),
    snap: !BufN(c),
    snap_c: DocPos
):<1> SnapshotEdit(t) = let
    prval () = doc_bounds(d)
    val t = doc_text_len(d)
    val m = bufn_len(snap)
    val room = min(t, m)
    val near = min(room, min(doc_caret(d), snap_c))
    val before_caret = same_until(d, snap, 0, near)
    val tail = same_at_end(d, snap, t, m, 0, arith_sub(room, before_caret))
    val at = same_until(d, snap, before_caret, arith_sub(room, tail))
in
    @{
        at = at,
        del = arith_sub(arith_sub(t, tail), at),
        ins = arith_sub(arith_sub(m, tail), at),
        length = m
    }
end

fun snapshot_edit{n,t:nat}(d: !DocOf(n, t), snap: !Buf, snap_c: DocPos):<1> SnapshotEdit(t) = let
    val () = buf_index_borrow(snap)
    val edit = snapshot_edit_in(d, snap, snap_c)
    val () = buf_unindex_borrow(snap)
in
    edit
end

(* The fold of a line that began inside the undone bytes and whose rest is now a line of its own
   (two lines pasted in front of a heading): the rest is unchanged text, so its fold moves with
   it. *)
fun rest_fold{nD1,tD1:nat}{a,x:nat | a + x <= DOC_TEXT_MAX}(
    d: !DocOf(nD1, tD1),
    at: int(a),
    del: int(x)
):<1> LineFold = let
    val stop = arith_add(at, del)
    val start = line_start_at(d, stop)
in
    if start > at
        andalso start < stop
        andalso fold_has(d, start)
        andalso line_start_at(d, at) = at
        andalso line_outlives_cut(d, stop, 0)
    then
        LineFolded()
    else
        LineNotFolded()
end

(* A line that begins at an edge of an undone edit: the same line before and after it, whose fold
   is the user's present choice, or one that comes back with the snapshot. *)
datatype EdgeLine =
    | EdgeLineStayed
    | EdgeLineReturned

(* The bytes a snapshot brought back, [at, at + ins), and the lines at its two ends. *)
typedef Returned = [a,y:nat | a + y <= DOC_TEXT_MAX] @{
    at = int(a),
    ins = int(y),
    start = EdgeLine,
    finish = EdgeLine
}

(* The line right after the undone bytes, asked of the old text: where no line began there, it had
   been joined to the one before it. *)
fun finish_line{nD1,tD1:nat}(d: !DocOf(nD1, tD1), stop: DocPos):<1> EdgeLine =
    if line_start_at(d, stop) = stop then
        EdgeLineStayed()
    else
        EdgeLineReturned()

fn edge_returned(line: EdgeLine):<> bool =
    case+ line of
    | EdgeLineStayed() => false
    | EdgeLineReturned() => true

(* Did the line that begins at off come back with the returned bytes? Without any, both ends are
   one place and its line was there all along. *)
fn line_returned(back: Returned, off: DocPos):<> bool = let
    val stop = arith_add(back.at, back.ins)
in
    if back.ins = 0 orelse off < back.at orelse off > stop then
        false
    else if off = back.at then
        edge_returned(back.start)
    else if off = stop then
        edge_returned(back.finish)
    else
        true
end

(* The folds of the snapshot from i on: those of the returned lines are added. *)
fun folds_return_from{nD1,tD1:nat}{n,i:nat | i <= n} .<n-i>. (
    d: !DocOf(nD1, tD1),
    kept: !FoldColumnOf(DOC_TEXT_MAX, n),
    i: int(i),
    back: Returned
):<1> void =
    if i < fold_column_count(kept) then let
        val off = fold_column_at(kept, i)
        val () =
            if line_returned(back, off) then
                fold_add(d, off)
            else
                ()
    in
        folds_return_from(d, kept, i + 1, back)
    end else
        ()

(* The folds of the text without the undone bytes; where none are undone they stay as they are. *)
fun folds_undone{nD1,tD1:nat}{a,x:nat | a + x <= tD1; tD1 <= DOC_TEXT_MAX}(
    d: !DocOf(nD1, tD1),
    at: int(a),
    del: int(x)
):<1> FoldColumn(tD1 - x) =
    if del > 0 then
        folds_cut(d, at, del)
    else
        folds_take(d)

(* The snapshot becomes the text and the folds follow: the cut half of the edit is asked of the old
   text, the inserted half of the new one, and the returned lines bring their own. *)
fun replace_all_followed{nn,tt:nat}(
    d: &DocOf(nn, tt) >> Doc,
    snap: !Buf,
    snap_c: DocPos,
    kept: !KeptFolds
):<1> void = let
    prval () = doc_bounds(d)
    val edit = snapshot_edit(d, snap, snap_c)
    val rest = rest_fold(d, edit.at, edit.del)
    val finish = finish_line(d, arith_add(edit.at, edit.del))
    val outlives_cut = line_outlives_cut(d, edit.at, edit.del)
    var folds = folds_undone(d, edit.at, edit.del)
    val moved = folds_insert(folds, edit.at, edit.ins)
    val () = replace_all_raw(d, snap, edit.length, folds)
    val stop = arith_add(edit.at, edit.ins)
    val () = line_fold_put(d, moved, stop)
    val () = line_fold_put(d, rest, stop)
    val outlives_put = line_outlives_cut(d, edit.at, edit.ins)
    val start =
        if outlives_cut andalso outlives_put then
            EdgeLineStayed()
        else
            EdgeLineReturned()
in
    folds_return_from(d, kept, 0, @{at = edit.at, ins = edit.ins, start = start, finish = finish})
end

(* Without a fold in the text or in the snapshot there is nothing to follow. *)
fun restore_text(d: &Doc >> Doc, snap: !Buf, snap_c: DocPos, kept: !KeptFolds):<1> void = let
    val folded = fold_column_count(kept) > 0 orelse fold_count(d) > 0
in
    if folded then
        replace_all_followed(d, snap, snap_c, kept)
    else let
        val [k:int] n = buf_len(snap)
    in
        replace_all_raw(d, snap, n, FoldsNone{k}())
    end
end

fun restore_snapshot(d: &Doc >> Doc, snap_b: Buf, snap_c: DocPos, kept: KeptFolds):<1> void = let
    val () = restore_text(d, snap_b, snap_c, kept)
    val () = fold_column_free(kept)
    val () = fold_apply(d)
    val () = doc_set_caret_move(d, snap_c)
in
    buf_free(snap_b)
end

implement doc_undo(d) = let
    var u = take_uhist(d)
in
    case+ u of
    | ~HNil() => put_uhist(d, HNil())
    | ~HCons(snap_b, snap_c, kept, rest_u) => let
            val () = put_uhist(d, rest_u)
            val () = push_redo_current(d)
            val () = restore_snapshot(d, snap_b, snap_c, kept)
        in
            set_last_op_and_reset_count(d, OpNone)
        end
end

implement doc_redo(d) = let
    var r = take_rhist(d)
in
    case+ r of
    | ~HNil() => put_rhist(d, HNil())
    | ~HCons(snap_b, snap_c, kept, rest_r) => let
            val () = put_rhist(d, rest_r)
            val () = push_undo_current(d)
            val () = restore_snapshot(d, snap_b, snap_c, kept)
        in
            set_last_op_and_reset_count(d, OpNone)
        end
end

(* The marks go around the selection, the closing one first so that a stays its start; the wrapped
   bytes are not touched, so a fold on one of their lines stays. *)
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
    val () = doc_set_caret_move(d, b)
    val () = doc_insert_sized_str(d, suf, suflen)
    val () = doc_set_caret_move(d, a)
    val () = doc_insert_sized_str(d, pre, plen)
    (* The caret goes to the end of the wrapped text; each step stops at the new text length,
       which is where the move itself would stop. *)
    val t2 = doc_text_len(d)
    val p1 = min(t2, arith_add(b, plen))
    val new_pos = min(t2, arith_add(p1, suflen))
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
