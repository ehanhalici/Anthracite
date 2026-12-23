(* The lines and the nodes after del bytes at `at` were removed (the folds have followed). *)
fun reparse_cut{t:nat}{a:nat | a <= t}(d: &DocText(t) >> Doc, at: int(a), del: Sz):<1> void = let
    prval () = doc_bounds(d)
    val lines0 = d_nlines(d)
    val nodes0 = doc_node_count(d)
    val hidden0 = edit_hidden_copy(d)
    val () = lines_apply_edit(d, at, del, 0)
    val () = ast_reparse_v2(d, at, del, 0)
    val () = fold_apply(d)
in
    edit_note(d, lines0, nodes0, hidden0)
end

(* Insert the n bytes of src at the gap: the text grows by n and its folds are the given ones. *)
fun gap_put{nn,tt:nat}{k,c:nat | k <= SZ_MAX; k <= c}(
    d: &DocOf(nn, tt) >> DocOf(nn, tt + k),
    src: !BufN(c),
    n: int(k),
    folds: FoldColumn(tt + k)
):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = gap_insert(s.gap, src, n)
            val () = fold_column_free(s.folds)
            val () = s.folds := folds
        in
            fold@(d)
        end

implement doc_selection(d) = text_span(d_caret(d), d_anchor(d))

(* Drop the bytes [a, e) of a text of length tt; the caret and the anchor go to a, the folds are the
   given ones. *)
fun cut_span{nn,tt:nat}{a,e:nat | a < e; e <= tt}(
    d: &DocOf(nn, tt) >> DocOf(nn, tt - (e - a)),
    a: int(a),
    e: int(e),
    folds: FoldColumn(tt - (e - a))
):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = s.caret := a
            val () = s.anchor := a
            val () = gap_remove(s.gap, a, e)
            val () = fold_column_free(s.folds)
            val () = s.folds := folds
        in
            fold@(d)
        end

fun remove_cut{nn,tt:nat}{a,b:nat | a < b; b <= tt}(
    d: &DocOf(nn, tt) >> Doc,
    a: int(a),
    b: int(b)
):<1> void = let
    prval () = doc_bounds(d)
    val folds = folds_cut(d, a, arith_sub(b, a))
    val () = cut_span(d, a, b, folds)
    val () = d_bump_ver(d)
in
    reparse_cut(d, a, arith_sub(b, a))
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

(* The bytes [a, b) of the text copied to the start of dst, at most the m its capacity holds. The
   length of dst is not changed. *)
fun slice_span{nD1,tD1,m,a,b:nat | a <= b; b <= tD1}(
    d: !DocOf(nD1, tD1),
    a: int(a),
    b: int(b),
    dst: !BufN(m)
):<1> Sz = let
    prval () = doc_bounds(d)
    val n = min(arith_sub(b, a), bufn_capacity(dst))
    val () = doc_range_out(d, a, arith_add(a, n), dst)
in
    n
end

(* The bytes copied: none for an empty range (a start past the text leaves one) or a dst with no
   room. An end past the text is the text end. *)
implement doc_slice_buf(d, a0, b0, dst) = let
    val len = doc_text_len(d)
    (* clamp: the end of the range is cut at the end of the text *)
    val b = min(b0, len)
in
    if a0 >= b then
        0
    else let
        val () = buf_index_borrow(dst)
        val copied = slice_span(d, a0, b, dst)
        val () = buf_unindex_borrow(dst)
    in
        copied
    end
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

(* The folds of the text as it stands. *)
fun folds_kept_curr{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> KeptFolds = let
    prval () = doc_bounds(d)
in
    case+ d of
    | @DOC(s) => let
            val kept = fold_column_copy(s.folds)
        in
            fold@(d);
            kept
        end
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
    prval () = doc_bounds(d)
    val snap = doc_snapshot_curr(d)
    val cur_c = doc_caret(d)
    var u = take_uhist(d)
    val u2 = hist_trim(u)
    val u3 = HCons(snap, cur_c, folds_kept_curr(d), u2)
in
    put_uhist(d, u3)
end

fun push_redo_current{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void = let
    prval () = doc_bounds(d)
    val cur_snap = doc_snapshot_curr(d)
    val cur_c = doc_caret(d)
    var r = take_rhist(d)
    val r2 = hist_trim(r)
    val r3 = HCons(cur_snap, cur_c, folds_kept_curr(d), r2)
in
    put_rhist(d, r3)
end

fn typing_cnt_next(tc: TypingCount):<> TypingCount = if tc < 8 then arith_add(tc, 1) else tc

fun doc_record{nD1,tD1:nat}(d: !DocOf(nD1, tD1), opk: EditOp):<1> void = let
    val lo = get_last_op(d)
    val tc = get_typing_cnt(d)
in
    if is_op(opk, OpChar) andalso is_op(lo, OpChar) andalso tc < 8 then
        set_typing_cnt(d, typing_cnt_next(tc))
    else let
        val () = push_undo_current(d)
        val () = put_rhist(d, HNil())
        val () = set_last_op_and_reset_count(d, opk)
    in
    end
end
