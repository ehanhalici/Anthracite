fun line_heading_pad{n,t:nat}(d: !DocOf(n, t), st: int, en: int, count: int, lh: int): int = let
    val nn = doc_node_count(d)
    val [m:int] m = airlock_int(count)
in
    if m >= 0 then (
        if m <= nn then
            line_heading_pad_left(d, st, en, 0, m, lh, 0)
        else let
            val () = println!(
                "event=heading_padding status=rejected reason=node_count_outside_table count=",
                count,
                " nodes=",
                nn
            )
        in
            0
        end
    ) else let
        val () = println!(
            "event=heading_padding status=rejected reason=negative_node_count count=",
            count
        )
    in
        0
    end
end

implement doc_layout_heading_padding(d, start, stop, node_count, line_height) =
    stored_nat("heading_padding", line_heading_pad(d, start, stop, node_count, line_height))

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
    val () = ast_reparse_v2(doc_clock(d), d, at, del_bytes, ins_bytes)
    val () = fold_apply(d)
in
    edit_note(d, lines0, nodes0, hidden0)
end

(* Insert the n0 bytes of src at the gap: the text grows by n0. *)
fun gap_put{nn,tt:nat}(d: &DocOf(nn, tt) >> Doc, src: !Buf, n0: int): void =
    case+ d of
    | @DOC(s) => let
            val [k:int] k = airlock_int(n0)
        in
            if k >= 0 then let
                val () = gap_insert(s.gap, src, k)
            in
                fold@(d)
            end else let
                val () =
                    println!("event=gap_put status=rejected reason=negative_length length=", n0)
            in
                fold@(d)
            end
        end

fun sel_span{nD1,tD1:nat}(d: !DocOf(nD1, tD1), a: &int >> _, b: &int >> _): void = let
    val c = d_caret(d)
    val k = d_anchor(d)
in
    if c < k then
        (a := c; b := k)
    else
        (a := k; b := c)
end

(* Drop the bytes [a, e) of a text of length tt. *)
fun cut_span{nn,tt:nat}{a,e:nat | a < e; e <= tt}(
    d: &DocOf(nn, tt) >> Doc,
    a: int(a),
    e: int(e)
): void =
    case+ d of
    | @DOC(s) => let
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
    val () = d_set_caret(d, a)
    val () = d_set_anchor(d, a)
    val () = d_bump_ver(d)
    val () = fold_shift(d, a, isub(a, b))
in
    reparse(d, a, old)
end

fun remove_between(d: &Doc >> Doc, a0: int, b0: int): void = let
    val len = doc_text_len(d)
    val [a:int] a = airlock_int(if a0 < 0 then 0 else a0)
    val [e:int] e = airlock_int(if b0 > len then len else b0)
in
    if a < 0 then
        ()
    else if a >= e then
        ()
    else if e > len then
        ()
    else
        remove_cut(d, a, e)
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

fun doc_gap_copy_to_buf{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    src_off: int,
    dst: !Buf,
    dst_off: int,
    n: int
): void =
    case+ d of
    | @DOC(s) => let
            val () = gap_copy_out(s.gap, dst, dst_off, src_off, n)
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

(* The NUL terminator at byte n of the n+1 bytes just resized: the capacity is
   restated as a static index (a no-op after the resize). *)
fun text_terminate{c,k:nat}(dst: &BufN(c) >> BufN(c2), k: int(k)): #[c2:nat] void = let
    val () = bufn_reserve(dst, k + 1)
in
    bufn_set(dst, k, 0)
end

implement doc_text(d, dst) = let
    val n = doc_text_len(d)
    val () = buf_resize(dst, iadd(n, 1))
    val lo = d_lo(d)
    val hi = d_hi(d)
    val () =
        if igt(lo, 0) then
            doc_gap_copy_to_buf(d, 0, dst, 0, lo)
        else
            ()
    val tail = isub(n, lo)
    val () =
        if igt(tail, 0) then
            doc_gap_copy_to_buf(d, hi, dst, lo, tail)
        else
            ()
    val () = buf_index_var(dst)
    val () = text_terminate(dst, n)
    val () = buf_unindex_var(dst)
in
    buf_extend(dst, n)
end

fun doc_snapshot_curr{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): Buf = let
    var b = buf_make(iadd(doc_text_len(d), 1))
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
