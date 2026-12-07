implement folds_apply_edit(d, at, del_bytes, ins_bytes) =
    case+ d of
    | @DOC(s) => let
            val () = buf_index_var(s.folds)
            val m = bufn_len(s.folds)
            val kept = folds_edit_at(s.folds, m, 0, 0, at, del_bytes, ins_bytes)
            val () = bufn_set_len(s.folds, 4 * kept)
            val () = buf_unindex_var(s.folds)
        in
            fold@(d)
        end

fun fold_clear{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): void = d_folds_clear(d)

fun document_field_get{nD1,tD1:nat}(d: !DocOf(nD1, tD1), w: int): int =
    case+ d of
    | @DOC(s) => let
            val v =
                if w = DOC_FIELD_CARET then
                    s.caret
                else if w = DOC_FIELD_ANCHOR then
                    s.anchor
                else
                    s.span
        in
            fold@(d);
            v
        end

fun document_field_set{nD1,tD1:nat}(d: !DocOf(nD1, tD1), w: int, v: int): void =
    case+ d of
    | @DOC(s) => let
            val () =
                if w = DOC_FIELD_CARET then
                    s.caret := v
                else if w = DOC_FIELD_ANCHOR then
                    s.anchor := v
                else
                    s.span := v
        in
            fold@(d)
        end

fun d_lo{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int =
    case+ d of
    | @DOC(s) => let
            val n = gap_lo(s.gap)
        in
            fold@(d);
            n
        end

fun d_hi{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int =
    case+ d of
    | @DOC(s) => let
            val n = gap_hi(s.gap)
        in
            fold@(d);
            n
        end

fun d_len{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int(tD1) =
    case+ d of
    | @DOC(s) => let
            val n = gap_len(s.gap)
        in
            fold@(d);
            n
        end

fun d_caret{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int = document_field_get(d, DOC_FIELD_CARET)

fun d_anchor{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int = document_field_get(d, DOC_FIELD_ANCHOR)

(* The counts are the logical lengths of their tables (see lines_buf_make). *)
fun d_nlines{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): [n:nat | n <= DOC_LINE_MAX] int(n) =
    case+ d of
    | @DOC(s) => let
            val () = buf_index_var(s.lines)
            val [l:int] l = bufn_len(s.lines)
            val () = buf_unindex_var(s.lines)
        in
            fold@(d);
            l / 4
        end

fun d_nnodes{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): [n:nat | n <= DOC_NODE_MAX] int(n) =
    case+ d of
    | @DOC(s) => let
            prval () = nodes_bounds(s.nodes)
            val n = nodes_count(s.nodes)
        in
            fold@(d);
            n
        end

fun d_span{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int = document_field_get(d, DOC_FIELD_SPAN)

fun d_set_caret{nD1,tD1:nat}(d: !DocOf(nD1, tD1), v: int): void =
    document_field_set(d, DOC_FIELD_CARET, v)

fun d_set_anchor{nD1,tD1:nat}(d: !DocOf(nD1, tD1), v: int): void =
    document_field_set(d, DOC_FIELD_ANCHOR, v)

(* Declare that the first v line starts / v nodes are in their table (the words
   were stored before; the length stays within the capacity). *)
(* A line count is the table's length / 4: a length outside the capacity is
   reported, never stored. *)
fun lines_len_set(lines: !Buf, v: int): void = let
    val fitted = buf_set_len_checked(lines, imul(v, 4))
in
    if fitted then
        ()
    else
        println!("event=lines_length status=failed reason=outside_capacity")
end

fun d_set_nlines{nD1,tD1:nat}(d: !DocOf(nD1, tD1), v: int): void =
    case+ d of
    | @DOC(s) => let
            val () = lines_len_set(s.lines, v)
        in
            fold@(d)
        end

fun d_set_span{nD1,tD1:nat}(d: !DocOf(nD1, tD1), v: int): void =
    document_field_set(d, DOC_FIELD_SPAN, v)

(* doc_touch only borrows the owner: the length it reads carries no meaning. *)
implement doc_touch(d) = seen_int(doc_text_len(d))

implement doc_caret(d) = d_caret(d)

implement doc_anchor(d) = d_anchor(d)

implement doc_nlines(d) = d_nlines(d)

implement doc_nnodes(d) = d_nnodes(d)

implement doc_span(d) = d_span(d)

implement doc_set_span(d, v) = d_set_span(d, v)

implement doc_span_from(d) =
    case+ d of
    | @DOC(s) => let
            val v = s.span_from
        in
            fold@(d);
            v
        end

implement doc_set_span_from(d, v) =
    case+ d of
    | @DOC(s) => let
            val () = s.span_from := v
        in
            fold@(d)
        end

fun take_uhist{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): Hist =
    case+ d of
    | @DOC(s) => let
            val h = s.uhist
            val () = s.uhist := HNil()
        in
            fold@(d);
            h
        end

fun put_uhist{nD1,tD1:nat}(d: !DocOf(nD1, tD1), h: Hist): void =
    case+ d of
    | @DOC(s) => let
            val old = s.uhist
            val () = s.uhist := h
            val () = fold@(d)
        in
            hist_free(old)
        end

fun take_rhist{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): Hist =
    case+ d of
    | @DOC(s) => let
            val h = s.rhist
            val () = s.rhist := HNil()
        in
            fold@(d);
            h
        end

fun put_rhist{nD1,tD1:nat}(d: !DocOf(nD1, tD1), h: Hist): void =
    case+ d of
    | @DOC(s) => let
            val old = s.rhist
            val () = s.rhist := h
            val () = fold@(d)
        in
            hist_free(old)
        end

implement doc_forget(d) = ()

implement doc_byte_in(d, i, e) = let
    val t = doc_text_len(d)
in
    case+ text_ix(t, i) of
    | @{found = true, at = k} =>
        if ilt(k, e) then let
            val v = doc_byte_at(d, k)
        in
            @{found = true, at = v}
        end else
            @{found = false, at = 0}
    | @{found = false, at = _} => @{found = false, at = 0}
end

implement doc_byte_at(d, p) =
    case+ d of
    | @DOC(s) => let
            val v = gap_byte(s.gap, p)
        in
            fold@(d);
            v
        end

fun copy_bytes_forward(src: !Buf, so: int, dst: !Buf, dst0: int, n: int): void =
    buf_copy_range(dst, dst0, src, so, n)

fun move_bytes_forward(b: !Buf, so: int, dst0: int, n: int): void = buf_move_within(b, dst0, so, n)

fun move_bytes_backward(b: !Buf, so: int, dst0: int, n: int): void = buf_move_within(b, dst0, so, n)

(* Move the gap to the logical position at (a position past the end is the end
   of the text; a negative one moves nothing and is reported). The text length
   is kept, so the owner keeps its type. *)
fun gap_move{nD1,tD1:nat}(d: !DocOf(nD1, tD1), at: int): void =
    case+ d of
    | @DOC(s) => let
            val len = gap_len(s.gap)
            val [p:int] p = airlock_int(at)
        in
            if p >= 0 then let
                val () = gap_move_to(s.gap, clamp_le(len, p))
            in
                fold@(d)
            end else let
                val () = println!("event=gap_move status=rejected reason=negative_position at=", at)
            in
                fold@(d)
            end
        end
