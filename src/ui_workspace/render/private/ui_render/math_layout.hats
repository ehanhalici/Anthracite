staload "data_font/text/font_text_draw.sats"

(* TeX benzeri matematik yerleşimi: kaynak baytlarından doğrudan ölçer ve çizer.
   Tek geçişli ölçüm/çizim: Toggle `paint` kapalıysa yalnızca kutu ölçülerini verir.
   Kutu: w genişlik, a taban çizgisinin üstü, d altı. y ekseni aşağı büyür. *)

macdef MATH_BACKSLASH = 92
macdef MATH_CARET = 94
macdef MATH_UNDERSCORE = 95
macdef MATH_LBRACKET = 91
macdef MATH_RBRACKET = 93
macdef MATH_DOT = 46
macdef MATH_MAX_LEVEL = 6
macdef MATH_ATOM_BUFFER_BYTES = 64
macdef MATH_RAW_BUFFER_BYTES = 256
macdef MATH_NAME_BUFFER_BYTES = 32
macdef MATH_BLOCK_VERTICAL_PADDING_PIXELS = 10

typedef MBox = @{
    w = int,
    a = int,
    d = int
}

typedef MItem = @{
    e = int,
    w = int,
    a = int,
    d = int,
    k = int
}

(* The nesting level is a static index: lvl is int(l), so the recursive group below
   has the lexicographic metric .<7 - l, rank, b - p>. (no fuel). *)
typedef MCtx(l:int) = @{
    sn = int,
    sd = int,
    x = int,
    y = int,
    lh = int,
    asc = int,
    disp = int,
    lvl = int(l)
}

typedef MScr = @{
    us = int,
    ue = int,
    ds = int,
    de = int,
    nx = int
}

typedef MPlace = @{
    bx = int,
    ux = int,
    uy = int,
    vx = int,
    vy = int,
    w = int,
    a = int,
    d = int
}

fun mbox_make(w: int, a: int, d: int): MBox = @{w = w, a = a, d = d}

fun mitem_of(e: int, bx: MBox, k: int): MItem = @{e = e, w = bx.w, a = bx.a, d = bx.d, k = k}

fun mitem_zero(e: int): MItem = @{e = e, w = 0, a = 0, d = 0, k = 0}

fun mpx{l:int}(c: MCtx(l), v: int): int = idiv(imul(v, c.sn), c.sd)

fun mctx_at{l:int}(c: MCtx(l), x: int, y: int): MCtx(l) =
    @{sn = c.sn, sd = c.sd, x = x, y = y, lh = c.lh, asc = c.asc, disp = c.disp, lvl = c.lvl}

(* Scaled copy at the same nesting level (an n-ary operator's limits size). *)
fun mctx_scale{l:int}(c: MCtx(l), sn: int, sd: int, x: int, y: int): MCtx(l) = let
    val n = imul(c.sn, sn)
    val m = imul(c.sd, sd)
    val small = ilt(imul(n, 2), m)
in
    @{
        sn = (if small then 1 else n),
        sd = (if small then 2 else m),
        x = x,
        y = y,
        lh = c.lh,
        asc = c.asc,
        disp = c.disp,
        lvl = c.lvl
    }
end

(* A nested row: one level deeper. *)
fun mctx_sub{l:nat | l <= 6}(c: MCtx(l), sn: int, sd: int, x: int, y: int): MCtx(l + 1) = let
    val s = mctx_scale(c, sn, sd, x, y)
in
    @{sn = s.sn, sd = s.sd, x = x, y = y, lh = c.lh, asc = c.asc, disp = c.disp, lvl = c.lvl + 1}
end

(* ---- Atomlar ---- *)

fun matom_buf{l:int}(f: !Font, r: !Rend, txt: !Buf, n: int, c: MCtx(l), paint: Toggle): MBox = let
    val w = idiv(imul(font_width_buf(f, r, txt, n), c.sn), c.sd)
    val a = mpx(c, c.asc)
    val dd = mpx(c, isub(c.lh, c.asc))
    val () =
        if is_on(paint) then (* the drawn width is not needed here *)
            seen_int(font_draw_scaled_buf(f, r, c.x, isub(c.y, a), txt, n, col_math(), c.sn, c.sd))
        else
            ()
in
    mbox_make(w, a, dd)
end

fun matom_str{l:int}(f: !Font, r: !Rend, s: string, c: MCtx(l), paint: Toggle): MBox = let
    var tb: Buf = buf_make(MATH_ATOM_BUFFER_BYTES)
    val () = buffer_append_string(tb, s)
    val n = buf_len(tb)
    val box = matom_buf(f, r, tb, n, c, paint)
    val () = buf_free(tb)
in
    box
end

fun math_is_binary_op(b: int): bool =
    ieq(b, 43) orelse ieq(b, 45) orelse ieq(b, 61) orelse ieq(b, 60) orelse ieq(b, 62)

fun matom_doc{nD1,tD1:nat}{l:int}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int,
    e: int,
    c: MCtx(l),
    paint: Toggle
): MBox = let
    var tb: Buf = buf_make(MATH_ATOM_BUFFER_BYTES)
    val n = doc_slice_buf(d, p, e, tb, 31)
    val fitted = buf_set_len_checked(tb, n)
    val res =
        if not(fitted) then let
            val () = println!("event=buf_length status=failed reason=length_outside_capacity")
        in
            mbox_make(0, 0, 0)
        end else let
            val pad =
                if ieq(isub(e, p), 1)
                    andalso (
                        case+ text_ix(doc_text_len(d), p) of
                          @{found = true, at = q} => math_is_binary_op(doc_byte_at(d, q))
                        | @{found = false, at = _} => false
                    )
                then
                    mpx(c, imax(2, idiv(c.lh, 6)))
                else
                    0
            val box = matom_buf(f, r, tb, n, mctx_at(c, iadd(c.x, pad), c.y), paint)
        in
            mbox_make(iadd(box.w, imul(pad, 2)), box.a, box.d)
        end
    val () = buf_free(tb)
in
    res
end

fun mraw_doc{nD1,tD1:nat}{l:int}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: int,
    b: int,
    c: MCtx(l),
    paint: Toggle
): MBox = let
    var tb: Buf = buf_make(MATH_RAW_BUFFER_BYTES)
    val n = doc_slice_buf(d, a, b, tb, 255)
    val fitted = buf_set_len_checked(tb, n)
    val res =
        if not(fitted) then let
            val () = println!("event=buf_length status=failed reason=length_outside_capacity")
        in
            mbox_make(0, 0, 0)
        end else
            matom_buf(f, r, tb, n, c, paint)
    val () = buf_free(tb)
in
    res
end

(* ---- Kaynak tarama yardımcıları ---- *)

(* The end of the token at p < b: a command name, one codepoint after a backslash, or one
   codepoint. *)
fun mtoken_end{nD1,tD1:nat}{p:nat}{b:int | p < b; b <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b)
): int =
    if doc_byte_at(d, p) = MATH_BACKSLASH then let
        prval () = doc_bounds(d)
        val ce = scan_alpha_end_m(d, p + 1, b)
    in
        if ce > p + 1 then
            ce
        else
            imin(b, doc_advance_cps(d, p + 1, b, 1))
    end else
        doc_advance_cps(d, p, b, 1)

(* (içerik başı, içerik sonu, sonraki konum) of the operand in [p, b) of the text. *)
fun moperand_in{nD1,tD1:nat}{p:nat}{b:int | p <= b; b <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b)
): @(int, int, int) = let
    prval () = doc_bounds(d)
    val q = math_skip_sp_m(d, p, b)
in
    if q >= b then
        @(q, q, q)
    else if doc_byte_at(d, q) = CHAR_LBRACE then let
        val close = find_brace_close_m(d, q + 1, b, 1)
    in
        @(q + 1, close, brace_after(b, close))
    end else let
        val e = mtoken_end(d, q, b)
    in
        @(q, e, e)
    end
end

(* The span is the renderer's one parse (span_in); a span that is not one has no operand: it
   ends where it starts. *)
fun moperand{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, b: int): @(int, int, int) = let
    val span = span_in(doc_text_len(d), p, b)
in
    if span.start >= 0 then
        moperand_in(d, span.start, span.finish)
    else
        @(p, p, p)
end

(* "\over" at p: the letters after the backslash end at p + 5, so p + 4 < b. *)
fun math_is_over_at{nD1,tD1:nat}{p:nat}{b:int | p < b; b <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b)
): bool = let
    prval () = doc_bounds(d)
in
    if doc_byte_at(d, p) = MATH_BACKSLASH then (
        if scan_alpha_end_m(d, p + 1, b) = p + 5 then
            doc_byte_at(d, p + 1) = 111
                andalso doc_byte_at(d, p + 2) = 118
                andalso doc_byte_at(d, p + 3) = 101
                andalso doc_byte_at(d, p + 4) = 114
        else
            false
    ) else
        false
end

(* depth is the brace balance of the bytes before p (from 0), so |depth| <= p. *)
fun find_over_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}{k:int | ~p <= k; k <= p} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(e),
    depth: int(k)
): [r:int | ~1 <= r; r < e] int(r) =
    if p < b then let
        prval () = doc_bounds(d)
        val ch = doc_byte_at(d, p)
    in
        if ieq(ch, CHAR_LBRACE) then
            find_over_m(d, p + 1, b, depth + 1)
        else if ieq(ch, 125) then
            find_over_m(d, p + 1, b, depth - 1)
        else if depth = 0 andalso math_is_over_at(d, p, b) then
            p
        else
            find_over_m(d, p + 1, b, depth)
    end else
        ~1

fun find_over{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    a: int,
    b: int
): [r:int | ~1 <= r; r < tD1] int(r) = let
    val span = span_in(doc_text_len(d), a, b)
in
    if span.start >= 0 then
        find_over_m(d, span.start, span.finish, 0)
    else
        ~1
end

(* ---- Çizgiler ---- *)

fun mline_rows{n:nat} .<n>. (
    left: int(n),
    r: !Rend,
    x0: int,
    y0: int,
    dx: int,
    dy: int,
    i: int,
    th: int,
    col: uint
): void =
    if left = 0 then
        ()
    else let
        val xx = iadd(x0, idiv(imul(dx, i), imax(1, dy)))
        val () = rend_rect(r, xx, iadd(y0, i), th, 1, col)
    in
        mline_rows(left - 1, r, x0, y0, dx, dy, iadd(i, 1), th, col)
    end

fun mstroke(r: !Rend, x0: int, y0: int, x1: int, y1: int, th: int): void = let
    val up = ilt(y1, y0)
    val ya = if up then y1 else y0
    val xa = if up then x1 else x0
    val yb = if up then y0 else y1
    val xb = if up then x0 else x1
    val dy = imax(1, isub(yb, ya))
    val rows = airlock_int(dy)
in
    if rows >= 0 then
        mline_rows(rows, r, xa, ya, isub(xb, xa), dy, 0, th, col_math())
    else
        println!("event=math_stroke status=rejected reason=negative_rows rows=", dy)
end

fun find_bracket_close_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(e)
): [r:int | p <= r; r <= e] int(r) = let
    prval () = doc_bounds(d)
in
    if p < b then (
        if ieq(doc_byte_at(d, p), MATH_RBRACKET) then
            p
        else
            find_bracket_close_m(d, p + 1, b)
    ) else
        b
end

(* After \sqrt at p: an optional [index] is skipped (to just past its bracket, or past b when
   it is not closed); without one the operand starts at p. *)
fun sqrt_index_end{nD1,tD1:nat}{p:nat}{b:int | p <= b; b <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b)
): int = let
    prval () = doc_bounds(d)
    val q = math_skip_sp_m(d, p, b)
in
    if q < b then (
        if doc_byte_at(d, q) = MATH_LBRACKET then
            find_bracket_close_m(d, q, b) + 1
        else
            p
    ) else
        p
end

(* ---- Üst/alt simge tarama ve yerleştirme ---- *)

fun mscr_empty(q: int): MScr = @{us = (~1), ue = (~1), ds = (~1), de = (~1), nx = q}

fun mscr_take{nD1,tD1:nat}(d: !DocOf(nD1, tD1), b: int, sc: MScr): MScr = let
    val q = math_skip_sp(d, sc.nx, b)
in
    if ige(q, b) then
        sc
    else
        case+ text_ix(doc_text_len(d), q) of
        | @{found = false, at = _} => sc
        | @{found = true, at = qq} => let
                val ch = doc_byte_at(d, qq)
                prval () = doc_bounds(d)
            in
                if ieq(ch, MATH_CARET) andalso ilt(sc.us, 0) then let
                    val @(s, e, nx) = moperand(d, qq + 1, b)
                in
                    @{us = s, ue = e, ds = sc.ds, de = sc.de, nx = nx}
                end else if ieq(ch, MATH_UNDERSCORE) andalso ilt(sc.ds, 0) then let
                    val @(s, e, nx) = moperand(d, qq + 1, b)
                in
                    @{us = sc.us, ue = sc.ue, ds = s, de = e, nx = nx}
                end else
                    sc
            end
end

fun mscr_scan{nD1,tD1:nat}(d: !DocOf(nD1, tD1), b: int, q: int): MScr =
    mscr_take(d, b, mscr_take(d, b, mscr_empty(q)))

fun mscr_place{l:int}(c: MCtx(l), bi: MItem, sc: MScr, sup: MBox, sub: MBox): MPlace = let
    val lh = mpx(c, c.lh)
    val gap = iadd(idiv(lh, 10), 1)
    val has_u = ige(sc.us, 0)
    val has_v = ige(sc.ds, 0)
in
    if ieq(bi.k, 1) andalso ieq(c.disp, 1) then let
        val w = imax(bi.w, imax(sup.w, sub.w))
        val uy = isub(isub(c.y, bi.a), iadd(gap, sup.d))
        val vy = iadd(iadd(c.y, bi.d), iadd(gap, sub.a))
        val a =
            if has_u then
                iadd(iadd(bi.a, gap), iadd(sup.a, sup.d))
            else
                bi.a
        val dd =
            if has_v then
                iadd(iadd(bi.d, gap), iadd(sub.a, sub.d))
            else
                bi.d
    in
        @{
            bx = iadd(c.x, idiv(isub(w, bi.w), 2)),
            ux = iadd(c.x, idiv(isub(w, sup.w), 2)),
            uy = uy,
            vx = iadd(c.x, idiv(isub(w, sub.w), 2)),
            vy = vy,
            w = w,
            a = a,
            d = dd
        }
    end else let
        val rise = imax(idiv(imul(lh, 2), 5), isub(bi.a, idiv(imul(lh, 3), 10)))
        val drop = imax(idiv(lh, 4), bi.d)
        val sx = iadd(c.x, bi.w)
        val a =
            if has_u then
                imax(bi.a, iadd(rise, sup.a))
            else
                bi.a
        val dd =
            if has_v then
                imax(bi.d, iadd(drop, sub.d))
            else
                bi.d
    in
        @{
            bx = c.x,
            ux = sx,
            uy = isub(c.y, rise),
            vx = sx,
            vy = iadd(c.y, drop),
            w = iadd(iadd(bi.w, imax(sup.w, sub.w)), 1),
            a = a,
            d = dd
        }
    end
end

(* ---- Eşzamanlı özyinelemeli yerleşim ---- *)

fun mcmd_code(cb: !Buf): int = let
    val s = buffer_c_string(cb)
in
    if ieq(c_strcmp(s, "frac"), 0)
        orelse ieq(c_strcmp(s, "dfrac"), 0)
        orelse ieq(c_strcmp(s, "tfrac"), 0)
    then
        1
    else if ieq(c_strcmp(s, "sqrt"), 0) then
        2
    else if ieq(c_strcmp(s, "bar"), 0) orelse ieq(c_strcmp(s, "overline"), 0) then
        3
    else if ieq(c_strcmp(s, "hat"), 0) then
        4
    else if ieq(c_strcmp(s, "vec"), 0) then
        5
    else if ieq(c_strcmp(s, "tilde"), 0) then
        6
    else if ieq(c_strcmp(s, "left"), 0) orelse ieq(c_strcmp(s, "right"), 0) then
        7
    else if ieq(c_strcmp(s, "text"), 0)
        orelse ieq(c_strcmp(s, "mathrm"), 0)
        orelse ieq(c_strcmp(s, "mathbf"), 0)
        orelse ieq(c_strcmp(s, "mathit"), 0)
        orelse ieq(c_strcmp(s, "operatorname"), 0)
        orelse ieq(c_strcmp(s, "mathbb"), 0)
        orelse ieq(c_strcmp(s, "mathcal"), 0)
    then
        8
    else if ieq(c_strcmp(s, "sum"), 0)
        orelse ieq(c_strcmp(s, "prod"), 0)
        orelse ieq(c_strcmp(s, "lim"), 0)
    then
        9
    else if ieq(c_strcmp(s, "int"), 0) orelse ieq(c_strcmp(s, "oint"), 0) then
        10
    else if ieq(c_strcmp(s, "over"), 0) then
        11
    else
        0
end

(* Gömülü mono yazı tiplerinde büyük Yunan Sigma/Pi yok; n-ary karşılıklarına düşülür. *)
fun math_font_safe(sym: string): string =
    if ieq(c_strcmp(sym, "Σ"), 0) then
        "∑"
    else if ieq(c_strcmp(sym, "Π"), 0) then
        "∏"
    else
        sym

(* The symbol after the backslash at p (p < tD1, so p + 1 <= tD1). *)
fun msymbol{nD1,tD1:nat}{l:int}{p:nat | p < tD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int,
    c: MCtx(l),
    paint: Toggle
): MItem = let
    prval () = doc_bounds(d)
    val ns = p + 1
in
    if ige(ns, b) then
        mitem_zero(b)
    else
        case+ text_ix(doc_text_len(d), ns) of
        | @{found = false, at = _} => mitem_zero(b)
        | @{found = true, at = pp} => let
                val ch = doc_byte_at(d, pp)
                val e = imin(b, doc_advance_cps(d, ns, b, 1))
            in
                if ieq(ch, 44) then
                    mitem_of(e, mbox_make(mpx(c, idiv(c.lh, 6)), 0, 0), 0)
                else if ieq(ch, 59) orelse ieq(ch, 58) then
                    mitem_of(e, mbox_make(mpx(c, idiv(c.lh, 4)), 0, 0), 0)
                else if ieq(ch, 32) then
                    mitem_of(e, mbox_make(mpx(c, idiv(c.lh, 3)), 0, 0), 0)
                else if ieq(ch, 33) orelse ieq(ch, MATH_BACKSLASH) then
                    mitem_zero(e)
                else
                    mitem_of(e, matom_doc(f, r, d, ns, e, c, paint), 0)
            end
end

fun mrule(r: !Rend, x: int, y: int, w: int, h: int): void =
    if igt(w, 0) then
        rend_rect(r, x, y, w, h, col_math())
    else
        ()

(* Non-recursive tail of a named command: n-ary operators, symbols and plain names. *)
fun mnamed_flat{nD1,tD1:nat}{l:int}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    code: int,
    sym: string,
    name: string,
    ce: int,
    c: MCtx(l),
    paint: Toggle
): MItem =
    if ieq(code, 11) then
        mitem_zero(ce)
    else if ige(code, 9) then let
        val cs =
            if ieq(c.disp, 1) then
                mctx_scale(c, 5, 4, c.x, c.y)
            else
                c
        val bx =
            if ieq(code, 9) andalso ieq(c_strcmp(name, "lim"), 0) then
                matom_str(f, r, name, c, paint)
            else
                matom_str(f, r, sym, cs, paint)
    in
        mitem_of(ce, bx, (if ieq(code, 9) then 1 else 2))
    end else if igt(c_strlen(sym), 0) then
        mitem_of(ce, matom_str(f, r, math_font_safe(sym), c, paint), 0)
    else
        mitem_of(ce, matom_str(f, r, name, c, paint), 0)

(* One codepoint of source as an atom item. *)
fun matom_item{nD1,tD1:nat}{l:int}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int,
    b: int,
    c: MCtx(l),
    paint: Toggle
): MItem = let
    val e = imin(b, doc_advance_cps(d, p, b, 1))
in
    mitem_of(e, matom_doc(f, r, d, p, e, c, paint), 0)
end

(* The delimiter after \left / \right is a symbol: a named delimiter looks its
   symbol up and never re-enters the structural commands (frac, sqrt, left, ...). *)
fun mdelim_named{nD1,tD1:nat}{l:int}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ns: int,
    ce: int,
    c: MCtx(l),
    paint: Toggle
): MItem = let
    var cb: Buf = buf_make(MATH_NAME_BUFFER_BYTES)
    val clen = doc_slice_buf(d, ns, ce, cb, 31)
    val fitted = buf_set_len_checked(cb, clen)
    val res =
        if not(fitted) then let
            val () = println!("event=buf_length status=failed reason=length_outside_capacity")
        in
            mitem_zero(ce)
        end else let
            val code = mcmd_code(cb)
            val name = buffer_c_string(cb)
            val sym = math_cmd_lookup(name)
        in
            if ige(code, 1) andalso ile(code, 8) then
                mitem_zero(ce)
            else
                mnamed_flat(f, r, d, code, sym, name, ce, c, paint)
        end
    val () = buf_free(cb)
in
    res
end

fun mdelim_command{nD1,tD1:nat}{l:int}{p:nat | p < tD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int,
    c: MCtx(l),
    paint: Toggle
): MItem = let
    prval () = doc_bounds(d)
    val ns = p + 1
    val ce = scan_alpha_end(d, ns, b)
in
    if igt(ce, ns) then
        mdelim_named(f, r, d, ns, ce, c, paint)
    else
        msymbol(f, r, d, p, b, c, paint)
end

(* Recursive descent over TeX groups. Metric .<7 - l, rank, b - p>.: every
   nested row is laid out at level l + 1 (mctx_sub) and level 7 is raw text, so
   the first component falls on each descent; inside one level the rank falls
   along the call chain (mrow > mseq > mitem > mbase > mcmd > mnamed > ...) and
   mseq, the only same-rank recursion, consumes at least one byte of [p, b). *)
fun mrow{nD1,tD1:nat}{l:nat | l <= 7} .<7-l,40,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a0: int,
    b0: int,
    c: MCtx(l),
    paint: Toggle
): MBox =
    if c.lvl > 6 then
        mraw_doc(f, r, d, a0, b0, c, paint)
    else let
        prval () = doc_bounds(d)
        val ov = find_over(d, a0, b0)
        val span = span_in(doc_text_len(d), a0, b0)
    in
        if ov >= 0 then
            mfrac(f, r, d, a0, ov, ov + 5, b0, c, paint)
        else if span.start >= 0 then
            mseq(f, r, d, span.start, span.finish, c, paint, 0, 0, 0)
        else
            mbox_make(0, 0, 0)
    end

and mseq{nD1,tD1:nat}{l:nat | l <= 6}{p:nat}{b:int | p <= b; b <= tD1} .<7-l,36,b-p>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b),
    c: MCtx(l),
    paint: Toggle,
    w: int,
    a: int,
    dd: int
): MBox = let
    prval () = doc_bounds(d)
    val q = math_skip_sp_m(d, p, b)
in
    if q >= b then
        mbox_make(w, a, dd)
    else let
        val it = mitem(f, r, d, q, b, mctx_at(c, iadd(c.x, w), c.y), paint)
        val ne = cursor_next(q, b, it.e)
    in
        mseq(f, r, d, ne, b, c, paint, iadd(w, it.w), imax(a, it.a), imax(dd, it.d))
    end
end

and mfrac{nD1,tD1:nat}{l:nat | l <= 6} .<7-l,20,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ns: int,
    ne: int,
    ds: int,
    de: int,
    c: MCtx(l),
    paint: Toggle
): MBox = let
    val cn =
        if ieq(c.disp, 1) then
            mctx_sub(c, 1, 1, 0, 0)
        else
            mctx_sub(c, 7, 10, 0, 0)
    val nb = mrow(f, r, d, ns, ne, cn, Off)
    val db = mrow(f, r, d, ds, de, cn, Off)
    val t = imax(1, idiv(mpx(c, c.lh), 14))
    val gap = iadd(mpx(c, idiv(c.lh, 10)), 1)
    val axis = mpx(c, idiv(imul(c.lh, 3), 10))
    val fw = iadd(imax(nb.w, db.w), imul(mpx(c, 3), 2))
    val rule_y = isub(c.y, iadd(axis, idiv(t, 2)))
    val ny = isub(isub(rule_y, gap), nb.d)
    val dy = iadd(iadd(iadd(rule_y, t), gap), db.a)
    val () =
        if is_on(paint) then let
            val () = mrule(r, c.x, rule_y, fw, t)
            val _n = mrow(f, r, d, ns, ne, mctx_at(cn, iadd(c.x, idiv(isub(fw, nb.w), 2)), ny), On)
            val _d = mrow(f, r, d, ds, de, mctx_at(cn, iadd(c.x, idiv(isub(fw, db.w), 2)), dy), On)
        in
        end else
            ()
    val up = isub(c.y, ny)
    val dn = isub(iadd(dy, db.d), c.y)
in
    (* clamp: a denominator that ends above the fraction baseline (an empty one) has no depth below it *)
    mbox_make(fw, iadd(up, nb.a), imax(0, dn))
end

and msqrt{nD1,tD1:nat}{l:nat | l <= 6} .<7-l,20,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    s: int,
    e: int,
    c: MCtx(l),
    paint: Toggle
): MBox = let
    val cb = mctx_sub(c, 1, 1, 0, 0)
    val body = mrow(f, r, d, s, e, cb, Off)
    val t = imax(1, idiv(mpx(c, c.lh), 14))
    val gap = iadd(t, mpx(c, 2))
    val h = iadd(iadd(body.a, body.d), iadd(gap, t))
    val rw = imax(mpx(c, idiv(c.lh, 2)), idiv(h, 3))
    val ytop = isub(c.y, iadd(iadd(body.a, gap), t))
    val ybot = iadd(c.y, body.d)
    val ymid = iadd(ytop, idiv(imul(isub(ybot, ytop), 55), 100))
    val xk = iadd(c.x, idiv(imul(rw, 3), 10))
    val () =
        if is_on(paint) then let
            val () = mstroke(r, c.x, ymid, xk, ybot, t)
            val () = mstroke(r, xk, ybot, iadd(c.x, rw), ytop, iadd(t, 1))
            val () = mrule(r, iadd(c.x, rw), ytop, iadd(body.w, 2), t)
            val _b = mrow(f, r, d, s, e, mctx_at(cb, iadd(iadd(c.x, rw), 1), c.y), On)
        in
        end else
            ()
in
    mbox_make(iadd(iadd(rw, body.w), 2), iadd(iadd(body.a, gap), t), body.d)
end

and maccent{nD1,tD1:nat}{l:nat | l <= 6} .<7-l,20,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    code: int,
    s: int,
    e: int,
    c: MCtx(l),
    paint: Toggle
): MBox = let
    val cb = mctx_sub(c, 1, 1, c.x, c.y)
    val body = mrow(f, r, d, s, e, cb, paint)
    val t = imax(1, idiv(mpx(c, c.lh), 14))
    val ytop = isub(c.y, iadd(body.a, mpx(c, 2)))
    val () =
        if is_on(paint) then (
            if ieq(code, 3) then
                mrule(r, c.x, ytop, body.w, t)
            else let
                val s_acc =
                    if ieq(code, 4) then
                        "^"
                    else if ieq(code, 5) then
                        "→"
                    else
                        "~"
                val ca = mctx_sub(
                    c,
                    7,
                    10,
                    c.x,
                    iadd(isub(c.y, body.a), mpx(c, idiv(imul(c.asc, 6), 10)))
                )
                val aw = matom_str(f, r, s_acc, ca, Off)
                val _a = matom_str(
                    f,
                    r,
                    s_acc,
                    mctx_at(ca, iadd(c.x, idiv(isub(body.w, aw.w), 2)), ca.y),
                    On
                )
            in
            end
        ) else
            ()
in
    mbox_make(body.w, iadd(body.a, iadd(t, mpx(c, 3))), body.d)
end

and mnamed{nD1,tD1:nat}{l:nat | l <= 6} .<7-l,28,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ns: int,
    ce: int,
    b: int,
    c: MCtx(l),
    paint: Toggle
): MItem = let
    var cb: Buf = buf_make(MATH_NAME_BUFFER_BYTES)
    val clen = doc_slice_buf(d, ns, ce, cb, 31)
    val fitted = buf_set_len_checked(cb, clen)
    val res =
        if not(fitted) then let
            val () = println!("event=buf_length status=failed reason=length_outside_capacity")
        in
            mitem_zero(ce)
        end else let
            val code = mcmd_code(cb)
            val sym = math_cmd_lookup(buffer_c_string(cb))
        in
            mnamed_code(f, r, d, code, sym, buffer_c_string(cb), ce, b, c, paint)
        end
    val () = buf_free(cb)
in
    res
end

and mnamed_code{nD1,tD1:nat}{l:nat | l <= 6} .<7-l,26,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    code: int,
    sym: string,
    name: string,
    ce: int,
    b: int,
    c: MCtx(l),
    paint: Toggle
): MItem =
    if ieq(code, 1) then
        mcmd_frac(f, r, d, ce, b, c, paint)
    else if ieq(code, 2) then
        mcmd_sqrt(f, r, d, ce, b, c, paint)
    else if ige(code, 3) andalso ile(code, 6) then
        mcmd_accent(f, r, d, code, ce, b, c, paint)
    else if ieq(code, 7) then
        mcmd_delim(f, r, d, ce, b, c, paint)
    else if ieq(code, 8) then
        mcmd_group(f, r, d, ce, b, c, paint)
    else
        mnamed_flat(f, r, d, code, sym, name, ce, c, paint)

and mcmd_frac{nD1,tD1:nat}{l:nat | l <= 6} .<7-l,24,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int,
    b: int,
    c: MCtx(l),
    paint: Toggle
): MItem = let
    val @(ns, ne, p1) = moperand(d, p, b)
    val @(ds, de, p2) = moperand(d, p1, b)
in
    mitem_of(p2, mfrac(f, r, d, ns, ne, ds, de, c, paint), 0)
end

and mcmd_sqrt{nD1,tD1:nat}{l:nat | l <= 6} .<7-l,24,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int,
    b: int,
    c: MCtx(l),
    paint: Toggle
): MItem = let
    val span = span_in(doc_text_len(d), p, b)
    val q2 = (
        if span.start >= 0 then
            sqrt_index_end(d, span.start, span.finish)
        else
            p
    ): int
    val @(s, e, nx) = moperand(d, q2, b)
in
    mitem_of(nx, msqrt(f, r, d, s, e, c, paint), 0)
end

and mcmd_accent{nD1,tD1:nat}{l:nat | l <= 6} .<7-l,24,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    code: int,
    p: int,
    b: int,
    c: MCtx(l),
    paint: Toggle
): MItem = let
    val @(s, e, nx) = moperand(d, p, b)
in
    mitem_of(nx, maccent(f, r, d, code, s, e, c, paint), 0)
end

and mcmd_group{nD1,tD1:nat}{l:nat | l <= 6} .<7-l,22,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int,
    b: int,
    c: MCtx(l),
    paint: Toggle
): MItem = let
    val @(s, e, nx) = moperand(d, p, b)
in
    mitem_of(nx, mrow(f, r, d, s, e, mctx_sub(c, 1, 1, c.x, c.y), paint), 0)
end

and mcmd_delim{nD1,tD1:nat}{l:nat | l <= 6} .<7-l,24,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int,
    b: int,
    c: MCtx(l),
    paint: Toggle
): MItem = let
    val q = math_skip_sp(d, p, b)
in
    if ige(q, b) then
        mitem_zero(b)
    else
        case+ text_ix(doc_text_len(d), q) of
        | @{found = false, at = _} => mitem_zero(b)
        | @{found = true, at = qq} => let
                val ch = doc_byte_at(d, qq)
                prval () = doc_bounds(d)
            in
                if ieq(ch, MATH_DOT) then
                    mitem_zero(qq + 1)
                else if ieq(ch, CHAR_LBRACE) then
                    mcmd_group(f, r, d, q, b, c, paint)
                else if ieq(ch, MATH_CARET) orelse ieq(ch, MATH_UNDERSCORE) then
                    mitem_zero(qq + 1)
                else if ieq(ch, MATH_BACKSLASH) then
                    mdelim_command(f, r, d, qq, b, c, paint)
                else
                    matom_item(f, r, d, q, b, c, paint)
            end
end

and mbase{nD1,tD1:nat}{l:nat | l <= 6}{p:nat | p < tD1} .<7-l,32,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int,
    c: MCtx(l),
    paint: Toggle
): MItem = let
    prval () = doc_bounds(d)
    val ch = doc_byte_at(d, p)
in
    if ieq(ch, MATH_BACKSLASH) then
        mcmd(f, r, d, p, b, c, paint)
    else if ieq(ch, CHAR_LBRACE) then
        mcmd_group(f, r, d, p, b, c, paint)
    else if ieq(ch, MATH_CARET) orelse ieq(ch, MATH_UNDERSCORE) then
        mitem_zero(p + 1)
    else
        matom_item(f, r, d, p, b, c, paint)
end

and mcmd{nD1,tD1:nat}{l:nat | l <= 6}{p:nat | p < tD1} .<7-l,30,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int,
    c: MCtx(l),
    paint: Toggle
): MItem = let
    prval () = doc_bounds(d)
    val ns = p + 1
    val ce = scan_alpha_end(d, ns, b)
in
    if igt(ce, ns) then
        mnamed(f, r, d, ns, ce, b, c, paint)
    else
        msymbol(f, r, d, p, b, c, paint)
end

and mitem{nD1,tD1:nat}{l:nat | l <= 6}{p:nat | p < tD1} .<7-l,34,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int,
    c: MCtx(l),
    paint: Toggle
): MItem = let
    val bi = mbase(f, r, d, p, b, c, Off)
    val sc = mscr_scan(d, b, bi.e)
    val has = ige(sc.us, 0) orelse ige(sc.ds, 0)
in
    if has then
        mitem_scripted(f, r, d, p, b, c, paint, bi, sc)
    else if is_on(paint) then
        mbase(f, r, d, p, b, c, On)
    else
        bi
end

and mitem_scripted{nD1,tD1:nat}{l:nat | l <= 6}{p:nat | p < tD1} .<7-l,33,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int,
    c: MCtx(l),
    paint: Toggle,
    bi: MItem,
    sc: MScr
): MItem = let
    val cs = mctx_sub(c, 7, 10, 0, 0)
    val sup =
        if ige(sc.us, 0) then
            mrow(f, r, d, sc.us, sc.ue, cs, Off)
        else
            mbox_make(0, 0, 0)
    val sub =
        if ige(sc.ds, 0) then
            mrow(f, r, d, sc.ds, sc.de, cs, Off)
        else
            mbox_make(0, 0, 0)
    val pl = mscr_place(c, bi, sc, sup, sub)
    val () =
        if is_on(paint) then let
            val _b = mbase(f, r, d, p, b, mctx_at(c, pl.bx, c.y), On)
            val _u =
                if ige(sc.us, 0) then
                    mrow(f, r, d, sc.us, sc.ue, mctx_at(cs, pl.ux, pl.uy), On)
                else
                    mbox_make(0, 0, 0)
            val _v =
                if ige(sc.ds, 0) then
                    mrow(f, r, d, sc.ds, sc.de, mctx_at(cs, pl.vx, pl.vy), On)
                else
                    mbox_make(0, 0, 0)
        in
        end else
            ()
in
    @{e = sc.nx, w = pl.w, a = pl.a, d = pl.d, k = 0}
end

(* ---- Girişler ---- *)

fun mctx_root(f: !Font, disp: int, x: int, y: int): MCtx(0) =
    @{sn = 1, sd = 1, x = x, y = y, lh = font_line_h(f), asc = font_asc(f), disp = disp, lvl = 0}

fun math_layout_measure{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: int,
    en: int,
    disp: int
): MBox = mrow(f, r, d, st, en, mctx_root(f, disp, 0, 0), Off)

fun math_layout_paint{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    st: int,
    en: int,
    disp: int,
    x: int,
    base: int
): void = let
    val _bx = mrow(f, r, d, st, en, mctx_root(f, disp, x, base), On)
in
end

(* The math between the "$$" fences of [a, b) of the text: a fence is dropped when the span
   holds more than it. *)
fun mathb_fenced{nD1,tD1:nat}{a:nat}{b:int | a <= b; b <= tD1}(
    d: !DocOf(nD1, tD1),
    a: int(a),
    b: int(b)
): @(int, int) = let
    prval () = doc_bounds(d)
    val st = (
        if a + 2 < b then (
            if doc_byte_at(d, a) = CHAR_DOLLAR andalso doc_byte_at(d, a + 1) = CHAR_DOLLAR then
                a + 2
            else
                a
        ) else
            a
    ): [s:int | a <= s; s < b || s == a] int(s)
    val en = (
        if b - 2 > st then (
            if doc_byte_at(d, b - 1) = CHAR_DOLLAR andalso doc_byte_at(d, b - 2) = CHAR_DOLLAR then
                b - 2
            else
                b
        ) else
            b
    ): int
in
    @(st, en)
end

(* A node span that is not one of the text (span_in) is taken as it is. *)
fun mathb_slice_bounds{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(k)
): @(int, int) = let
    val a = doc_node_start_at(d, i)
    val b = doc_node_end_at(d, i)
    val span = span_in(doc_text_len(d), a, b)
in
    if span.start >= 0 then
        mathb_fenced(d, span.start, span.finish)
    else
        @(a, b)
end
