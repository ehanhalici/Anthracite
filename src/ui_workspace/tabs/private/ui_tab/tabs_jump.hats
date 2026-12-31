implement tabs_jump_span(ts, idx, line, col, mlen, now) = let
    implement tab_get$work<TabJump> (doc, path, title, scroll) =
        doc_jump_loc(doc, line, col, mlen, now)

    implement tab_get$none<TabJump> () = TabJumpDone()
in
    tabs_get<TabJump>(ts, idx)
end

implement tabs_select_word_at(ts, idx, pos) = let
    implement tab_at$work<>(doc, path, title, scroll) = let
        (* whether a word was selected: the caller reads it back from the caret and the anchor *)
        val _ = doc_select_word_at(doc, pos)
    in
        ()
    end
in
    tabs_at<>(ts, idx)
end

implement tabs_select_span(ts, idx, anchor, caret) = let
    implement tab_at$work<>(doc, path, title, scroll) = let
        val () = doc_set_caret_move(doc, anchor)
    in
        doc_set_caret_extend(doc, caret)
    end
in
    tabs_at<>(ts, idx)
end

implement tabs_caret(ts, idx) = let
    implement tab_get$work<Nat> (doc, path, title, scroll) = doc_caret(doc)

    implement tab_get$none<Nat> () = 0
in
    tabs_get<Nat>(ts, idx)
end

implement tabs_anchor(ts, idx) = let
    implement tab_get$work<Nat> (doc, path, title, scroll) = doc_anchor(doc)

    implement tab_get$none<Nat> () = 0
in
    tabs_get<Nat>(ts, idx)
end

fun tabs_copy_doc_text_walk{n:nat} .<n>. (
    ts: !TabList(n),
    p: !Buf,
    dst: &Buf >> _
):<1> [r:nat | r <= 1] int(r) =
    case+ ts of
    | TNil() => 0
    | TCons(doc, path, title, sc, rest) =>
        if cstr_same(buffer_c_string(path), buffer_c_string(p)) then let
            val dlen = doc_text_len(doc)
            val () = buf_ensure(dst, dlen + 2)
            val () = doc_text_range(doc, 0, dlen, dst)
        in
            1
        end else
            tabs_copy_doc_text_walk(rest, p, dst)

implement tabs_copy_doc_text(ts, p, dst) = tabs_copy_doc_text_walk(ts, p, dst)
