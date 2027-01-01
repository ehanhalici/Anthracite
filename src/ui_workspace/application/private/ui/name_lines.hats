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

(* Where the line text[st, ..) ends, of which the characters before cut fit. *)
fun name_tip_cut{s,c:nat | s < c; c <= SZ_MAX}(
    text: !Buf,
    st: int(s),
    cut: int(c)
): [e:int | s < e; e <= c] int(e) = let
    val half = arith_add(st, arith_ndiv(arith_sub(cut, st), 2))
    val after = name_tip_break(text, half, cut)
in
    if after > half then after else cut
end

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
    end else
        name_tip_cut(text, st, arith_add(st, fit))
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

(* ---- The same from one measure of the whole name ----

   The places of all its characters at once: for the names of a list, of which many are new on the screen at a time. *)

(* The last character border of text[e, n] up to which the places stay within most; last is the one before e. *)
fun name_fit_from
    {n,c,d:nat | n + 1 <= c; 4 * n + 4 <= d; n <= SZ_MAX}
    {l,e:nat | l < e; e <= n + 1}
    .<n+1-e>.
(
    flags: !BufN(c),
    places: !BufN(d),
    e: int(e),
    n: int(n),
    most: llint,
    last: int(l)
): [r:int | l <= r; r <= n] int(r) =
    if e > n then
        last
    else if bufn_get(flags, e) = 0 then
        name_fit_from(flags, places, arith_add(e, 1), n, most, last)
    else if g0int2int_int_llint(bufn_get32(places, e)) > most then
        last
    else
        name_fit_from(flags, places, arith_add(e, 1), n, most, e)

(* The end of the line starting at st. *)
fun name_line_end{n,s:nat | s < n; n <= SZ_MAX}(
    cuts: !WrapTablesOf(n),
    text: !Buf,
    st: int(s),
    n: int(n),
    max_w: PxPos
): [e:int | s < e; e <= n] int(e) = let
    val+ WrapTables(flags, places) = cuts
    (* the places are in 64ths of a pixel *)
    val most = g0int2int_int_llint(bufn_get32(places, st)) + 64LL * g0int2int_int_llint(max_w)
    val fit = name_fit_from(flags, places, arith_add(st, 1), n, most, st)
in
    if fit >= n then
        n
    else if fit <= st then let
        val step = utf8_advance(text, n, st)
    in
        step.next
    end else if name_tip_after(text, fit, arith_add(fit, 1), 32) > fit then
        (* the space after a full line stays at its end: it would start the next one *)
        arith_add(fit, 1)
    else let
        (* a word goes whole to the next line, unless it is longer than one *)
        val after = name_tip_break(text, st, fit)
    in
        if after > st then after else fit
    end
end

fun name_lines_count{k,l:nat | k + l <= SZ_MAX}{n,s:nat | s <= n; n <= SZ_MAX} .<k>. (
    left: int(k),
    cuts: !WrapTablesOf(n),
    text: !Buf,
    st: int(s),
    n: int(n),
    max_w: PxPos,
    lines: int(l)
): [r:nat | r <= l + k] int(r) =
    if left = 0 then
        lines
    else if st >= n then
        lines
    else let
        val en = name_line_end(cuts, text, st, n, max_w)
    in
        name_lines_count(left - 1, cuts, text, en, n, max_w, arith_add(lines, 1))
    end

fun name_lines_draw{k:nat}{n,s:nat | s <= n; n <= SZ_MAX} .<k>. (
    left: int(k),
    cuts: !WrapTablesOf(n),
    f: !Font,
    r: !Rend,
    text: !Buf,
    st: int(s),
    n: int(n),
    max_w: PxPos,
    seg: &Buf >> _,
    x: DrawPlace,
    y: PenPos,
    col: uint
): void =
    if left = 0 then
        ()
    else if st >= n then
        ()
    else let
        val en = name_line_end(cuts, text, st, n, max_w)
        val () = draw_buf_range(f, r, text, st, en, x, y, col, seg)
        val below = pen_of(y + font_line_h(f))
    in
        name_lines_draw(left - 1, cuts, f, r, text, en, n, max_w, seg, x, below, col)
    end

fun name_cuts_free{n:nat}(cuts: WrapTablesOf(n)): void = let
    val+ ~WrapTables(flags, places) = cuts
    val () = bufn_free(flags)
in
    bufn_free(places)
end

(* The lines of a name, at least one and at most most. *)
fun name_lines{m:pos | m <= SZ_MAX}(
    most: int(m),
    f: !Font,
    text: !Buf,
    max_w: PxPos
): [r:pos | r <= m] int(r) = let
    val n = buf_len(text)
in
    case+ font_text_wrap_metrics(f, text, n) of
    | ~WrapMetricsRefused() => 1
    | ~WrapMetricsReady(n, cuts) => let
            val lines = (
                if n <= SZ_MAX_VALUE then
                    name_lines_count(most, cuts, text, 0, n, max_w, 0)
                else
                    1
            ): [r:nat | r <= m] int(r)
            val () = name_cuts_free(cuts)
        in
            max(1, lines)
        end
end

fun name_lines_paint(
    most: Nat,
    f: !Font,
    r: !Rend,
    text: !Buf,
    max_w: PxPos,
    x: DrawPlace,
    y: PenPos,
    col: uint
): void = let
    val n = buf_len(text)
in
    case+ font_text_wrap_metrics(f, text, n) of
    | ~WrapMetricsRefused() => ()
    | ~WrapMetricsReady(n, cuts) => let
            var seg: Buf = buf_make(128)
            val () =
                if n <= SZ_MAX_VALUE then
                    name_lines_draw(most, cuts, f, r, text, 0, n, max_w, seg, x, y, col)
                else
                    ()
            val () = buf_free(seg)
        in
            name_cuts_free(cuts)
        end
end
