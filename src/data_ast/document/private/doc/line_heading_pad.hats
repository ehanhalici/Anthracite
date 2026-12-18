fun reparse(d: &Doc >> Doc, at: int, oldlen: int): void = let
    val curlen = d_len(d)
    val delta = isub(curlen, oldlen)
    val del_bytes = (if ilt(delta, 0) then isub(0, delta) else 0)
    val ins_bytes = (if igt(delta, 0) then delta else 0)
    val lines0 = d_nlines(d)
    val nodes0 = doc_node_count(d)
    val hidden0 = edit_hidden_copy(d)
    val () = lines_apply_edit(d, at, del_bytes, ins_bytes)
    val () = folds_apply_edit(d, at, del_bytes, ins_bytes)
    val () = ast_reparse_v2(d, at, del_bytes, ins_bytes)
    val () = fold_apply(d)
in
    edit_note(d, lines0, nodes0, hidden0)
end

(* Insert the n bytes of src at the gap: the text grows by n. *)
fun gap_put{nn,tt,k:nat}(d: &DocOf(nn, tt) >> DocOf(nn, tt + k), src: !Buf, n: int(k)): void =
    case+ d of
    | @DOC(s) => let
            val () = gap_insert(s.gap, src, n)
        in
            fold@(d)
        end

implement doc_selection(d) = text_span(d_caret(d), d_anchor(d))

(* Drop the bytes [a, e) of a text of length tt; the caret and the anchor go to a. *)
fun cut_span{nn,tt:nat}{a,e:nat | a < e; e <= tt}(
    d: &DocOf(nn, tt) >> Doc,
    a: int(a),
    e: int(e)
): void =
    case+ d of
    | @DOC(s) => let
            val () = s.caret := a
            val () = s.anchor := a
            val () = gap_remove(s.gap, a, e)
        in
            fold@(d)
        end

fun remove_cut{nn,tt:nat}{a,b:nat | a < b; b <= tt}(
    d: &DocOf(nn, tt) >> Doc,
    a: int(a),
    b: int(b)
): void = let
    val old = d_len(d)
    val () = cut_span(d, a, b)
    val () = d_bump_ver(d)
    val () = fold_shift(d, a, arith_sub(a, b))
in
    reparse(d, a, old)
end

(* The bytes [a0, b0) clipped to the text: a start past the end or an end before 0 leaves an
   empty range, which removes nothing; both ends are parsed once into positions <= t. *)
fun remove_between(d: &Doc >> Doc, a0: int, b0: int): void = let
    val len = doc_text_len(d)
    prval () = doc_bounds(d)
    val t1 = arith_add(len, 1)
in
    case+ text_ix(t1, if a0 < 0 then 0 else a0) of
    | @{found = false, at = _} => ()
    | @{found = true, at = a} =>
        case+ text_ix(t1, if b0 > len then len else b0) of
        | @{found = false, at = _} => ()
        | @{found = true, at = e} => if a < e then remove_cut(d, a, e) else ()
end

fun doc_gap_copy_to_ptr{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    src_off: int,
    dst: ptr,
    dst_cap: int,
    dst_off: int,
    n: int
): void =
    case+ d of
    | @DOC(s) => let
            val () = gap_copy_ptr(s.gap, src_off, dst, dst_cap, dst_off, n)
        in
            fold@(d)
        end

fun doc_text_out{n,t:nat}{m:nat | t <= m}(d: !DocOf(n, t), dst: !BufN(m)): void =
    case+ d of
    | @DOC(s) => let
            val () = gap_text_out(s.gap, dst)
        in
            fold@(d)
        end

fun doc_slice_calc{nD1,tD1:nat}(d: !DocOf(nD1, tD1), a: int, n: int, dst: ptr, cap: int): void = let
    val lo = d_lo(d)
    val hi = d_hi(d)
in
    if ilt(a, lo) then let
        val l1 = imin(n, isub(lo, a))
        val () = doc_gap_copy_to_ptr(d, a, dst, cap, 0, l1)
        val () =
            if igt(n, l1) then let
                val l2 = isub(n, l1)
                val () = doc_gap_copy_to_ptr(d, hi, dst, cap, l1, l2)
            in
            end else
                ()
    in
    end else let
        val s2 = iadd(hi, isub(a, lo))
        val () = doc_gap_copy_to_ptr(d, s2, dst, cap, 0, n)
    in
    end
end

(* The bytes copied: none for an empty range or a capacity below one. *)
implement doc_slice(d, a0, b0, dst, cap) = let
    val len = d_len(d)
    val a = if a0 < 0 then 0 else a0
    val b = if b0 > len then len else b0
    val [n:int] n = airlock_int(if igt(isub(b, a), cap) then cap else isub(b, a))
in
    if n > 0 then let
        val () = doc_slice_calc(d, a, n, dst, cap)
    in
        n
    end else
        0
end

implement doc_slice_buf(d, a, b, dst, cap) = doc_slice(d, a, b, buf_ptr(dst), cap)

fun doc_range_out{n,t:nat}{a,e:nat | a <= e; e <= t}{m:nat | e - a <= m}(
    d: !DocOf(n, t),
    a: int(a),
    e: int(e),
    dst: !BufN(m)
): void =
    case+ d of
    | @DOC(s) => let
            val () = gap_range_out(s.gap, a, e, dst)
        in
            fold@(d)
        end

(* The bytes [a, e) as the whole of dst: its capacity only grows (bufn_reserve), its length is
   e - a, nothing is written past it. *)
implement doc_text_range(d, a, e, dst) = let
    val k = arith_sub(e, a)
    val () = buf_index_var(dst)
    val () = bufn_reserve(dst, k)
    val () = doc_range_out(d, a, e, dst)
    val () = bufn_set_len(dst, k)
in
    buf_unindex_var(dst)
end

(* The text and its NUL terminator at byte n of the n+1 bytes just resized: the capacity is
   restated as a static index (a no-op after the resize), so both copies and the terminator
   are proven. *)
implement doc_text(d, dst) = let
    val n = doc_text_len(d)
    prval () = doc_bounds(d)
    val n1 = arith_add(n, 1)
    val () = buf_resize(dst, n1)
    val () = buf_index_var(dst)
    val () = bufn_reserve(dst, n1)
    val () = doc_text_out(d, dst)
    val () = bufn_set(dst, n, 0)
    val () = buf_unindex_var(dst)
in
    buf_extend(dst, n)
end

fun doc_snapshot_curr{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): Buf = let
    var b = buf_make(arith_add(doc_text_len(d), 1))
    val () = doc_text(d, b)
in
    b
end

fun get_last_op{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): EditOp =
    case+ d of
    | @DOC(s) => let
            val o = s.last_op
        in
            fold@(d);
            o
        end

fun get_typing_cnt{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int =
    case+ d of
    | @DOC(s) => let
            val c = s.typing_cnt
        in
            fold@(d);
            c
        end

fun set_typing_cnt{nD1,tD1:nat}(d: !DocOf(nD1, tD1), c: int): void =
    case+ d of
    | @DOC(s) => let
            val () = s.typing_cnt := c
        in
            fold@(d)
        end

fun set_last_op_and_reset_count{nD1,tD1:nat}(d: !DocOf(nD1, tD1), opk: EditOp): void =
    case+ d of
    | @DOC(s) => let
            val () = s.last_op := opk
            val () = s.typing_cnt := 0
        in
            fold@(d)
        end

fun push_undo_current{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): void = let
    val snap = doc_snapshot_curr(d)
    val cur_c = doc_caret(d)
    var u = take_uhist(d)
    val u2 = hist_trim(u)
    val u3 = HCons(snap, cur_c, u2)
in
    put_uhist(d, u3)
end

fun push_redo_current{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): void = let
    val cur_snap = doc_snapshot_curr(d)
    val cur_c = doc_caret(d)
    var r = take_rhist(d)
    val r2 = hist_trim(r)
    val r3 = HCons(cur_snap, cur_c, r2)
in
    put_rhist(d, r3)
end

fun doc_record{nD1,tD1:nat}(d: !DocOf(nD1, tD1), opk: EditOp): void = let
    val lo = get_last_op(d)
    val tc = get_typing_cnt(d)
in
    if is_op(opk, OpChar) andalso is_op(lo, OpChar) andalso ilt(tc, 8) then
        set_typing_cnt(d, iadd(tc, 1))
    else let
        val () = push_undo_current(d)
        val () = put_rhist(d, HNil())
        val () = set_last_op_and_reset_count(d, opk)
    in
    end
end
