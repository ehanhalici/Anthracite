fun doc_insert_reparse(d: &Doc >> Doc, at: int, n: int): void = let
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
fun doc_insert_here{nn,tt,k:nat}(d: &DocOf(nn, tt) >> Doc, src: !Buf, n: int(k)): void = let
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
fun doc_insert_at{k:nat}(d: &Doc >> Doc, src: !Buf, n: int(k)): void = let
    val sel = doc_selection(d)
    val () =
        if sel.start < sel.finish then
            remove_cut(d, sel.start, sel.finish)
        else
            ()
in
    doc_insert_here(d, src, n)
end

(* A negative length inserts nothing and is reported. *)
fun doc_insert_core(d: &Doc >> Doc, src: !Buf, n: int): void = let
    val k = airlock_int(n)
in
    if k >= 0 then
        doc_insert_at(d, src, k)
    else
        println!("event=doc_insert status=rejected reason=negative_length length=", n)
end

(* Record the edit kind from the first byte of a one-byte insertion (the Buf is NUL-terminated
   past its length, so byte 0 exists). *)
fun doc_insert_record{nD1,tD1:nat}(d: !DocOf(nD1, tD1), src: !Buf, n: int): void =
    if ieq(n, 1) then let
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
    doc_insert_core(d, src, n)
end

(* Copy a C address range into an owned Buf once at the boundary. *)
fun doc_fill_ptr_buf(tmp: &Buf >> _, p: ptr, n: int): void = let
    val k = airlock_int(n)
in
    if k > 0 then buf_append(tmp, p, k) else ()
end

implement doc_insert(d, p, n) = let
    var tmp = buf_make(iadd(imax(n, 0), 1))
    val () = doc_fill_ptr_buf(tmp, p, n)
    val () = doc_insert_buf(d, tmp, n)
in
    buf_free(tmp)
end

fun doc_insert_core_str(d: &Doc >> Doc, s: string, n: int): void = let
    var tmp = buf_make(iadd(imax(n, 0), 1))
    val () = doc_fill_ptr_buf(tmp, c_str_ptr(s), n)
    val () = doc_insert_core(d, tmp, n)
in
    buf_free(tmp)
end

(* A position outside the text holds no byte: these answer that visibly (false
   / None); a position inside is read through its proof p < t. *)
fun byte_is{n,t:nat}(d: !DocOf(n, t), p: int, b: int): bool =
    case+ text_ix(doc_text_len(d), p) of
    | @{found = true, at = q} => ieq(doc_byte_at(d, q), b)
    | @{found = false, at = _} => false

(* Is byte b right before position e (the byte at e - 1)? *)
fun byte_before_is{n,t:nat}(d: !DocOf(n, t), e: int, b: int): bool =
    case+ text_ix(doc_text_len(d) + 1, e) of
    | @{found = true, at = q} =>
        if q >= 1 then
            ieq(doc_byte_at(d, q - 1), b)
        else
            false
    | @{found = false, at = _} => false

(* The previous character boundary of a position; a position outside the text does not move. *)
fun prev_pos{n,t:nat}(d: !DocOf(n, t), c: int): int =
    case+ text_ix(doc_text_len(d) + 1, c) of
    | @{found = true, at = p} => doc_cp_prev(d, p)
    | @{found = false, at = _} => c

implement doc_delete_range(d, start, finish) = let
    (* clamp: the delete start is clipped to the text window [0, length] *)
    val a = imax(0, imin(doc_text_len(d), start))
    val b = imax(a, imin(doc_text_len(d), finish))
in
    if igt(b, a) then let
        val () = doc_record(d, OpBreak)
    in
        remove_between(d, a, b)
    end else
        ()
end

implement doc_backspace(d) = let
    val () = doc_record(d, OpBreak)
    val sel = doc_selection(d)
in
    if sel.start < sel.finish then
        remove_cut(d, sel.start, sel.finish)
    else let
        val c = d_caret(d)
        val p = doc_cp_prev(d, c)
    in
        if p < c then remove_cut(d, p, c) else ()
    end
end

implement doc_delete(d) = let
    val () = doc_record(d, OpBreak)
    val sel = doc_selection(d)
in
    if sel.start < sel.finish then
        remove_cut(d, sel.start, sel.finish)
    else let
        val c = d_caret(d)
        val n = doc_cp_next(d, c)
    in
        if c < n then remove_cut(d, c, n) else ()
    end
end

(* The position of the text nearest to i. *)
fun text_pos{t:nat | t <= DOC_TEXT_MAX}(len: int(t), i: int): [c:nat | c <= t] int(c) =
    if i < 0 then
        0
    else
        case+ text_ix(len + 1, i) of
        | @{found = true, at = c} => c
        | @{found = false, at = _} => len

implement doc_set_caret_move(d, i) = let
    val c = text_pos(doc_text_len(d), i)
    val () = d_set_caret(d, c)
in
    d_set_anchor(d, c)
end

implement doc_set_caret_extend(d, i) = d_set_caret(d, text_pos(doc_text_len(d), i))

fun doc_left_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1), keep: Toggle): int = let
    val sel = doc_selection(d)
in
    if is_off(keep) andalso sel.start < sel.finish then
        sel.start
    else
        doc_cp_prev(d, d_caret(d))
end

fun doc_right_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1), keep: Toggle): int = let
    val sel = doc_selection(d)
in
    if is_off(keep) andalso sel.start < sel.finish then
        sel.finish
    else
        doc_cp_next(d, d_caret(d))
end

implement doc_left_move(d) = doc_set_caret_move(d, doc_left_target(d, Off))

implement doc_left_select(d) = doc_set_caret_extend(d, doc_left_target(d, On))

implement doc_right_move(d) = doc_set_caret_move(d, doc_right_target(d, Off))

implement doc_right_select(d) = doc_set_caret_extend(d, doc_right_target(d, On))

fun doc_home_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int =
    doc_line_start(d, doc_line_of(d, d_caret(d)))

fun doc_end_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int = let
    val line = doc_line_of(d, d_caret(d))
    val n = d_nlines(d)
    val e =
        if iadd(line, 1) >= n then
            d_len(d)
        else
            doc_line_start(d, iadd(line, 1))
in
    if igt(e, 0) andalso byte_before_is(d, e, CHAR_LF) then
        isub(e, 1)
    else
        e
end

implement doc_home_move(d) = doc_set_caret_move(d, doc_home_target(d))

implement doc_home_select(d) = doc_set_caret_extend(d, doc_home_target(d))

implement doc_end_move(d) = doc_set_caret_move(d, doc_end_target(d))

implement doc_end_select(d) = doc_set_caret_extend(d, doc_end_target(d))

fun prev_line_target{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    prev: int,
    ls: int,
    col_cps: int,
    wc: int
): int = let
    val st = doc_line_start(d, prev)
    val stop =
        if igt(ls, st) andalso byte_before_is(d, ls, CHAR_LF) then
            isub(ls, 1)
        else
            ls
    val plen_cps = doc_codepoints(d, st, stop)
    val prow = (
        if wc > 0 andalso igt(plen_cps, wc) then
            idiv(isub(plen_cps, 1), wc)
        else
            0
    ): int
    val target_cps = imin(plen_cps, iadd(imul(prow, wc), col_cps))
in
    doc_advance_cps(d, st, stop, target_cps)
end

fun doc_up_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int = let
    val c = d_caret(d)
    val line = doc_line_of(d, c)
    val ls = doc_line_start(d, line)
    val cur_cps = doc_codepoints(d, ls, c)
    val wc = doc_get_wrap(d)
    val col_cps = (if wc > 0 then imod(cur_cps, wc) else cur_cps): int
in
    if wc > 0 andalso ige(cur_cps, wc) then
        doc_advance_cps(d, ls, c, isub(cur_cps, wc))
    else if line <= 0 then
        0
    else
        prev_line_target(d, isub(line, 1), ls, col_cps, wc)
end

fun next_line_target{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    n: int,
    next_line: int,
    col_cps: int
): int = let
    val st = doc_line_start(d, next_line)
    val en =
        if iadd(next_line, 1) >= n then
            d_len(d)
        else
            doc_line_start(d, iadd(next_line, 1))
    val stop =
        if igt(en, st) andalso byte_before_is(d, en, CHAR_LF) then
            isub(en, 1)
        else
            en
    val nlen_cps = doc_codepoints(d, st, stop)
    val target_cps = imin(nlen_cps, col_cps)
in
    doc_advance_cps(d, st, stop, target_cps)
end
