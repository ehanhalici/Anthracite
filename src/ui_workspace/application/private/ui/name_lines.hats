(* ---- A name broken into lines ----

   For a name that is shown whole where one line is too short for it. *)

(* One past the last such byte of text[lo, hi), or lo when it has none. *)
fun name_tip_after{l,h:nat | l <= h; h <= SZ_MAX}(
    text: !Buf,
    lo: int(l),
    hi: int(h),
    byte: ByteValue
): [r:int | l <= r; r <= h] int(r) = let
    val at = buf_rfind_byte(text, lo, hi, byte)
in
    if at >= lo then arith_add(at, 1) else lo
end

(* One past the last space, '-', '_', '.' or '/' of text[lo, hi), or lo when it has none. *)
fun name_tip_break{l,h:nat | l <= h; h <= SZ_MAX}(
    text: !Buf,
    lo: int(l),
    hi: int(h)
): [r:int | l <= r; r <= h] int(r) =
    max(
        name_tip_after(text, lo, hi, 32),
        max(
            name_tip_after(text, lo, hi, 45),
            max(
                name_tip_after(text, lo, hi, 95),
                max(name_tip_after(text, lo, hi, 46), name_tip_after(text, lo, hi, 47))
            )
        )
    )

(* The end of the line starting at st: as many characters as fit max_w, cut after a
   separator in its second half when there is one; at least one character. *)
fun name_tip_line_end{s,n:nat | s < n; n <= SZ_MAX}(
    f: !Font,
    r: !Rend,
    text: &Buf >> _,
    st: int(s),
    n: int(n),
    max_w: UiLen,
    seg: &Buf >> _
): [e:int | s < e; e <= n] int(e) = let
    val () = buffer_clear(seg)
    val () = buffer_append_rest(seg, text, st)
    val len = buf_len(seg)
    val fit = ui_fit_str_bytes(f, r, buf_ptr(seg), len, max_w)
in
    if fit >= arith_sub(n, st) then
        n
    else if fit <= 0 then let
        val step = utf8_advance(text, n, st)
    in
        step.next
    end else let
        val cut = arith_add(st, fit)
        val half = arith_add(st, arith_ndiv(fit, 2))
        val after = name_tip_break(text, half, cut)
    in
        if after > half then after else cut
    end
end

(* The number of lines and the widest of them; left bounds the lines (each takes a byte). *)
fun name_tip_measure{k,l:nat | k + l <= SZ_MAX}{s:nat} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    text: &Buf >> _,
    st: int(s),
    max_w: UiLen,
    seg: &Buf >> _,
    lines: int(l),
    widest: PxNat
): @([r:nat | r <= l + k] int(r), PxNat) = let
    val n = buf_len(text)
in
    if left = 0 then
        @(lines, widest)
    else if st >= n then
        @(lines, widest)
    else let
        val en = name_tip_line_end(f, r, text, st, n, max_w, seg)
        val w = slice_width(f, r, text, st, en, seg)
    in
        name_tip_measure(left - 1, f, r, text, en, max_w, seg, arith_add(lines, 1), max(widest, w))
    end
end

fun name_tip_paint{k:nat}{s:nat} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    text: &Buf >> _,
    st: int(s),
    max_w: UiLen,
    seg: &Buf >> _,
    x: DrawPlace,
    y: PenPos,
    col: uint
): void = let
    val n = buf_len(text)
in
    if left = 0 then
        ()
    else if st >= n then
        ()
    else let
        val en = name_tip_line_end(f, r, text, st, n, max_w, seg)
        val () = draw_buf_range(f, r, text, st, en, x, y, col, seg)
    in
        name_tip_paint(left - 1, f, r, text, en, max_w, seg, x, pen_of(y + font_line_h(f)), col)
    end
end
