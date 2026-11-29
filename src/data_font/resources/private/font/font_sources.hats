(* Face source bookkeeping: every successful primary/fallback load records its
   path and takes a new process-wide source id (worker fonts reload on change). *)
fun append_text{n:nat} .<n>. (left: int(n), b: &Buf >> _, text: string, i: int): void =
    if left = 0 then
        ()
    else let
        val () = buf_push(b, c_str_byte(text, i))
    in
        append_text(left - 1, b, text, iadd(i, 1))
    end

(* The path length is read once; a negative one is rejected visibly and the buffer stays empty. *)
fun replace_text(b: &Buf >> _, text: string): void = let
    val () = buf_clear(b)
    val n = airlock_int(c_strlen(text))
in
    if n >= 0 then
        append_text(n, b, text, 0)
    else
        println!("event=font_source_path status=rejected reason=negative_length")
end

(* The process-wide counter starts at 0 and counts up; it goes negative only after 2^31 loads. That
   is rejected visibly and the id reads 0 (no source recorded), never a stale positive one. *)
fun next_source_id(): [n:nat] int(n) = let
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

implement font_source_paths(f, primary, fallback) =
    case+ f of
    | @FONT(s) => let
            val primary_bytes = buf_len(s.primary_path)
            val fallback_bytes = buf_len(s.fallback_path)
            val () = buf_append_at(primary, s.primary_path, 0, primary_bytes)
            val () = buf_append_at(fallback, s.fallback_path, 0, fallback_bytes)
        in
            fold@(f)
        end
