fun reparse(d: &Doc >> Doc, at: Sz, oldlen: Sz):<1> void = let
    val curlen = doc_text_len(d)
    val delta = arith_sub(curlen, oldlen)
    val del_bytes = (if delta < 0 then arith_sub(0, delta) else 0): Sz
    val ins_bytes = (if delta > 0 then delta else 0): Sz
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
fun gap_put{nn,tt:nat}{k:nat | k <= SZ_MAX}(
    d: &DocOf(nn, tt) >> DocOf(nn, tt + k),
    src: !Buf,
    n: int(k)
):<1> void =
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
):<1> void =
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
):<1> void = let
    prval () = doc_bounds(d)
    val old = d_len(d)
    val () = cut_span(d, a, b)
    val () = d_bump_ver(d)
    val () = fold_shift(d, a, arith_sub(a, b))
in
    reparse(d, a, old)
end

(* The bytes [a0, b0) clipped to the text: a start past the end or an end before 0 leaves an
   empty range, which removes nothing; both ends are parsed once into positions <= t. *)
fun remove_between(d: &Doc >> Doc, a0: int, b0: int):<1> void = let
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

fun doc_text_out{n,t:nat}{m:nat | t <= m}(d: !DocOf(n, t), dst: !BufN(m)):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = gap_text_out(s.gap, dst)
        in
            fold@(d)
        end

fun doc_range_out{n,t:nat}{a,e:nat | a <= e; e <= t}{m:nat | e - a <= m}(
    d: !DocOf(n, t),
    a: int(a),
    e: int(e),
    dst: !BufN(m)
):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = gap_range_out(s.gap, a, e, dst)
        in
            fold@(d)
        end

(* The n bytes at a of the text copied to the start of dst: they lie inside the capacity of dst,
   or nothing is copied and it is reported. The length of dst is not changed. *)
fun slice_copy_to{nD1,tD1,m,a,n:nat | a + n <= tD1}(
    d: !DocOf(nD1, tD1),
    a: int(a),
    n: int(n),
    dst: !BufN(m)
):<1> [r:nat | r <= n] int(r) = let
    val room = bufn_capacity(dst)
in
    if n <= room then let
        prval () = doc_bounds(d)
        val () = doc_range_out(d, a, arith_add(a, n), dst)
    in
        n
    end else let
        val () = stored_rejected("past_capacity", "slice_dest", n)
    in
        0
    end
end

fun slice_copy{nD1,tD1,a,n:nat | a + n <= tD1}(
    d: !DocOf(nD1, tD1),
    a: int(a),
    n: int(n),
    dst: !Buf
):<1> [r:nat | r <= n] int(r) = let
    val () = buf_index_borrow(dst)
    val copied = slice_copy_to(d, a, n, dst)
in
    buf_unindex_borrow(dst);
    copied
end

(* The bytes [a, b) of the text, at most cap of them. *)
fun slice_span{nD1,tD1,a,b:nat | a <= b; b <= tD1}{c:nat | c <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    a: int(a),
    b: int(b),
    dst: !Buf,
    cap: int(c)
):<1> [k:nat | k <= c] int(k) = let
    prval () = doc_bounds(d)
    val avail = arith_sub(b, a)
    val n = (if avail > cap then cap else avail): [n:nat | a + n <= b; n <= c] int(n)
in
    if n > 0 then slice_copy(d, a, n, dst) else 0
end

(* clamp: a capacity past the largest size cannot take more than the text holds, so the bytes
   copied are the same for SZ_MAX as for it. A capacity below one copies nothing. *)
fun slice_capped{nD1,tD1,a,b:nat | a <= b; b <= tD1}{c:int}(
    d: !DocOf(nD1, tD1),
    a: int(a),
    b: int(b),
    dst: !Buf,
    cap: int(c)
):<1> [k:nat | k <= max(c,0)] int(k) =
    if cap > SZ_MAX_VALUE then
        slice_span(d, a, b, dst, SZ_MAX_VALUE)
    else if cap >= 0 then
        slice_span(d, a, b, dst, cap)
    else
        0

(* The bytes copied: none for an empty range or a capacity below one. A start past the text and an
   end before it leave an empty range; a start before the text is the text start and an end past it
   the text end. *)
implement doc_slice_buf(d, a0, b0, dst, cap) = let
    val len = doc_text_len(d)
    prval () = doc_bounds(d)
    val t1 = arith_add(len, 1)
in
    case+ text_ix(t1, if a0 < 0 then 0 else a0) of
    | @{found = false, at = _} => 0
    | @{found = true, at = a} =>
        case+ text_ix(t1, if b0 > len then len else b0) of
        | @{found = false, at = _} => 0
        | @{found = true, at = b} =>
            if a >= b then
                0
            else
                slice_capped(d, a, b, dst, cap)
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

fun doc_snapshot_curr{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> Buf = let
    var b = buf_make(arith_add(doc_text_len(d), 1))
    val () = doc_text(d, b)
in
    b
end

fn get_last_op{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<> EditOp =
    case+ d of
    | @DOC(s) => let
            val o = s.last_op
        in
            fold@(d);
            o
        end

fn get_typing_cnt{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<> TypingCount =
    case+ d of
    | @DOC(s) => let
            val c = s.typing_cnt
        in
            fold@(d);
            c
        end

fun set_typing_cnt{nD1,tD1:nat}(d: !DocOf(nD1, tD1), c: TypingCount):<!ntm,!wrt> void =
    case+ d of
    | @DOC(s) => let
            val () = s.typing_cnt := c
        in
            fold@(d)
        end

fun set_last_op_and_reset_count{nD1,tD1:nat}(d: !DocOf(nD1, tD1), opk: EditOp):<!ntm,!wrt> void =
    case+ d of
    | @DOC(s) => let
            val () = s.last_op := opk
            val () = s.typing_cnt := 0
        in
            fold@(d)
        end

fun push_undo_current{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void = let
    val snap = doc_snapshot_curr(d)
    val cur_c = doc_caret(d)
    var u = take_uhist(d)
    val u2 = hist_trim(u)
    val u3 = HCons(snap, cur_c, u2)
in
    put_uhist(d, u3)
end

fun push_redo_current{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void = let
    val cur_snap = doc_snapshot_curr(d)
    val cur_c = doc_caret(d)
    var r = take_rhist(d)
    val r2 = hist_trim(r)
    val r3 = HCons(cur_snap, cur_c, r2)
in
    put_rhist(d, r3)
end

fn typing_cnt_next(tc: TypingCount):<> TypingCount = if tc < 8 then arith_add(tc, 1) else tc

fun doc_record{nD1,tD1:nat}(d: !DocOf(nD1, tD1), opk: EditOp):<1> void = let
    val lo = get_last_op(d)
    val tc = get_typing_cnt(d)
in
    if is_op(opk, OpChar) andalso is_op(lo, OpChar) andalso ilt(tc, 8) then
        set_typing_cnt(d, typing_cnt_next(tc))
    else let
        val () = push_undo_current(d)
        val () = put_rhist(d, HNil())
        val () = set_last_op_and_reset_count(d, opk)
    in
    end
end
