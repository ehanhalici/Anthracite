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

implement doc_base_copy(d, dst) =
    case+ d of
    | @DOC(s) => let
            val () = buf_clear(dst)
            val () = buf_index_var(s.base)
            val () = buf_append_whole(dst, s.base)
            val () = buf_unindex_var(s.base)
        in
            fold@(d)
        end

implement doc_base_equals(d, b) =
    case+ d of
    | @DOC(s) => let
            val n = buf_len(s.base)
            val same = n = buf_len(b) andalso buf_range_eq(s.base, 0, b, 0, n)
        in
            fold@(d);
            same
        end

implement doc_own_write_hold(d, stamp, changes) =
    case+ d of
    | @DOC(s) => let
            val () = s.own_stamp := stamp
            val () = s.own_changes := changes
        in
            fold@(d)
        end

implement doc_own_write_forget(d) =
    case+ d of
    | @DOC(s) => let
            val () = s.own_changes := 0
        in
            fold@(d)
        end

implement doc_own_write_take(d) =
    case+ d of
    | @DOC(s) => let
            val left = s.own_changes
            val stamp = s.own_stamp
        in
            if left > 0 then let
                val () = s.own_changes := left - 1
            in
                fold@(d);
                Some_vt(stamp)
            end else
                (fold@(d); None_vt())
        end

fun text_equals_from{n,t:nat | t <= DOC_TEXT_MAX}{i:nat | i <= t} .<t-i>. (
    d: !DocOf(n, t),
    t: int(t),
    b: !Buf,
    i: int(i)
):<1> bool =
    if i >= t then
        true
    else if doc_byte_at(d, i) <> buf_peek(b, i) then
        false
    else
        text_equals_from(d, t, b, i + 1)

implement doc_text_equals(d, b) = let
    val t = doc_text_len(d)
in
    if t <> buf_len(b) then
        false
    else
        text_equals_from(d, t, b, 0)
end

(* A fresh load: the shell has not yet looked at the note's unsaved copy. *)
fun doc_disk_forget{n,t:nat}(d: !DocOf(n, t)):<1> void = let
    val () = doc_set_base(d, buf_make(0))
    val () = doc_set_unsaved(d, 0LL)
    val () = doc_set_conflict(d, DocInSync)
in
    case+ d of
    | @DOC(s) => let
            val () = s.adopted := false
            val () = s.own_changes := 0
        in
            fold@(d)
        end
end

implement doc_mark_saved(d) = let
    val () = doc_set_base(d, buf_make(0))
    val () = doc_set_unsaved(d, 0LL)
    val () = doc_set_conflict(d, DocInSync)
in
    doc_set_adopted(d)
end
