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

fun append_refused(): void =
    log_error("buffer_append_range", "range outside the source capacity; nothing appended", "")

(* The len bytes at off of src, whose capacity is m: a positive length inside the capacity is
   the proven copy of buf_append_range (dst grows as needed); an empty one appends nothing, any
   other is refused. What is left of the capacity after a non-negative off is a size minus a
   natural number: it cannot overflow, and is negative past the end. *)
fun sized_in{m:nat}{o,l:int}(dst: &Buf >> Buf, src: !BufN(m), off: int(o), len: int(l)): void =
    if len <= 0 then
        buffer_preserve(dst)
    else if off >= 0 then (
        if len <= bufn_capacity(src) - off then
            buf_append_range(dst, src, off, len)
        else
            append_refused()
    ) else
        append_refused()

(* The range [i, n) of src is the n - i bytes at i; the difference of a natural i below n fits. *)
fun append_in{m:nat}{i,n:int}(dst: &Buf >> Buf, src: !BufN(m), i: int(i), n: int(n)): void =
    if i >= n then
        buffer_preserve(dst)
    else if i >= 0 then
        sized_in(dst, src, i, n - i)
    else
        append_refused()

implement buffer_append_range_of(dst, src, i, n) = let
    val () = buf_index_borrow(src)
    val () = append_in(dst, src, i, n)
in
    buf_unindex_borrow(src)
end

implement buffer_append_range(dst, src, i, n) = let
    val [i1:int] i1 = airlock_int(i)
    val [n1:int] n1 = airlock_int(n)
in
    buffer_append_range_of(dst, src, i1, n1)
end

(* The words of a metadata row are the offset and the length of the range. *)
implement buffer_append_sized(dst, src, off, len) = let
    val () = buf_index_borrow(src)
    val () = sized_in(dst, src, off, len)
in
    buf_unindex_borrow(src)
end

implement buffer_append_all(dst, src) = let
    val n = buf_len(src)
in
    buffer_append_range_of(dst, src, 0, n)
end

(* The digits of v, least significant first. *)
fun digits_low{v:nat} .<v>. (b: &Buf >> Buf, v: int(v)): void =
    if v >= 10 then let
        val () = buffer_push_byte(b, CHAR_ZERO + v % 10)
    in
        digits_low(b, v / 10)
    end else
        buffer_push_byte(b, CHAR_ZERO + v)

(* The bytes [i, j] swapped end for end (j is inside the capacity; i is not past j + 1). *)
fun bytes_reverse{n:nat | n <= SZ_MAX}{i,j:int | 0 <= i; i <= j + 1; j < n} .<j-i+1>. (
    b: !BufN(n),
    i: int(i),
    j: int(j)
): void =
    if i < j then let
        val x = bufn_get(b, i)
        val y = bufn_get(b, j)
        val () = bufn_set(b, i, y)
        val () = bufn_set(b, j, x)
    in
        bytes_reverse(b, i + 1, j - 1)
    end else
        ()

(* The digits of v, most significant first; 0 is "0". *)
fun digits_of{v:nat}(b: &Buf >> Buf, v: int(v)): void = let
    val start = buf_len(b)
    val () = digits_low(b, v)
    val () = buf_index_var(b)
    val last = bufn_len(b) - 1
in
    if start < last then let
        val () = bytes_reverse(b, start, last)
    in
        buf_unindex_var(b)
    end else
        buf_unindex_var(b)
end

implement buffer_append_integer(b, n0) = let
    val [n:int] n = airlock_int(n0)
in
    if n >= 0 then
        digits_of(b, n)
    else if n >= ~2147483647 then let
        val () = buffer_push_byte(b, CHAR_MINUS)
    in
        digits_of(b, ~n)
    end else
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
    val n = buf_len(src)
    var d = buf_make(n + 1)
    val () = buffer_append_range_of(d, src, 0, n)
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
    val n = buf_len(b)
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
    val na = buf_len(a)
    val nb = buf_len(b)
    (* Both are sizes, but two of them and the spare byte of the slash do not fit an int in
       general: the capacity is the one checked sum. *)
    var d = buf_make(iadd(na + nb, 2))
    val slash = na > 0 andalso not(buf_byte_is(a, na - 1, CHAR_SLASH))
    val () = buffer_append_range_of(d, a, 0, na)
    val () = push_if(d, toggle_of(slash), CHAR_SLASH)
    val () = buffer_append_range_of(d, b, 0, nb)
in
    d
end

implement last_slash(path) = let
    val r = buf_rfind_byte(path, 0, buf_len(path), CHAR_SLASH)
in
    if r >= 0 then r + 1 else 0
end

implement base_name(path, dst) = let
    val a = last_slash(path)
    val () = buffer_clear(dst)
in
    buffer_append_range_of(dst, path, a, buf_len(path))
end

implement base_name_no_md(path, dst) = let
    val () = base_name(path, dst)
in
    strip_md_ext(dst)
end

implement dirname_of(path, dst) = let
    val sl = buf_rfind_byte(path, 0, buf_len(path), CHAR_SLASH)
    val () = buffer_clear(dst)
in
    if sl >= 0 then
        buffer_append_range_of(dst, path, 0, sl)
    else
        buffer_preserve(dst)
end

implement child_path(dir, name, dst) = let
    val () = buffer_clear(dst)
    val nd = buf_len(dir)
    val () = buffer_append_range_of(dst, dir, 0, nd)
    val need_slash = nd > 0 andalso not(buf_byte_is(dir, nd - 1, CHAR_SLASH))
    val () =
        if need_slash then
            buf_push(dst, CHAR_SLASH)
        else
            ()
in
    buffer_append_range_of(dst, name, 0, buf_len(name))
end

(* A row the table does not hold leaves dst empty. *)
implement row_path(text, meta, row, dst) = let
    val () = buffer_clear(dst)
    val q = meta_words(meta, row)
in
    if q.found then
        buffer_append_sized(dst, text, q.w2, q.w3)
    else
        ()
end

implement has_dot_char_at(b, i) = buf_find_byte(b, i, buf_len(b), CHAR_DOT) >= 0

implement has_dot_char(b, i) = has_dot_char_at(b, airlock_int(i))

implement texture_is_valid(t) = ine(anth_u2i(t), 0)
