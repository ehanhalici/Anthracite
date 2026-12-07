(* ---- The note on disk (doc.sats) ------------------------------------------------ *)

implement doc_conflict(d) =
    case+ d of
    | @DOC(s) => let
            val c = s.conflict
        in
            fold@(d);
            c
        end

implement doc_set_conflict(d, c) =
    case+ d of
    | @DOC(s) => let
            val () = s.conflict := c
        in
            fold@(d)
        end

implement doc_adopted(d) =
    case+ d of
    | @DOC(s) => let
            val a = s.adopted
        in
            fold@(d);
            a
        end

implement doc_set_adopted(d) =
    case+ d of
    | @DOC(s) => let
            val () = s.adopted := true
        in
            fold@(d)
        end

implement doc_unsaved_at(d) =
    case+ d of
    | @DOC(s) => let
            val t = s.unsaved_at
        in
            fold@(d);
            t
        end

implement doc_set_unsaved(d, at) =
    case+ d of
    | @DOC(s) => let
            val () = s.unsaved_at := at
        in
            fold@(d)
        end

implement doc_set_base(d, b) =
    case+ d of
    | @DOC(s) => let
            val old = s.base
            val () = s.base := b
            val () = buf_free(old)
        in
            fold@(d)
        end

(* Append every byte of src (its whole length, inside its capacity); an empty src appends nothing. *)
fun append_whole{c:nat}(dst: &Buf >> _, src: !BufN(c)): void = let
    val n = bufn_len(src)
in
    if n > 0 then
        buf_append_range(dst, src, 0, n)
    else
        ()
end

implement doc_base_copy(d, dst) =
    case+ d of
    | @DOC(s) => let
            val () = buf_clear(dst)
            val () = buf_index_var(s.base)
            val () = append_whole(dst, s.base)
            val () = buf_unindex_var(s.base)
        in
            fold@(d)
        end

implement doc_base_equals(d, b) =
    case+ d of
    | @DOC(s) => let
            val n = buf_len(s.base)
            val same = ieq(n, buf_len(b)) andalso buf_range_eq(s.base, 0, b, 0, n)
        in
            fold@(d);
            same
        end

fun text_equals_from{n,t:nat}{i:nat | i <= t} .<t-i>. (
    d: !DocOf(n, t),
    t: int(t),
    b: !Buf,
    i: int(i)
): bool =
    if i >= t then
        true
    else if ine(doc_byte_at(d, i), buf_peek(b, i)) then
        false
    else
        text_equals_from(d, t, b, i + 1)

implement doc_text_equals(d, b) = let
    val t = doc_text_len(d)
in
    if ine(t, buf_len(b)) then
        false
    else
        text_equals_from(d, t, b, 0)
end

(* A fresh load: the shell has not yet looked at the note's unsaved copy. *)
fun doc_disk_forget{n,t:nat}(d: !DocOf(n, t)): void = let
    val () = doc_set_base(d, buf_make(0))
    val () = doc_set_unsaved(d, 0L)
    val () = doc_set_conflict(d, DocInSync)
in
    case+ d of
    | @DOC(s) => let
            val () = s.adopted := false
        in
            fold@(d)
        end
end

implement doc_mark_saved(d) = let
    val () = doc_set_base(d, buf_make(0))
    val () = doc_set_unsaved(d, 0L)
    val () = doc_set_conflict(d, DocInSync)
in
    doc_set_adopted(d)
end
