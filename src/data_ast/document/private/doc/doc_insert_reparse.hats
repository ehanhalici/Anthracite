fun doc_insert_reparse(d: &Doc >> Doc, at: int, n: int): void = let
    val lines0 = d_nlines(d)
    val nodes0 = doc_node_count(d)
    val hidden0 = edit_hidden_copy(d)
    val () = lines_apply_edit(d, at, 0, n)
    val () = folds_apply_edit(d, at, 0, n)
    val () = ast_reparse_v2(doc_clock(d), d, at, 0, n)
    val () = fold_apply(d)
in
    edit_note(d, lines0, nodes0, hidden0)
end

fun doc_insert_at(d: &Doc >> Doc, src: !Buf, n: int): void = let
    var a: int = 0
    var b: int = 0
    val () = sel_span(d, a, b)
    val () = if igt(b, a) then remove_between(d, a, b) else ()
    val at = d_caret(d)
    val () = gap_move(d, at)
    val () = gap_put(d, src, n)
    val () = d_set_caret(d, iadd(at, n))
    val () = d_set_anchor(d, iadd(at, n))
    val () = d_bump_ver(d)
    val () = fold_shift(d, at, n)
in
    doc_insert_reparse(d, at, n)
end

(* A negative length inserts nothing and is reported. *)
fun doc_insert_core(d: &Doc >> Doc, src: !Buf, n: int): void =
    if ige(n, 0) then
        doc_insert_at(d, src, n)
    else
        println!("event=doc_insert status=rejected reason=negative_length length=", n)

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

(* The character boundary before pos > 0: left = continuation bytes still allowed to step over
   (a UTF-8 sequence has at most 3), the step bound. Every step moves back one byte. *)
fun utf8_back{n,t:nat}{pos:pos | pos <= t}{k:pos} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    pos: int(pos)
): [r:nat | r < pos] int(r) = let
    val p1 = arith_sub(pos, 1)
    val b = doc_byte_at(d, p1)
in
    if b < 128 orelse b >= 192 then
        p1
    else if left <= 1 then
        p1
    else if p1 > 0 then
        utf8_back(arith_sub(left, 1), d, p1)
    else
        p1
end

fun utf8_prev{n,t:nat}{i:nat | i <= t}(
    d: !DocOf(n, t),
    i: int(i)
): [r:nat | r <= i; r == 0 || r < i] int(r) = if i <= 1 then 0 else utf8_back(4, d, i)

fun utf8_next{n,t:nat}{i:nat | i <= t}(
    d: !DocOf(n, t),
    i: int(i)
): [r:nat | i <= r; r <= t; i == t || i < r] int(r) = let
    val len = doc_text_len(d)
in
    if i >= len then
        len
    else let
        val b = doc_byte_at(d, i)
    in
        if b < 128 then
            (if i + 1 > len then len else i + 1)
        else if b < 224 then
            (if i + 2 > len then len else i + 2)
        else if b < 240 then
            (if i + 3 > len then len else i + 3)
        else
            (if i + 4 > len then len else i + 4)
    end
end

(* The previous / next character boundary of a position; a position outside
   the text does not move. *)
fun prev_pos{n,t:nat}(d: !DocOf(n, t), c: int): int =
    case+ text_ix(doc_text_len(d) + 1, c) of
    | @{found = true, at = p} => utf8_prev(d, p)
    | @{found = false, at = _} => c

fun next_pos{n,t:nat}(d: !DocOf(n, t), c: int): int =
    case+ text_ix(doc_text_len(d) + 1, c) of
    | @{found = true, at = p} => utf8_next(d, p)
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
    var a: int = 0
    var b: int = 0
    val () = sel_span(d, a, b)
in
    if igt(b, a) then
        remove_between(d, a, b)
    else let
        val c = d_caret(d)
    in
        if c <= 0 then
            ()
        else let
            val pv = prev_pos(d, c)
        in
            remove_between(d, pv, c)
        end
    end
end

implement doc_delete(d) = let
    val () = doc_record(d, OpBreak)
    var a: int = 0
    var b: int = 0
    val () = sel_span(d, a, b)
in
    if igt(b, a) then
        remove_between(d, a, b)
    else let
        val c = d_caret(d)
        val n = next_pos(d, c)
    in
        if ile(n, c) then () else remove_between(d, c, n)
    end
end

implement doc_set_caret_move(d, i) = let
    val len = d_len(d)
    val c = if i < 0 then 0 else if i > len then len else i
    val () = d_set_caret(d, c)
in
    d_set_anchor(d, c)
end

implement doc_set_caret_extend(d, i) = let
    val len = d_len(d)
    val c = if i < 0 then 0 else if i > len then len else i
in
    d_set_caret(d, c)
end

fun doc_left_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1), keep: Toggle): int = let
    val c = d_caret(d)
    val a = d_anchor(d)
in
    if is_off(keep) andalso ine(c, a) then
        imin(c, a)
    else
        prev_pos(d, c)
end

fun doc_right_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1), keep: Toggle): int = let
    val c = d_caret(d)
    val a = d_anchor(d)
in
    if is_off(keep) andalso ine(c, a) then
        imax(c, a)
    else
        next_pos(d, c)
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
    col_cps: int,
    wc: int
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
