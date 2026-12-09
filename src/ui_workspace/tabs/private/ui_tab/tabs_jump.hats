implement tabs_jump_span(ts, idx, line, col, mlen, now) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        if ige(line, 0) then
            doc_jump_loc(doc, line, col, mlen, now)
        else
            ()
in
    tabs_at<>(ts, idx)
end

implement tabs_jump(ts, idx, line, col, now) = tabs_jump_span(ts, idx, line, col, 0, now)

(* The walk ends at cell idx. *)
fun tabs_find_doc_walk{n,i:nat} .<n>. (
    ts: !TabList(n),
    idx: int(i),
    q: !Buf,
    from: int,
    dir: int
): [r:int | r >= ~1] int(r) =
    case+ ts of
    | TNil() => ~1
    | TCons(doc, path, title, sc, rest) =>
        if idx = 0 then
            ix_doc_find(doc, q, from, dir)
        else
            tabs_find_doc_walk(rest, idx - 1, q, from, dir)

(* A negative idx names no tab and finds the default. *)
implement tabs_find_doc(ts, idx, q, from, dir) = let
    val i = tab_ix(idx)
in
    if i >= 0 then
        tabs_find_doc_walk(ts, i, q, from, dir)
    else
        ~1
end

fun doc_select_rng{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), st: int, en: int): void = let
    val () = doc_reveal(doc, st)
    val () = doc_set_caret_move(doc, st)
    val () = doc_set_caret_extend(doc, en)
in
end

implement tabs_select_range(ts, idx, st, en) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        if ige(st, 0) then
            doc_select_rng(doc, st, en)
        else
            ()
in
    tabs_at<>(ts, idx)
end

implement tabs_select_word_at(ts, idx, pos) = let
    implement tab_at$work<>(doc, path, title, scroll) = let
        val _ = doc_select_word_at(doc, pos)
    in
        ()
    end
in
    tabs_at<>(ts, idx)
end

fun tabs_caret_walk{n,i:nat} .<n>. (ts: !TabList(n), idx: int(i)): int =
    case+ ts of
    | TNil() => 0
    | TCons(doc, path, title, sc, rest) =>
        if idx = 0 then
            doc_caret(doc)
        else
            tabs_caret_walk(rest, idx - 1)

(* A byte offset is never negative; a negative value from the document is rejected visibly and reads 0. *)
fun offset_nat(what: string, v: int): [p:nat] int(p) = let
    val p = tab_ix(v)
in
    if p >= 0 then
        p
    else let
        val () =
            println!("event=tab_offset status=rejected reason=negative what=", what, " value=", v)
    in
        0
    end
end

implement tabs_caret(ts, idx) = let
    val i = tab_ix(idx)
in
    if i >= 0 then
        offset_nat("caret", tabs_caret_walk(ts, i))
    else
        0
end

fun tabs_anchor_walk{n,i:nat} .<n>. (ts: !TabList(n), idx: int(i)): int =
    case+ ts of
    | TNil() => 0
    | TCons(doc, path, title, sc, rest) =>
        if idx = 0 then
            doc_anchor(doc)
        else
            tabs_anchor_walk(rest, idx - 1)

implement tabs_anchor(ts, idx) = let
    val i = tab_ix(idx)
in
    if i >= 0 then
        offset_nat("anchor", tabs_anchor_walk(ts, i))
    else
        0
end

fun tabs_copy_doc_text_walk{n:nat} .<n>. (
    ts: !TabList(n),
    p: !Buf,
    dst: &Buf >> _
): [r:nat | r <= 1] int(r) =
    case+ ts of
    | TNil() => 0
    | TCons(doc, path, title, sc, rest) =>
        if ieq(c_strcmp(buffer_c_string(path), buffer_c_string(p)), 0) then let
            val dlen = doc_text_len(doc)
            val () = buf_ensure(dst, dlen + 2)
            val cap = buf_cap(dst)
            val n = doc_slice_buf(doc, 0, dlen, dst, cap)
            val fitted = buf_set_len_checked(dst, n)
            val () =
                if fitted then
                    ()
                else
                    println!("event=buf_length status=failed reason=length_outside_capacity")
        in
            if fitted then 1 else 0
        end else
            tabs_copy_doc_text_walk(rest, p, dst)

implement tabs_copy_doc_text(ts, p, dst) = tabs_copy_doc_text_walk(ts, p, dst)
