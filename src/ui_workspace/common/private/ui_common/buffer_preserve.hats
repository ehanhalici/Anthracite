staload "data_font/text/font_text_draw.sats"

implement buffer_preserve(b) = ()

implement buffer_clear(b) = buf_clear(b)

implement buffer_push_byte(b, v) = buf_push(b, v)

implement push_if(b, go, v) =
    if is_on(go) then
        buf_push(b, v)
    else
        buffer_preserve(b)

implement buffer_append_string(b, s) = buf_push_cstr(b, s)

implement buffer_append_string_if(b, go, s) =
    if is_on(go) then
        buffer_append_string(b, s)
    else
        buffer_preserve(b)

implement buffer_append_all(dst, src) = let
    val () = buf_index_borrow(src)
    val () = buf_append_whole(dst, src)
in
    buf_unindex_borrow(src)
end

fn rest_in{m,i:nat}(dst: &Buf >> Buf, src: !BufN(m), i: int(i)):<1> void = let
    val n = bufn_len(src)
in
    if i < n then
        buf_append_range(dst, src, i, n - i)
    else
        buffer_preserve(dst)
end

implement buffer_append_rest(dst, src, i) = let
    val () = buf_index_borrow(src)
    val () = rest_in(dst, src, i)
in
    buf_unindex_borrow(src)
end

(* What is left of the length after a non-negative off is a size minus a natural number: it cannot
   overflow, and is negative past the end. *)
fn sized_in{m:nat}{o,l:int}(
    dst: &Buf >> Buf,
    src: !BufN(m),
    off: int(o),
    len: int(l)
):<1> RangeCopy =
    if len = 0 then
        RangeCopied()
    else if len < 0 then
        RangeOutside()
    else if off < 0 then
        RangeOutside()
    else if len <= bufn_len(src) - off then let
        val () = buf_append_range(dst, src, off, len)
    in
        RangeCopied()
    end else
        RangeOutside()

implement buffer_append_sized(dst, src, off, len) = let
    val () = buf_index_borrow(src)
    val r = sized_in(dst, src, off, len)
    val () = buf_unindex_borrow(src)
in
    r
end

(* The digits of v, least significant first. *)
fun digits_low{v:nat} .<v>. (b: &Buf >> Buf, v: int(v)):<1> void =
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
):<!wrt> void =
    if i < j then let
        val x = bufn_get(b, i)
        val y = bufn_get(b, j)
        val () = bufn_set(b, i, y)
        val () = bufn_set(b, j, x)
    in
        bytes_reverse(b, i + 1, j - 1)
    end else
        ()

(* The digits of m + 1, least significant first, with no sum that could pass the int range (m may
   be INT_MAX: the magnitude of INT_MIN is m + 1). *)
fun digits_succ_low{m:nat} .<m>. (b: &Buf >> Buf, m: int(m)):<1> void =
    if m < 9 then
        buffer_push_byte(b, CHAR_ZERO + m + 1)
    else if m < 10 then let
        val () = buffer_push_byte(b, CHAR_ZERO)
    in
        buffer_push_byte(b, CHAR_ZERO + 1)
    end else let
        val d = m % 10
        val q = m / 10
    in
        if d < 9 then let
            val () = buffer_push_byte(b, CHAR_ZERO + d + 1)
        in
            digits_low(b, q)
        end else let
            val () = buffer_push_byte(b, CHAR_ZERO)
        in
            (* a last digit 9 carries: the rest is q + 1 *)
            digits_succ_low(b, q)
        end
    end

(* The bytes from start to the end of b, written least significant digit first, turned most
   significant first. *)
fn digits_turn(b: &Buf >> Buf, start: Sz):<!wrt> void = let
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

(* The digits of v, most significant first; 0 is "0". *)
fn digits_of{v:nat}(b: &Buf >> Buf, v: int(v)):<1> void = let
    val start = buf_len(b)
    val () = digits_low(b, v)
in
    digits_turn(b, start)
end

(* n0 widened and narrowed back: the same value, its range I32_MIN..I32_MAX now in its type. *)
implement buffer_append_integer(b, n0) = let
    val n = int_of_llint(llint_of_any_int(n0))
in
    if n >= 0 then
        digits_of(b, n)
    else let
        (* the magnitude is ~(n + 1) + 1: INT_MIN is written too, with no negation of it *)
        val () = buffer_push_byte(b, CHAR_MINUS)
        val start = buf_len(b)
        val () = digits_succ_low(b, ~(n + 1))
    in
        digits_turn(b, start)
    end
end

implement buffer_equal_from(a, b, i) =
    if buf_len(a) <> buf_len(b) then
        false
    else let
        val n = buf_len(a)
    in
        if i >= n then
            true
        else
            buf_range_eq(a, i, b, i, n - i)
    end

implement buffer_clone(src) = let
    val n = buf_len(src)
    var d = buf_make(n + 1)
    val () = buffer_append_all(d, src)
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

(* The length is compared as the size_t it is before it becomes an int: a suffix no longer than
   b, never a longer length cut to 32 bits. *)
implement ends{m}(b, s) = let
    val n = buf_len(b)
    val len = string1_length(s)
in
    if len <= i2sz(n) then
        buf_has_str_at(b, n - sz2i(len), s)
    else
        false
end

implement ends_ci{m}(b, s) = let
    val n = buf_len(b)
    val len = string1_length(s)
in
    if len <= i2sz(n) then
        buf_has_str_at_ci(b, n - sz2i(len), s)
    else
        false
end

implement strip_md_ext(b) = let
    val n = buf_len(b)
in
    if n <= 3 then
        ()
    else if ends_ci(b, ".md") then
        buf_truncate(b, n - 3)
    else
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
    else if ends_ci(b, ".md") orelse buf_len(b) <= 0 then
        Some_vt(false)
    else
        None_vt()

implement image_by_state(b, s) =
    case+ image_by_name(b) of
    | ~Some_vt(known) => known
    | ~None_vt() => s.image

implement draw_s(f, r, x, y, s, c) =
    case+ strlen_of(s) of
    | ~StrlenFits(n) =>
        (* The drawn width carries no meaning for draw_s: no caller uses it. *)
        seen_int(font_draw(f, r, x, y, c_str_ptr(s), n, c))
    | ~StrlenTooLong() => ()

implement buffer_make_for(a, b, spare) = let
    val sum = a + b
in
    if sum <= SZ_MAX_VALUE then
        buf_make(sum + spare)
    else
        buf_make(sum)
end

implement buffer_make_spare(n, spare, least) =
    if n < 0 then
        buf_make(least)
    else if n <= SZ_MAX_VALUE then
        buf_make(max(least, n + spare))
    else
        buf_make(n)

implement join2(a, b) = let
    val na = buf_len(a)
    val nb = buf_len(b)
    var d = buffer_make_for(na, nb, 2)
    val slash = na > 0 andalso not(buf_byte_is(a, na - 1, CHAR_SLASH))
    val () = buffer_append_all(d, a)
    val () = push_if(d, toggle_of(slash), CHAR_SLASH)
    val () = buffer_append_all(d, b)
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
    buffer_append_rest(dst, path, a)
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
    if sl >= 0 then let
        val () = buffer_append_all(dst, path)
    in
        buf_truncate(dst, sl)
    end else
        buffer_preserve(dst)
end

implement child_path(dir, name, dst) = let
    val () = buffer_clear(dst)
    val nd = buf_len(dir)
    val () = buffer_append_all(dst, dir)
    val need_slash = nd > 0 andalso not(buf_byte_is(dir, nd - 1, CHAR_SLASH))
    val () =
        if need_slash then
            buf_push(dst, CHAR_SLASH)
        else
            ()
in
    buffer_append_all(dst, name)
end

implement row_path(text, meta, row, dst) = let
    val () = buffer_clear(dst)
    val () = buf_index_var(meta)
    val held = meta_at(meta, row) >= 0
    val () = buf_unindex_var(meta)
    val part = tree_meta_path(meta, row)
in
    if not(held) then
        RowPathNone()
    else if not(part.found) then
        RowPathBroken()
    else
        case+ buffer_append_sized(dst, text, part.off, part.len) of
        | RangeCopied() => RowPathRead()
        | RangeOutside() => RowPathBroken()
end

implement has_dot_char_at(b, i) = buf_find_byte(b, i, buf_len(b), CHAR_DOT) >= 0

implement texture_is_valid(t) = u_is_positive_int(t)
