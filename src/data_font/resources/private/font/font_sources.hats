(* Face source bookkeeping: every successful primary/fallback load records its
   path and takes a new process-wide source id (worker fonts reload on change). *)
(* The n bytes of a path, appended in one copy (an empty path appends nothing). *)
fun append_text{n:nat}(b: &Buf >> _, text: string, n: int(n)):<1> void =
    if n = 0 then
        ()
    else
        buf_append(b, c_str_ptr(text), n)

(* The path length is read once; a negative one is rejected visibly and the buffer stays empty. *)
fun replace_text(b: &Buf >> _, text: string):<1> void = let
    val () = buf_clear(b)
    val n = airlock_int(c_strlen(text))
in
    if n >= 0 then
        append_text(b, text, n)
    else
        println!("event=font_source_path status=rejected reason=negative_length")
end

(* The process-wide counter starts at 0 and counts up; it goes negative only after 2^31 loads. That
   is rejected visibly and the id reads 0 (no source recorded), never a stale positive one. *)
fun next_source_id():<1> [n:nat] int(n) = let
    val v = airlock_int(font_source_next())
in
    if v >= 0 then
        v
    else let
        val () = println!("event=font_source_next status=rejected reason=counter_wrapped")
    in
        0
    end
end

implement font_note_primary_path(f, path) =
    case+ f of
    | @FONT(s) => let
            val () = replace_text(s.primary_path, path)
            val () = s.source_id := next_source_id()
        in
            fold@(f)
        end

implement font_note_fallback_path(f, path) =
    case+ f of
    | @FONT(s) => let
            val () = replace_text(s.fallback_path, path)
            val () = s.source_id := next_source_id()
        in
            fold@(f)
        end

implement font_source_id(f) =
    case+ f of
    | @FONT(s) => let
            val id = s.source_id
        in
            fold@(f);
            id
        end

(* The first k bytes of an indexed path, appended to dst (an empty one appends nothing, as the
   copy it replaces did). *)
fun append_first{m,k:nat | k <= m}(dst: &Buf >> _, path: !BufN(m), k: int(k)):<1> void =
    if k = 0 then
        ()
    else
        buf_append_range(dst, path, 0, k)

(* A recorded path is indexed for the copy; its whole length lies inside its capacity. *)
fun append_path(dst: &Buf >> _, path: &Buf >> _):<1> void = let
    val () = buf_index_var(path)
    val k = bufn_len(path)
    val () = append_first(dst, path, k)
in
    buf_unindex_var(path)
end

implement font_source_paths(f, primary, fallback) =
    case+ f of
    | @FONT(s) => let
            val () = append_path(primary, s.primary_path)
            val () = append_path(fallback, s.fallback_path)
        in
            fold@(f)
        end
