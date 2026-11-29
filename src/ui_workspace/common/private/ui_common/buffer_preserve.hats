staload "data_font/text/font_text_draw.sats"

implement buffer_preserve(b) = ()

implement buffer_clear(b) = buf_clear(b)

implement buffer_push_byte(b, v) = buf_push(b, v)

implement push_if(b, go, v) =
    if is_on(go) then
        buf_push(b, v)
    else
        buffer_preserve(b)

implement buffer_append_string_range(b, s, i, n) = buf_push_cstr_range(b, s, i, n)

implement buffer_append_string(b, s) = buffer_append_string_range(b, s, 0, c_strlen(s))

implement buffer_append_string_if(b, go, s) =
    if is_on(go) then
        buffer_append_string(b, s)
    else
        buffer_preserve(b)

(* The bytes [i, n) of src (capacity-addressed, like every byte read of a Buf) are copied after the
   logical bytes of dst. A range outside the capacity of src appends nothing and is logged. *)
fun bcat_copy(dst: &Buf >> Buf, src: !Buf, i: int, count: int): void = let
    val at = buf_len(dst)
    val top = airlock_int(iadd(at, count))
in
    if top >= 0 then let
        val () = buf_ensure(dst, iadd(iadd(at, count), 1))
        val () = buf_copy_range(dst, at, src, i, count)
        val () = buf_extend(dst, top)
    in
        buf_terminate(dst)
    end else
        println!(
            "event=buffer_append status=rejected reason=length_overflow at=",
            at,
            " count=",
            count
        )
end

implement buffer_append_range(dst, src, i, n) =
    if ige(i, n) then
        buffer_preserve(dst)
    else if ige(i, 0) andalso ile(n, buf_cap(src)) then
        bcat_copy(dst, src, i, isub(n, i))
    else
        log_error("buffer_append_range", "range outside the source capacity; nothing appended", "")

implement buffer_append_all(dst, src) = let
    val n = buf_len(src)
in
    buffer_append_range(dst, src, 0, n)
end

(* Largest power of ten whose leading digit of v is nonzero (k bounds the steps). *)
fun digits_place{k:nat} .<k>. (k: int(k), v: int, place: int): int =
    if k = 0 then
        place
    else if ige(idiv(v, place), 10) then
        digits_place(k - 1, v, imul(place, 10))
    else
        place

fun digits_places{k:nat} .<k>. (k: int(k), b: &Buf >> Buf, v: int, place: int): void =
    if k = 0 then
        ()
    else if ile(place, 0) then
        ()
    else let
        val () = buffer_push_byte(b, iadd(CHAR_ZERO, imod(idiv(v, place), 10)))
    in
        digits_places(k - 1, b, v, idiv(place, 10))
    end

(* Most significant digit first; nothing for 0. *)
fun digits_sub{v:nat}(b: &Buf >> Buf, v: int(v)): void = let
    val () = buffer_preserve(b)
in
    if v > 0 then
        digits_places(11, b, v, digits_place(10, v, 1))
    else
        ()
end

implement buffer_append_integer(b, n0) = let
    val m = airlock_int(if ilt(n0, 0) then isub(0, n0) else n0)
in
    if m > 0 then let
        val () =
            if ilt(n0, 0) then
                buffer_push_byte(b, CHAR_MINUS)
            else
                ()
    in
        digits_sub(b, m)
    end else if m = 0 then
        buffer_push_byte(b, CHAR_ZERO)
    else
        println!("event=buffer_append_integer status=rejected reason=negation_overflow value=", n0)
end

implement buffer_append_range_if(dst, src, i, n, go) =
    if is_on(go) then
        buffer_append_range(dst, src, i, n)
    else
        buffer_preserve(dst)

implement buffer_equal_from(a, b, i) =
    if ine(buf_len(a), buf_len(b)) then
        false
    else if ige(i, buf_len(a)) then
        true
    else
        buf_range_eq(a, i, b, i, isub(buf_len(a), i))

implement buffer_clone(src) = let
    var d = buf_make(iadd(buf_len(src), 1))
    val n = buf_len(src)
    val () = buffer_append_range(d, src, 0, n)
in
    d
end

(* Terminates the logical content at buf_len; a full buffer is terminated by
   its spare byte (BUG-040: this write used to be dropped silently at len =
   capacity, and the string then ran past the allocation). *)
implement buffer_c_string(b) = let
    val () = buf_terminate(b)
in
    buf_cstr(b)
end

implement ends(b, s) = buf_has_str_at(b, isub(buf_len(b), c_strlen(s)), s, false)

implement ends_ci(b, s) = buf_has_str_at(b, isub(buf_len(b), c_strlen(s)), s, true)

implement strip_md_ext(b) = let
    val n = airlock_int(buf_len(b))
in
    if n > 3 then (
        if ends_ci(b, ".md") then
            buf_truncate(b, n - 3)
        else
            ()
    ) else
        ()
end

implement is_image_path(b) =
    ends_ci(b, ".png")
        orelse ends_ci(b, ".jpg")
        orelse ends_ci(b, ".jpeg")
        orelse ends_ci(b, ".bmp")
        orelse ends_ci(b, ".webp")

implement image_by_name(b) =
    if is_image_path(b) then
        Some_vt(true)
    else if ends_ci(b, ".md") orelse ile(buf_len(b), 0) then
        Some_vt(false)
    else
        None_vt()

implement image_by_state(b, s) =
    case+ image_by_name(b) of
    | ~Some_vt(known) => known
    | ~None_vt() => s.image

implement draw_s(f, r, x, y, s, c) =
    (* The drawn width carries no meaning for draw_s: no caller uses it. *)
    seen_int(font_draw(f, r, x, y, c_str_ptr(s), c_strlen(s), c))

implement join2(a, b) = let
    var d = buf_make(iadd(iadd(buf_len(a), buf_len(b)), 2))
    val na = buf_len(a)
    val slash = igt(na, 0) andalso not(buf_byte_is(a, isub(na, 1), CHAR_SLASH))
    val () = buffer_append_range(d, a, 0, na)
    val () = push_if(d, toggle_of(slash), CHAR_SLASH)
    val () = buffer_append_range(d, b, 0, buf_len(b))
in
    d
end

implement last_slash(path) = let
    val r = buf_rfind_byte(path, 0, airlock_int(buf_len(path)), CHAR_SLASH)
in
    if r >= 0 then r + 1 else 0
end

implement base_name(path, dst) = let
    val a = last_slash(path)
    val () = buffer_clear(dst)
in
    buffer_append_range(dst, path, a, buf_len(path))
end

implement base_name_no_md(path, dst) = let
    val () = base_name(path, dst)
in
    strip_md_ext(dst)
end

fun slash_at(path: !Buf, i: int, a: int): int = let
    val r = buf_rfind_byte(path, airlock_int(i), airlock_int(buf_len(path)), CHAR_SLASH)
in
    if ige(r, 0) then r else a
end

implement dirname_of(path, dst) = let
    val sl = slash_at(path, 0, ~1)
    val () = buffer_clear(dst)
in
    buffer_append_range_if(dst, path, 0, sl, toggle_of(ige(sl, 0)))
end

implement child_path(dir, name, dst) = let
    val () = buffer_clear(dst)
    val () = buffer_append_range(dst, dir, 0, buf_len(dir))
    val nd = buf_len(dir)
    val need_slash = igt(nd, 0) andalso not(buf_byte_is(dir, isub(nd, 1), CHAR_SLASH))
    val () =
        if need_slash then
            buf_push(dst, CHAR_SLASH)
        else
            ()
in
    buffer_append_range(dst, name, 0, buf_len(name))
end

(* A row the table does not hold leaves dst empty. *)
implement row_path(text, meta, row, dst) = let
    val () = buffer_clear(dst)
in
    case+ tree_meta_row(meta, row) of
    | ~Some_vt(r) => buffer_append_range(dst, text, r.text_off, iadd(r.text_off, r.text_len))
    | ~None_vt() => ()
end

implement has_dot_char(b, i) =
    ige(buf_find_byte(b, airlock_int(i), airlock_int(buf_len(b)), CHAR_DOT), 0)

implement texture_is_valid(t) = ine(anth_u2i(t), 0)
