fun doc_insert_reparse{t:nat}{a,k:nat | a + k <= t}(
    d: &DocText(t) >> Doc,
    at: int(a),
    n: int(k)
):<1> void = let
    prval () = doc_bounds(d)
    val lines0 = d_nlines(d)
    val nodes0 = doc_node_count(d)
    val hidden0 = edit_hidden_copy(d)
    val () = lines_apply_edit(d, at, 0, n)
    val () = folds_apply_edit(d, at, 0, n)
    val () = ast_reparse_v2(d, at, 0, n)
    val () = fold_apply(d)
in
    edit_note(d, lines0, nodes0, hidden0)
end

(* Insert the n bytes of src at the caret; the caret and the anchor go after them. *)
fun doc_insert_here{nn,tt:nat}{k:nat | k <= SZ_MAX}(
    d: &DocOf(nn, tt) >> Doc,
    src: !Buf,
    n: int(k)
):<1> void = let
    val at = d_caret(d)
    val () = gap_move(d, at)
    val () = gap_put(d, src, n)
    prval () = doc_bounds(d)
    val after = arith_add(at, n)
    val () = d_set_caret(d, after)
    val () = d_set_anchor(d, after)
    val () = d_bump_ver(d)
    val () = fold_shift(d, at, n)
in
    doc_insert_reparse(d, at, n)
end

(* The bytes replace the selection. *)
fun doc_insert_at{k:nat | k <= SZ_MAX}(d: &Doc >> Doc, src: !Buf, n: int(k)):<1> void = let
    val sel = doc_selection(d)
    val () =
        if sel.start < sel.finish then
            remove_cut(d, sel.start, sel.finish)
        else
            ()
in
    doc_insert_here(d, src, n)
end

(* Record the edit kind from the first byte of a one-byte insertion (the Buf is NUL-terminated
   past its length, so byte 0 exists). *)
fun doc_insert_record{nD1,tD1:nat}(d: !DocOf(nD1, tD1), src: !Buf, n: Sz):<1> void =
    if n = 1 then let
        val b = c_str_byte(buf_cstr(src), 0)
    in
        if ieq(b, 32) orelse ieq(b, 10) then
            doc_record(d, OpBreak)
        else
            doc_record(d, OpChar)
    end else
        doc_record(d, OpBreak)

implement doc_insert_buf(d, src, n) = let
    val () = doc_insert_record(d, src, n)
in
    doc_insert_at(d, src, n)
end

(* Room for the k bytes and a terminator. k = I32_MAX is past SZ_MAX, so buf_make refuses that
   capacity whether or not the terminator is counted. *)
fn ptr_buf_room{k:nat}(k: int(k)):<> [c:int] int(c) = if k < 2147483647 then arith_add(k, 1) else k

fun doc_fill_ptr_buf{k:int}(tmp: &Buf >> _, p: ptr, k: int(k)):<1> void =
    if k > 0 then buf_append(tmp, p, k) else ()

(* A C address range is copied into an owned Buf once at the boundary: its length is then the
   Buf's, a size (buf_make stops the process for a range past SZ_MAX). A negative length inserts
   nothing and is reported. *)
implement doc_insert(d, p, n) = let
    val k = airlock_int(n)
in
    if k >= 0 then let
        var tmp = buf_make(ptr_buf_room(k))
        val () = doc_fill_ptr_buf(tmp, p, k)
        val l = buf_len(tmp)
        val () = doc_insert_buf(d, tmp, l)
    in
        buf_free(tmp)
    end else let
        val () = doc_record(d, OpBreak)
    in
        println!("event=doc_insert status=rejected reason=negative_length length=", n)
    end
end

(* The first n bytes of s replace the selection. *)
fun doc_insert_sized_str(d: &Doc >> Doc, s: string, n: Sz):<1> void = let
    var tmp = buf_make(arith_add(n, 1))
    val () = doc_fill_ptr_buf(tmp, c_str_ptr(s), n)
    val () = doc_insert_at(d, tmp, n)
in
    buf_free(tmp)
end

(* A position outside the text holds no byte: these answer that visibly (false
   / None); a position inside is read through its proof p < t. *)
fun byte_is{n,t:nat}(d: !DocOf(n, t), p: int, b: int):<1> bool =
    case+ text_ix(doc_text_len(d), p) of
    | @{found = true, at = q} => ieq(doc_byte_at(d, q), b)
    | @{found = false, at = _} => false

implement doc_delete_range(d, start, finish) = let
    (* clamp: the delete start is clipped to the text window [0, length] *)
    val a = max(0, min(doc_text_len(d), start))
    val b = max(a, min(doc_text_len(d), finish))
in
    if igt(b, a) then let
        val () = doc_record(d, OpBreak)
    in
        remove_between(d, a, b)
    end else
        ()
end

(* The position of the text nearest to i. *)
fn text_pos{t:nat | t <= DOC_TEXT_MAX}(len: int(t), i: int):<> [c:nat | c <= t] int(c) =
    if i < 0 then
        0
    else
        case+ text_ix(len + 1, i) of
        | @{found = true, at = c} => c
        | @{found = false, at = _} => len

(* The start of line i, a word of the line table, as a position of the text: a word past the text
   is reported and read as its end. *)
fun line_pos{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int):<1> [p:nat | p <= tD1] int(p) = let
    val t = doc_text_len(d)
    val s = doc_line_start(d, i)
in
    if s <= t then
        s
    else let
        val () = stored_rejected("past_text", "line_start", s)
    in
        t
    end
end

(* Where line i of n ends, its line feed included: the start of the next one, or the end of the
   text. *)
fun line_finish{nD1,tD1:nat}{n,i:nat | i <= DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    n: int(n),
    i: int(i)
):<1> [p:nat | p <= tD1] int(p) = let
    val next = arith_add(i, 1)
in
    if next < n then
        line_pos(d, next)
    else
        doc_text_len(d)
end

(* The end of [from, e) without its last byte when that byte is b. *)
fun drop_last{nD1,tD1:nat}{s,e:nat | e <= tD1}(
    d: !DocOf(nD1, tD1),
    from: int(s),
    e: int(e),
    b: int
):<1> [r:nat | r <= e] int(r) =
    if from < e then (
        if ieq(doc_byte_at(d, arith_sub(e, 1)), b) then
            arith_sub(e, 1)
        else
            e
    ) else
        e

fun caret_move_to{nD1,tD1:nat}{c:nat | c <= tD1}(
    d: !DocOf(nD1, tD1),
    c: int(c)
):<!ntm,!wrt> void = let
    val () = d_set_caret(d, c)
in
    d_set_anchor(d, c)
end

implement doc_set_caret_move(d, i) = caret_move_to(d, text_pos(doc_text_len(d), i))

implement doc_set_caret_extend(d, i) = d_set_caret(d, text_pos(doc_text_len(d), i))

(* How the caret rules read a note. *)
fn note_byte{n,t:nat}{p:nat | p < t}(d: !DocOf(n, t), p: int(p)):<!ntm> int = doc_byte_at(d, p)

fn note_back{n,t:nat}{p:nat | p <= t}(
    d: !DocOf(n, t),
    p: int(p)
):<!ntm> [r:nat | r <= p; r == 0 || r < p] int(r) = doc_cp_prev(d, p)

fn note_next{n,t:nat}{p:nat | p <= t}(
    d: !DocOf(n, t),
    length: int(t),
    p: int(p)
):<!ntm> [r:nat | p <= r; r <= t; p == t || p < r] int(r) = doc_cp_next(d, p)

fn note_reader{n,t:nat}(d: !DocOf(n, t)):<> TextReader(DocOf(n, t), t) =
    @{length = d_len(d), byte = note_byte{n,t}, back = note_back{n,t}, next = note_next{n,t}}

implement doc_step_on_screen(d, step) = let
    prval () = doc_bounds(d)
    val read = note_reader(d)
    val caret = d_caret(d)
in
    step_on_screen(d, read, step, caret)
end

implement doc_caret_step(d, motion) = let
    prval () = doc_bounds(d)
    val read = note_reader(d)
    val caret = d_caret(d)
    val mark = d_anchor(d)
    val target = caret_target(d, read, motion, caret, mark)
in
    case+ motion.reach of
    | CaretMoves() => caret_move_to(d, target)
    | CaretSelects() => d_set_caret(d, target)
end

implement doc_cut_step(d, step) = let
    val () = doc_record(d, OpBreak)
    prval () = doc_bounds(d)
    val read = note_reader(d)
    val caret = d_caret(d)
    val mark = d_anchor(d)
    val cut = caret_cut(d, read, step, caret, mark)
in
    if cut.start < cut.finish then
        remove_cut(d, cut.start, cut.finish)
    else
        ()
end

implement doc_backspace(d) = doc_cut_step(d, StepLeft)

implement doc_delete(d) = doc_cut_step(d, StepRight)

fun doc_home_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> [p:nat | p <= tD1] int(p) =
    line_pos(d, doc_line_of(d, d_caret(d)))

fun doc_end_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> [p:nat | p <= tD1] int(p) = let
    val n = d_nlines(d)
    val line = doc_line_of(d, d_caret(d))
in
    drop_last(d, 0, line_finish(d, n, line), CHAR_LF)
end

implement doc_home_move(d) = caret_move_to(d, doc_home_target(d))

implement doc_home_select(d) = d_set_caret(d, doc_home_target(d))

implement doc_end_move(d) = caret_move_to(d, doc_end_target(d))

implement doc_end_select(d) = d_set_caret(d, doc_end_target(d))

(* The last wrapped row of line prev (the line before ls), col code points into it. *)
fun prev_line_target{nD1,tD1:nat}{l,c:nat | l <= tD1; c <= DOC_TEXT_MAX}{w:pos}(
    d: !DocOf(nD1, tD1),
    prev: int,
    ls: int(l),
    col: int(c),
    wc: int(w)
):<1> [p:nat | p <= tD1] int(p) = let
    prval () = doc_bounds(d)
    val st = line_pos(d, prev)
    val stop = drop_last(d, st, ls, CHAR_LF)
    val cps = doc_codepoints(d, st, stop)
    val row_start = (
        if cps > wc then let
            val last = arith_sub(cps, 1)
        in
            arith_sub(last, arith_nmod(last, wc))
        end else
            0
    ): [r:nat | r <= DOC_TEXT_MAX] int(r)
in
    doc_advance_cps(d, st, stop, min(cps, arith_add(row_start, col)))
end

fun doc_up_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> [p:nat | p <= tD1] int(p) = let
    prval () = doc_bounds(d)
    val c = d_caret(d)
    val line = doc_line_of(d, c)
    val ls = line_pos(d, line)
    val col = doc_codepoints(d, ls, c)
    val wc = doc_get_wrap(d)
in
    if col >= wc then
        doc_advance_cps(d, ls, c, arith_sub(col, wc))
    else if line <= 0 then
        0
    else
        prev_line_target(d, arith_sub(line, 1), ls, col, wc)
end

(* Line i of n, col code points into it. *)
fun next_line_target{nD1,tD1:nat}{n,i:nat | i <= DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    n: int(n),
    i: int(i),
    col: int
):<1> [p:nat | p <= tD1] int(p) = let
    val st = line_pos(d, i)
    val stop = drop_last(d, st, line_finish(d, n, i), CHAR_LF)
    val cps = doc_codepoints(d, st, stop)
in
    doc_advance_cps(d, st, stop, min(cps, col))
end
