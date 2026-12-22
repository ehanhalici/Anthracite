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

(* A box laid out. Each measure is kept in the Px range where the box is made (mbox_make). *)
typedef MBox = @{
    w = PxNat,
    a = Px,
    d = Px
}

(* Where the scripts of an item go in a display formula: beside it, or (limits) above and below. *)
datatype MItemKind =
    | MItemPlain
    | MItemLimits

(* A formula in a line of text, or in a box of its own. *)
datatype MathShow =
    | MathInline
    | MathDisplay

fn is_display(show: MathShow):<> bool =
    case+ show of
    | MathInline() => false
    | MathDisplay() => true

(* An item of the source laid out: the text after it starts at e, in [s, b]. *)
typedef MItem(s:int,b:int) = [e:int | s <= e; e <= b] @{
    e = int(e),
    w = PxNat,
    a = Px,
    d = Px,
    k = MItemKind
}

(* The baseline of a formula in the window, and how far from it a piece of the formula is. *)
stadef MATH_Y_MAX = WINDOW_Y_MAX + PX_SUM_MAX
typedef MathY = [v:int | ~MATH_Y_MAX <= v; v <= MATH_Y_MAX] int(v)
typedef MathDrop = [v:int | ~33 * PX_MAX <= v; v <= 33 * PX_MAX] int(v)

(* A place of the formula: the size of its text (sn / sd of the note's) and the place (x, y) from
   the formula's origin (ox, oy) on screen. The nesting level is a static index: lvl is int(l), so
   the recursive group below has the lexicographic metric .<7 - l, rank, b - p>. (no fuel). *)
typedef MCtxAt(l:int,n:int,m:int,x:int,y:int) = @{
    sn = int(n),
    sd = int(m),
    ox = PenPos,
    oy = MathY,
    x = int(x),
    y = int(y),
    lh = PxNat,
    asc = PxNat,
    show = MathShow,
    lvl = int(l)
}

(* A nested row starts at most MATH_STEP right of, above or below the row that holds it, so a row
   of level l is within l steps of the origin. Inside a row an item is at most a width in, and its
   base at most half a width further. The text of a row is never larger than the note's. *)
stadef MATH_STEP = 3 * PX_MAX
typedef MCtxIn(l:int,s:int) =
    [n,m,x,y:int |
        1 <= n;
        n <= m;
        m <= 10;
        0 <= x;
        x <= MATH_STEP * l + s;
        ~MATH_STEP * l <= y;
        y <= MATH_STEP * l
    ] MCtxAt(l, n, m, x, y)
typedef MCtx(l:int) = MCtxIn(l, 0)
typedef MItemCtx(l:int) = MCtxIn(l, PX_MAX)
typedef MBaseCtx(l:int) = MCtxIn(l, 2 * PX_MAX)

(* Where one piece of text is drawn, at a row's size or at a large operator's. *)
typedef MAtomCtx =
    [l,n,m,x,y:int |
        1 <= n;
        n <= 50;
        1 <= m;
        m <= 40;
        ~32 * PX_MAX <= x;
        x <= 32 * PX_MAX;
        ~32 * PX_MAX <= y;
        y <= 32 * PX_MAX
    ] MCtxAt(l, n, m, x, y)

(* The scripts after an item: the superscript's contents [us, ue) and the subscript's [ds, de),
   each inside [0, b], or a start of ~1 when there is none; the text after them starts at nx. *)
typedef MScr(s:int,b:int) = [us,ue,ds,de,nx:int |
    ~1 <= us;
    us <= ue;
    ue <= b;
    ~1 <= ds;
    ds <= de;
    de <= b;
    s <= nx;
    nx <= b
] @{
    us = int(us),
    ue = int(ue),
    ds = int(ds),
    de = int(de),
    nx = int(nx)
}

(* An operand of the text: its contents [s, e) and the text after it from nx, in order in
   [p, b]. *)
typedef MOperand(p:int,b:int) =
    [s,e,nx:int | p <= s; s <= e; e <= nx; nx <= b] @(int(s), int(e), int(nx))

(* The base (bx) and the scripts (ux, uy), (vx, vy) of an item of level l, and the item's box. *)
typedef MStepX(l:int) = [v:nat | v <= MATH_STEP * (l + 1)] int(v)
typedef MStepY(l:int) = [v:int | ~MATH_STEP * (l + 1) <= v; v <= MATH_STEP * (l + 1)] int(v)

typedef MPlace(l:int) = @{
    bx = [v:nat | v <= MATH_STEP * l + 2 * PX_MAX] int(v),
    ux = MStepX(l),
    uy = MStepY(l),
    vx = MStepX(l),
    vy = MStepY(l),
    box = MBox
}

(* clamp: a formula wider or taller than PX_MAX is cut there (docs/saf_cekirdek.md, section 9) *)
fn math_width(w: intGte(0)):<> PxNat = min(w, PX_MAX_VALUE)

fn math_extent(v: Int):<> Px = max(0 - PX_MAX_VALUE, min(v, PX_MAX_VALUE))

fn mbox_make(w: intGte(0), a: Int, d: Int):<> MBox =
    @{w = math_width(w), a = math_extent(a), d = math_extent(d)}

fn mbox_none():<> MBox = @{w = 0, a = 0, d = 0}

fn mitem_of{e:int}(e: int(e), bx: MBox, k: MItemKind):<> MItem(e, e) =
    @{e = e, w = bx.w, a = bx.a, d = bx.d, k = k}

fn mitem_zero{e:int}(e: int(e)):<> MItem(e, e) = @{e = e, w = 0, a = 0, d = 0, k = MItemPlain()}

(* A share n / m <= 1 of a natural v (x is v * n) is at most v. *)
stadef SHARE_WITHIN(x:int,m:int,v:int) = 0 <= ndiv(x, m) && ndiv(x, m) <= v

prfn share_le{v,n,m:nat | n <= m; m >= 1}{x:int}(pf: MUL(v, n, x)): [SHARE_WITHIN(x,m,v)] void = let
    prval () = mul_nat_nat_nat(pf)
    prval prest = mul_make{v,m - n}()
    prval () = mul_nat_nat_nat(prest)
    prval pone = mul_make{1,m}()
    prval pall = mul_distribute2(mul_distribute(pf, prest), pone)
    prval () = quotient_le{x,m}()
    prval () = quotient_lt{x}{m}(pall)
in
end

(* v pixels of the note's text at the size of the place. *)
fn mpx{l,n,m,x,y:int | 1 <= n; n <= m; m <= 10}{v:nat | v <= PX_MAX}(
    c: MCtxAt(l, n, m, x, y),
    v: int(v)
):<> [r:nat | r <= v] int(r) = let
    val (pf | scaled) = arith_mul_bounded{PX_MAX,10}(v, c.sn)
    prval () = mul_nat_nat_nat(pf)
    prval () = share_le{v,n,m}(pf)
in
    arith_ndiv(scaled, c.sd)
end

fn mctx_at{l,n,m,x0,y0,x,y:int}(
    c: MCtxAt(l, n, m, x0, y0),
    x: int(x),
    y: int(y)
):<> MCtxAt(l, n, m, x, y) =
    @{
        sn = c.sn,
        sd = c.sd,
        ox = c.ox,
        oy = c.oy,
        x = x,
        y = y,
        lh = c.lh,
        asc = c.asc,
        show = c.show,
        lvl = c.lvl
    }

(* A large operator of a display formula: five quarters of the text's size. *)
fn mctx_operator{l:nat | l <= 6}(c: MBaseCtx(l)):<> MAtomCtx =
    @{
        sn = c.sn * 5,
        sd = c.sd * 4,
        ox = c.ox,
        oy = c.oy,
        x = c.x,
        y = c.y,
        lh = c.lh,
        asc = c.asc,
        show = c.show,
        lvl = c.lvl
    }

(* The size of a nested row: its parent's, or a script's: seven tenths of the note's text, and half
   of it for every deeper script. *)
datatype MathSize =
    | MathSizeSame
    | MathSizeScript

typedef MShare = [n,m:int | 1 <= n; n <= m; m <= 10] @{
    num = int(n),
    den = int(m)
}

fn math_share{n,m:int | 1 <= n; n <= m; m <= 10}(
    num: int(n),
    den: int(m),
    size: MathSize
):<> MShare =
    case+ size of
    | MathSizeSame() => @{num = num, den = den}
    | MathSizeScript() =>
        if num = den then
            @{num = 7, den = 10}
        else
            @{num = 1, den = 2}

(* A nested row: one level deeper. *)
fn mctx_sub
    {l:nat | l <= 6}
    {n,m,x0,y0:int | 1 <= n; n <= m; m <= 10}
    {x,y:int |
        0 <= x;
        x <= MATH_STEP * (l + 1);
        ~MATH_STEP * (l + 1) <= y;
        y <= MATH_STEP * (l + 1)
    }
(c: MCtxAt(l, n, m, x0, y0), size: MathSize, x: int(x), y: int(y)):<> MCtx(l + 1) = let
    val share = math_share(c.sn, c.sd, size)
in
    @{
        sn = share.num,
        sd = share.den,
        ox = c.ox,
        oy = c.oy,
        x = x,
        y = y,
        lh = c.lh,
        asc = c.asc,
        show = c.show,
        lvl = c.lvl + 1
    }
end

(* The thickness of a rule or a stroke. *)
typedef MathThick = [t:pos | t <= PX_MAX + 1] int(t)

(* A rectangle of the formula at (x, y) from its origin. *)
fn math_rect{x:int | ~96 * PX_MAX <= x; x <= 96 * PX_MAX}(
    r: !Rend,
    ox: PenPos,
    oy: MathY,
    x: int(x),
    y: MathDrop,
    w: PxSumNat,
    h: MathThick
):<1> void = rend_rect(r, ox + x, oy + y, w, h, col_math())

(* ---- Atomlar ---- *)

fn matom_buf(f: !Font, r: !Rend, txt: !Buf, n: Sz, c: MAtomCtx, paint: Toggle):<1> MBox = let
    val (pf | wide) = arith_mul_bounded{PX_MAX,50}(font_width_buf(f, r, txt, n), c.sn)
    prval () = mul_nat_nat_nat(pf)
    val (_ | above) = arith_mul_bounded{PX_MAX,50}(c.asc, c.sn)
    val (_ | below) = arith_mul_bounded{PX_MAX,50}(c.lh - c.asc, c.sn)
    val box = mbox_make(quotient(wide, c.sd), arith_div(above, c.sd), arith_div(below, c.sd))
    val () =
        if is_on(paint) then (* the drawn width is not needed here *)
            seen_int(font_draw_scaled_buf(
                f,
                r,
                c.ox + c.x,
                c.oy + (c.y - box.a),
                txt,
                n,
                col_math(),
                c.sn,
                c.sd
            ))
        else
            ()
in
    box
end

fn matom_str(f: !Font, r: !Rend, s: string, c: MAtomCtx, paint: Toggle):<1> MBox = let
    var tb: Buf = buf_make(MATH_ATOM_BUFFER_BYTES)
    val () = buffer_append_string(tb, s)
    val n = buf_len(tb)
    val box = matom_buf(f, r, tb, n, c, paint)
    val () = buf_free(tb)
in
    box
end

fn math_is_binary_op(b: DocByte):<1> bool =
    ieq(b, 43) orelse ieq(b, 45) orelse ieq(b, 61) orelse ieq(b, 60) orelse ieq(b, 62)

fn matom_doc{nD1,tD1:nat}{l:nat | l <= 6}{p,e:nat | p < e; e <= tD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MBox = let
    prval () = doc_bounds(d)
    var tb: Buf = buf_make(MATH_ATOM_BUFFER_BYTES)
    val () = doc_slice_head(d, p, e, 31, tb)
    val n = buf_len(tb)
    val pad = (
        if e = p + 1 then (
            if math_is_binary_op(doc_byte_at(d, p)) then
                mpx(c, max(2, c.lh / 6))
            else
                0
        ) else
            0
    ): PxNat
    val box = matom_buf(f, r, tb, n, mctx_at(c, c.x + pad, c.y), paint)
    val () = buf_free(tb)
in
    mbox_make(box.w + pad * 2, box.a, box.d)
end

fn mraw_doc{nD1,tD1:nat}{p:nat}{b:int | p <= b; b <= tD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: int(p),
    b: int(b),
    c: MAtomCtx,
    paint: Toggle
):<1> MBox = let
    var tb: Buf = buf_make(MATH_RAW_BUFFER_BYTES)
    val () = doc_slice_head(d, a, b, 255, tb)
    val n = buf_len(tb)
    val res = matom_buf(f, r, tb, n, c, paint)
    val () = buf_free(tb)
in
    res
end

(* ---- Kaynak tarama yardımcıları ---- *)

(* The end of the token at p < b: a command name, one codepoint after a backslash, or one
   codepoint. *)
fn mtoken_end{nD1,tD1:nat}{p:nat}{b:int | p < b; b <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b)
):<1> [e:int | p < e; e <= b] int(e) =
    if doc_byte_at(d, p) = MATH_BACKSLASH then let
        prval () = doc_bounds(d)
        val ce = scan_alpha_end_m(d, p + 1, b)
    in
        if ce > p + 1 then
            ce
        else if p + 1 < b then
            doc_cp_end(d, p + 1, b)
        else
            b
    end else
        doc_cp_end(d, p, b)

(* The operand of the brace at p: what it holds, and the text after its closing brace. *)
fn moperand_braced{nD1,tD1:nat}{p:nat}{b:int | p < b; b <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b)
):<!ntm> MOperand(p + 1, b) = let
    prval () = doc_bounds(d)
    val close = find_brace_close_m(d, p + 1, b, 1)
    val after = brace_after(b, close)
in
    @(p + 1, close, after)
end

(* (içerik başı, içerik sonu, sonraki konum) of the operand in [p, b) of the text. *)
fn moperand{nD1,tD1:nat}{p:nat}{b:int | p <= b; b <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b)
):<1> MOperand(p, b) = let
    prval () = doc_bounds(d)
    val q = math_skip_sp_m(d, p, b)
in
    if q >= b then
        @(q, q, q)
    else if doc_byte_at(d, q) = CHAR_LBRACE then
        moperand_braced(d, q, b)
    else let
        val e = mtoken_end(d, q, b)
    in
        @(q, e, e)
    end
end

(* "\over" at p: the letters after the backslash end at p + 5, so p + 4 < b. *)
fn math_is_over_at{nD1,tD1:nat}{p:nat}{b:int | p < b; b <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b)
):<1> [o:bool | ~o || p + 5 <= b] bool(o) = let
    prval () = doc_bounds(d)
in
    if doc_byte_at(d, p) <> MATH_BACKSLASH then
        false
    else if scan_alpha_end_m(d, p + 1, b) = p + 5 then (
        if doc_byte_at(d, p + 1) = 111
            andalso doc_byte_at(d, p + 2) = 118
            andalso doc_byte_at(d, p + 3) = 101
            andalso doc_byte_at(d, p + 4) = 114
        then
            true
        else
            false
    ) else
        false
end

(* depth is the brace balance of the bytes before p (from 0), so |depth| <= p. *)
fun find_over{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}{k:int | ~p <= k; k <= p} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(e),
    depth: int(k)
):<1> [r:int | r == ~1 || (p <= r && r + 5 <= e)] int(r) =
    if p < b then let
        prval () = doc_bounds(d)
        val ch = doc_byte_at(d, p)
    in
        if ieq(ch, CHAR_LBRACE) then
            find_over(d, p + 1, b, depth + 1)
        else if ieq(ch, 125) then
            find_over(d, p + 1, b, depth - 1)
        else if depth <> 0 then
            find_over(d, p + 1, b, depth)
        else if math_is_over_at(d, p, b) then
            p
        else
            find_over(d, p + 1, b, depth)
    end else
        ~1

(* ---- Çizgiler ---- *)

(* A stroke's height or run, at most the distance of two places of a formula. *)
stadef MATH_STROKE_MAX = 64 * PX_MAX
typedef MPoint = [v:int | ~32 * PX_MAX <= v; v <= 32 * PX_MAX] int(v)

datatype MSlant =
    | MSlantRight
    | MSlantLeft

(* How far along its run a stroke of the given number of rows is at row i. *)
fn stroke_offset{w,i,n:nat | w <= MATH_STROKE_MAX; i < n; n <= MATH_STROKE_MAX}(
    run: int(w),
    i: int(i),
    rows: int(n)
):<> [o:nat | o <= w] int(o) = let
    prval pf = mul_make{w,i}()
    prval () = arith_mul_nat_bound{MATH_STROKE_MAX,MATH_STROKE_MAX}(pf)
    prval () = share_le{w,i,n}(pf)
in
    int_of_llint(llint_ndiv(llint_mul(llint_of_int(run), llint_of_int(i)), llint_of_int(rows)))
end

(* The rows from n - k on; the last of them is still a place of the formula. *)
fun mline_rows
    {k,n:nat | k <= n; n <= MATH_STROKE_MAX}
    {w:nat | w <= MATH_STROKE_MAX}
    {y:int | ~32 * PX_MAX <= y; y + n <= 33 * PX_MAX}
    .<k>.
(
    left: int(k),
    r: !Rend,
    ox: PenPos,
    oy: MathY,
    x0: MPoint,
    y0: int(y),
    run: int(w),
    slant: MSlant,
    rows: int(n),
    th: MathThick
):<1> void =
    if left = 0 then
        ()
    else let
        val i = rows - left
        val off = stroke_offset(run, i, rows)
        val () =
            case+ slant of
            | MSlantRight() => math_rect(r, ox, oy, x0 + off, y0 + i, th, 1)
            | MSlantLeft() => math_rect(r, ox, oy, x0 - off, y0 + i, th, 1)
    in
        mline_rows(left - 1, r, ox, oy, x0, y0, run, slant, rows, th)
    end

(* A stroke from the upper point (xa, ya) to (xb, yb), one rectangle a row. *)
fn mstroke_down{ya,yb:int | ya <= yb; ~32 * PX_MAX <= ya; yb <= 32 * PX_MAX}(
    r: !Rend,
    ox: PenPos,
    oy: MathY,
    xa: MPoint,
    ya: int(ya),
    xb: MPoint,
    yb: int(yb),
    th: MathThick
):<1> void = let
    val rows = max(1, yb - ya)
in
    if xa <= xb then
        mline_rows(rows, r, ox, oy, xa, ya, xb - xa, MSlantRight(), rows, th)
    else
        mline_rows(rows, r, ox, oy, xa, ya, xa - xb, MSlantLeft(), rows, th)
end

fn mstroke(
    r: !Rend,
    ox: PenPos,
    oy: MathY,
    x0: MPoint,
    y0: MPoint,
    x1: MPoint,
    y1: MPoint,
    th: MathThick
):<1> void =
    if y1 < y0 then
        mstroke_down(r, ox, oy, x1, y1, x0, y0, th)
    else
        mstroke_down(r, ox, oy, x0, y0, x1, y1, th)

fun find_bracket_close_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(e)
):<1> [r:int | p <= r; r <= e] int(r) = let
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

(* After \sqrt at p: an optional [index] is skipped (to just past its bracket, or to b when it is
   not closed); without one the operand starts at p. *)
fn sqrt_index_end{nD1,tD1:nat}{p:nat}{b:int | p <= b; b <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b)
):<1> [q:int | p <= q; q <= b] int(q) = let
    prval () = doc_bounds(d)
    val q = math_skip_sp_m(d, p, b)
in
    if q >= b then
        p
    else if doc_byte_at(d, q) = MATH_LBRACKET then
        brace_after(b, find_bracket_close_m(d, q, b))
    else
        p
end

(* ---- Üst/alt simge tarama ve yerleştirme ---- *)

fn mscr_empty{q:nat}(q: int(q)):<> MScr(q, q) = @{us = ~1, ue = ~1, ds = ~1, de = ~1, nx = q}

fn mscr_take{nD1,tD1:nat}{s,b:nat | b <= tD1}(
    d: !DocOf(nD1, tD1),
    b: int(b),
    sc: MScr(s, b)
):<1> MScr(s, b) = let
    prval () = doc_bounds(d)
    val @{us = us, ue = ue, ds = ds, de = de, nx = nx} = sc
    val q = math_skip_sp_m(d, nx, b)
in
    if q >= b then
        sc
    else let
        val ch = doc_byte_at(d, q)
    in
        if ch = MATH_CARET andalso us < 0 then let
            val @(s, e, after) = moperand(d, q + 1, b)
        in
            @{us = s, ue = e, ds = ds, de = de, nx = after}
        end else if ch = MATH_UNDERSCORE andalso ds < 0 then let
            val @(s, e, after) = moperand(d, q + 1, b)
        in
            @{us = us, ue = ue, ds = s, de = e, nx = after}
        end else
            sc
    end
end

fn mscr_scan{nD1,tD1:nat}{q,b:nat | q <= b; b <= tD1}(
    d: !DocOf(nD1, tD1),
    b: int(b),
    q: int(q)
):<1> MScr(q, b) = mscr_take{nD1,tD1}{q,b}(d, b, mscr_take{nD1,tD1}{q,b}(d, b, mscr_empty(q)))

(* The widest of three boxes: no less than any of them. *)
fn math_widest{a,b,c:nat | a <= PX_MAX; b <= PX_MAX; c <= PX_MAX}(
    a: int(a),
    b: int(b),
    c: int(c)
):<> [w:int | a <= w; b <= w; c <= w; w <= PX_MAX] int(w) = let
    val ab = max(a, b)
in
    if ab >= c then ab else c
end

fn is_limits(kind: MItemKind):<> bool =
    case+ kind of
    | MItemPlain() => false
    | MItemLimits() => true

fn mscr_place{l:nat | l <= 6}{s,b,q:int}(
    c: MItemCtx(l),
    bi: MItem(s, b),
    sc: MScr(q, b),
    sup: MBox,
    sub: MBox
):<1> MPlace(l) = let
    val lh = mpx(c, c.lh)
    val gap = lh / 10 + 1
    val has_u = ige(sc.us, 0)
    val has_v = ige(sc.ds, 0)
in
    if is_limits(bi.k) andalso is_display(c.show) then let
        val @(bw, uw, vw) = @(bi.w, sup.w, sub.w)
        val w = math_widest(bw, uw, vw)
        val a = (
            if has_u then
                bi.a + gap + (sup.a + sup.d)
            else
                bi.a
        ): I32
        val dd = (
            if has_v then
                bi.d + gap + (sub.a + sub.d)
            else
                bi.d
        ): I32
    in
        @{
            bx = c.x + (w - bw) / 2,
            ux = c.x + (w - uw) / 2,
            uy = c.y - bi.a - (gap + sup.d),
            vx = c.x + (w - vw) / 2,
            vy = c.y + bi.d + (gap + sub.a),
            box = mbox_make(w, a, dd)
        }
    end else let
        val rise = max(lh * 2 / 5, bi.a - lh * 3 / 10)
        val drop = max(lh / 4, bi.d)
        val sx = c.x + bi.w
        val a = (if has_u then max(bi.a, rise + sup.a) else bi.a): I32
        val dd = (if has_v then max(bi.d, drop + sub.d) else bi.d): I32
    in
        @{
            bx = c.x,
            ux = sx,
            uy = c.y - rise,
            vx = sx,
            vy = c.y + drop,
            box = mbox_make(bi.w + max(sup.w, sub.w) + 1, a, dd)
        }
    end
end

(* ---- Eşzamanlı özyinelemeli yerleşim ---- *)

(* What a command name asks for. The index says how it is laid out: 0 a symbol of its own, 1 an
   accent over its operand, 2 a layout of its operands. *)
datatype MCmdOf(int) =
    | MCmdSymbol(0)
    | MCmdLimits(0)
    | MCmdIntegral(0)
    | MCmdOver(0)
    | MCmdBar(1)
    | MCmdHat(1)
    | MCmdVec(1)
    | MCmdTilde(1)
    | MCmdFrac(2)
    | MCmdSqrt(2)
    | MCmdDelim(2)
    | MCmdGroup(2)

typedef MCmd = [k:nat | k <= 2] MCmdOf(k)

fn mcmd_class{k:int}(cmd: MCmdOf(k)):<> int(k) =
    case+ cmd of
    | MCmdSymbol() => 0
    | MCmdLimits() => 0
    | MCmdIntegral() => 0
    | MCmdOver() => 0
    | MCmdBar() => 1
    | MCmdHat() => 1
    | MCmdVec() => 1
    | MCmdTilde() => 1
    | MCmdFrac() => 2
    | MCmdSqrt() => 2
    | MCmdDelim() => 2
    | MCmdGroup() => 2

fn mcmd_code(cb: !Buf):<1> MCmd = let
    val s = buffer_c_string(cb)
in
    if ieq(c_strcmp(s, "frac"), 0)
        orelse ieq(c_strcmp(s, "dfrac"), 0)
        orelse ieq(c_strcmp(s, "tfrac"), 0)
    then
        MCmdFrac()
    else if ieq(c_strcmp(s, "sqrt"), 0) then
        MCmdSqrt()
    else if ieq(c_strcmp(s, "bar"), 0) orelse ieq(c_strcmp(s, "overline"), 0) then
        MCmdBar()
    else if ieq(c_strcmp(s, "hat"), 0) then
        MCmdHat()
    else if ieq(c_strcmp(s, "vec"), 0) then
        MCmdVec()
    else if ieq(c_strcmp(s, "tilde"), 0) then
        MCmdTilde()
    else if ieq(c_strcmp(s, "left"), 0) orelse ieq(c_strcmp(s, "right"), 0) then
        MCmdDelim()
    else if ieq(c_strcmp(s, "text"), 0)
        orelse ieq(c_strcmp(s, "mathrm"), 0)
        orelse ieq(c_strcmp(s, "mathbf"), 0)
        orelse ieq(c_strcmp(s, "mathit"), 0)
        orelse ieq(c_strcmp(s, "operatorname"), 0)
        orelse ieq(c_strcmp(s, "mathbb"), 0)
        orelse ieq(c_strcmp(s, "mathcal"), 0)
    then
        MCmdGroup()
    else if ieq(c_strcmp(s, "sum"), 0)
        orelse ieq(c_strcmp(s, "prod"), 0)
        orelse ieq(c_strcmp(s, "lim"), 0)
    then
        MCmdLimits()
    else if ieq(c_strcmp(s, "int"), 0) orelse ieq(c_strcmp(s, "oint"), 0) then
        MCmdIntegral()
    else if ieq(c_strcmp(s, "over"), 0) then
        MCmdOver()
    else
        MCmdSymbol()
end

(* Gömülü mono yazı tiplerinde büyük Yunan Sigma/Pi yok; n-ary karşılıklarına düşülür. *)
fn math_font_safe(sym: string):<1> string =
    if ieq(c_strcmp(sym, "Σ"), 0) then
        "∑"
    else if ieq(c_strcmp(sym, "Π"), 0) then
        "∏"
    else
        sym

(* The symbol after the backslash at p. *)
fn msymbol{nD1,tD1:nat}{l:nat | l <= 6}{p:nat}{b:int | p < b; b <= tD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(p + 1, b) = let
    prval () = doc_bounds(d)
    val ns = p + 1
in
    if ns >= b then
        mitem_zero(b)
    else let
        val ch = doc_byte_at(d, ns)
        val e = doc_cp_end(d, ns, b)
    in
        if ieq(ch, 44) then
            mitem_of(e, mbox_make(mpx(c, c.lh / 6), 0, 0), MItemPlain())
        else if ieq(ch, 59) orelse ieq(ch, 58) then
            mitem_of(e, mbox_make(mpx(c, c.lh / 4), 0, 0), MItemPlain())
        else if ieq(ch, 32) then
            mitem_of(e, mbox_make(mpx(c, c.lh / 3), 0, 0), MItemPlain())
        else if ieq(ch, 33) orelse ieq(ch, MATH_BACKSLASH) then
            mitem_zero(e)
        else
            mitem_of(e, matom_doc(f, r, d, ns, e, c, paint), MItemPlain())
    end
end

fn mrule{x:int | ~96 * PX_MAX <= x; x <= 96 * PX_MAX}(
    r: !Rend,
    ox: PenPos,
    oy: MathY,
    x: int(x),
    y: MathDrop,
    w: PxSumNat,
    h: MathThick
):<1> void =
    if w > 0 then
        math_rect(r, ox, oy, x, y, w, h)
    else
        ()

(* The place of a large operator: larger than the text in a display formula only. *)
fn mctx_large{l:nat | l <= 6}(c: MBaseCtx(l)):<> MAtomCtx =
    if is_display(c.show) then mctx_operator(c) else c

(* Non-recursive tail of a named command: n-ary operators, symbols and plain names. *)
fn mnamed_flat{nD1,tD1:nat}{l:nat | l <= 6}{ce:int}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    cmd: MCmdOf(0),
    sym: string,
    name: string,
    ce: int(ce),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(ce, ce) =
    case+ cmd of
    | MCmdOver() => mitem_zero(ce)
    | MCmdLimits() =>
        if ieq(c_strcmp(name, "lim"), 0) then
            mitem_of(ce, matom_str(f, r, name, c, paint), MItemLimits())
        else
            mitem_of(ce, matom_str(f, r, sym, mctx_large(c), paint), MItemLimits())
    | MCmdIntegral() => mitem_of(ce, matom_str(f, r, sym, mctx_large(c), paint), MItemPlain())
    | MCmdSymbol() =>
        if not(cstr_is_empty(sym)) then
            mitem_of(ce, matom_str(f, r, math_font_safe(sym), c, paint), MItemPlain())
        else
            mitem_of(ce, matom_str(f, r, name, c, paint), MItemPlain())

(* One codepoint of source as an atom item. *)
fn matom_item{nD1,tD1:nat}{l:nat | l <= 6}{p:nat}{b:int | p < b; b <= tD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(p + 1, b) = let
    val e = doc_cp_end(d, p, b)
in
    mitem_of(e, matom_doc(f, r, d, p, e, c, paint), MItemPlain())
end

(* The delimiter after \left / \right is a symbol: a named delimiter looks its
   symbol up and never re-enters the structural commands (frac, sqrt, left, ...). *)
fn mdelim_named{nD1,tD1:nat}{l:nat | l <= 6}{s:nat}{ce:int | s <= ce; ce <= tD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ns: int(s),
    ce: int(ce),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(ce, ce) = let
    var cb: Buf = buf_make(MATH_NAME_BUFFER_BYTES)
    val () = doc_slice_head(d, ns, ce, 31, cb)
    val cmd = mcmd_code(cb)
    val name = buffer_c_string(cb)
    val sym = math_cmd_lookup(name)
    val res: MItem(ce, ce) =
        if mcmd_class(cmd) > 0 then
            mitem_zero(ce)
        else
            mnamed_flat(f, r, d, cmd, sym, name, ce, c, paint)
    val () = buf_free(cb)
in
    res
end

fn mdelim_command{nD1,tD1:nat}{l:nat | l <= 6}{p:nat}{b:int | p < b; b <= tD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(p + 1, b) = let
    prval () = doc_bounds(d)
    val ns = p + 1
    val ce = scan_alpha_end_m(d, ns, b)
in
    if ce > ns then
        mdelim_named(f, r, d, ns, ce, c, paint)
    else
        msymbol(f, r, d, p, b, c, paint)
end

(* A third of a root sign's height h (none of a negative one) and eleven twentieths of it. *)
fn sqrt_parts{h:int | ~3 * PX_MAX <= h; 4 * h <= 9 * PX_MAX}(
    h: int(h)
):<> @([t:nat | t < PX_MAX] int(t), [k:int | ~3 * PX_MAX <= k; k <= 3 * PX_MAX] int(k)) =
    if h >= 0 then
        @(h / 3, h * 11 / 20)
    else
        @(0, 0 - (0 - h) * 11 / 20)

(* An accent drawn over its operand laid out at the same place, centred on it. *)
fn maccent_mark{l:nat | l <= 6}(
    f: !Font,
    r: !Rend,
    mark: string,
    c: MBaseCtx(l),
    body: MBox
):<1> void = let
    val ca = mctx_sub(c, MathSizeScript(), c.x, c.y - body.a + mpx(c, c.asc * 6 / 10))
    val aw = matom_str(f, r, mark, ca, Off)
    val _a = matom_str(f, r, mark, mctx_at(ca, c.x + px_half(body.w - aw.w), ca.y), On)
in
end

(* Recursive descent over TeX groups. Metric .<7 - l, rank, b - p>.: every
   nested row is laid out at level l + 1 (mctx_sub) and level 7 is raw text, so
   the first component falls on each descent; inside one level the rank falls
   along the call chain (mrow > mseq > mitem > mbase > mcmd > mnamed > ...) and
   mseq, the only same-rank recursion, consumes at least one byte of [p, b). *)
fun mrow{nD1,tD1:nat}{l:nat | l <= 7}{p:nat}{b:int | p <= b; b <= tD1} .<7-l,40,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a0: int(p),
    b0: int(b),
    c: MCtx(l),
    paint: Toggle
):<1> MBox =
    if c.lvl > 6 then
        mraw_doc(f, r, d, a0, b0, c, paint)
    else let
        prval () = doc_bounds(d)
        val ov = find_over(d, a0, b0, 0)
    in
        if ov >= 0 then
            mfrac(f, r, d, a0, ov, ov + 5, b0, c, paint)
        else
            mseq(f, r, d, a0, b0, c, paint, 0, 0, 0)
    end

and mseq{nD1,tD1:nat}{l:nat | l <= 6}{p:nat}{b:int | p <= b; b <= tD1} .<7-l,36,b-p>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b),
    c: MCtx(l),
    paint: Toggle,
    w: PxNat,
    a: PxNat,
    dd: PxNat
):<1> MBox = let
    prval () = doc_bounds(d)
    val q = math_skip_sp_m(d, p, b)
in
    if q >= b then
        mbox_make(w, a, dd)
    else let
        val it = mitem(f, r, d, q, b, mctx_at(c, c.x + w, c.y), paint)
    in
        mseq(f, r, d, it.e, b, c, paint, math_width(w + it.w), max(a, it.a), max(dd, it.d))
    end
end

and mfrac
    {nD1,tD1:nat}
    {l:nat | l <= 6}
    {ns,ds:nat}
    {ne,de:int | ns <= ne; ne <= tD1; ds <= de; de <= tD1}
    .<7-l,20,0>.
(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ns: int(ns),
    ne: int(ne),
    ds: int(ds),
    de: int(de),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MBox = let
    val size = (
        if is_display(c.show) then
            MathSizeSame()
        else
            MathSizeScript()
    ): MathSize
    val cn = mctx_sub(c, size, 0, 0)
    val nb = mrow(f, r, d, ns, ne, cn, Off)
    val db = mrow(f, r, d, ds, de, cn, Off)
    val t = max(1, mpx(c, c.lh) / 14)
    val gap = mpx(c, c.lh / 10) + 1
    val axis = mpx(c, c.lh * 3 / 10)
    val @(nw, dw) = @(nb.w, db.w)
    val fw = max(nw, dw) + mpx(c, 3) * 2
    val rule_y = c.y - (axis + t / 2)
    val ny = rule_y - gap - nb.d
    val dy = rule_y + t + gap + db.a
    val () =
        if is_on(paint) then let
            val () = mrule(r, c.ox, c.oy, c.x, rule_y, fw, t)
            val _n = mrow(f, r, d, ns, ne, mctx_at(cn, c.x + (fw - nw) / 2, ny), On)
            val _d = mrow(f, r, d, ds, de, mctx_at(cn, c.x + (fw - dw) / 2, dy), On)
        in
        end else
            ()
    val up = c.y - ny
    val dn = dy + db.d - c.y
in
    (* clamp: a denominator that ends above the fraction baseline (an empty one) has no depth below it *)
    mbox_make(fw, up + nb.a, max(0, dn))
end

and msqrt{nD1,tD1:nat}{l:nat | l <= 6}{s:nat}{e:int | s <= e; e <= tD1} .<7-l,20,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    s: int(s),
    e: int(e),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MBox = let
    val cb = mctx_sub(c, MathSizeSame(), 0, 0)
    val body = mrow(f, r, d, s, e, cb, Off)
    val t = max(1, mpx(c, c.lh) / 14)
    val gap = t + mpx(c, 2)
    val ytop = c.y - (body.a + gap + t)
    val ybot = c.y + body.d
    (* the sign's width and the height of its short stroke's start, from its whole height *)
    val @(third, knee) = sqrt_parts(ybot - ytop)
    val rw = max(mpx(c, c.lh / 2), third)
    val ymid = ytop + knee
    val xk = c.x + rw * 3 / 10
    val () =
        if is_on(paint) then let
            val () = mstroke(r, c.ox, c.oy, c.x, ymid, xk, ybot, t)
            val () = mstroke(r, c.ox, c.oy, xk, ybot, c.x + rw, ytop, t + 1)
            val () = mrule(r, c.ox, c.oy, c.x + rw, ytop, body.w + 2, t)
            val _b = mrow(f, r, d, s, e, mctx_at(cb, c.x + rw + 1, c.y), On)
        in
        end else
            ()
in
    mbox_make(rw + body.w + 2, body.a + gap + t, body.d)
end

and maccent{nD1,tD1:nat}{l:nat | l <= 6}{s:nat}{e:int | s <= e; e <= tD1} .<7-l,20,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    accent: MCmdOf(1),
    s: int(s),
    e: int(e),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MBox = let
    val cb = mctx_sub(c, MathSizeSame(), c.x, c.y)
    val body = mrow(f, r, d, s, e, cb, paint)
    val t = max(1, mpx(c, c.lh) / 14)
    val ytop = c.y - (body.a + mpx(c, 2))
    val () =
        if is_on(paint) then (
            case+ accent of
            | MCmdBar() => mrule(r, c.ox, c.oy, c.x, ytop, body.w, t)
            | MCmdHat() => maccent_mark(f, r, "^", c, body)
            | MCmdVec() => maccent_mark(f, r, "→", c, body)
            | MCmdTilde() => maccent_mark(f, r, "~", c, body)
        ) else
            ()
in
    mbox_make(body.w, body.a + (t + mpx(c, 3)), body.d)
end

and mnamed
    {nD1,tD1:nat}
    {l:nat | l <= 6}
    {s:nat}
    {p:nat | s <= p}
    {b:int | p <= b; b <= tD1}
    .<7-l,28,0>.
(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ns: int(s),
    ce: int(p),
    b: int(b),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(p, b) = let
    var cb: Buf = buf_make(MATH_NAME_BUFFER_BYTES)
    val () = doc_slice_head(d, ns, ce, 31, cb)
    val cmd = mcmd_code(cb)
    val sym = math_cmd_lookup(buffer_c_string(cb))
    val res = mnamed_code(f, r, d, cmd, sym, buffer_c_string(cb), ce, b, c, paint)
    val () = buf_free(cb)
in
    res
end

and mnamed_code
    {nD1,tD1:nat}
    {l:nat | l <= 6}
    {p:nat}
    {b:int | p <= b; b <= tD1}
    {k:nat | k <= 2}
    .<7-l,26,0>.
(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    cmd: MCmdOf(k),
    sym: string,
    name: string,
    ce: int(p),
    b: int(b),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(p, b) =
    if mcmd_class(cmd) = 0 then
        mnamed_flat(f, r, d, cmd, sym, name, ce, c, paint)
    else if mcmd_class(cmd) = 1 then
        mcmd_accent(f, r, d, cmd, ce, b, c, paint)
    else
        case+ cmd of
        | MCmdFrac() => mcmd_frac(f, r, d, ce, b, c, paint)
        | MCmdSqrt() => mcmd_sqrt(f, r, d, ce, b, c, paint)
        | MCmdDelim() => mcmd_delim(f, r, d, ce, b, c, paint)
        | MCmdGroup() => let
                val @(s, e, nx) = moperand(d, ce, b)
            in
                mcmd_group(f, r, d, s, e, nx, c, paint)
            end

and mcmd_frac{nD1,tD1:nat}{l:nat | l <= 6}{p:nat}{b:int | p <= b; b <= tD1} .<7-l,24,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(p, b) = let
    val @(ns, ne, p1) = moperand(d, p, b)
    val @(ds, de, p2) = moperand(d, p1, b)
in
    mitem_of(p2, mfrac(f, r, d, ns, ne, ds, de, c, paint), MItemPlain())
end

and mcmd_sqrt{nD1,tD1:nat}{l:nat | l <= 6}{p:nat}{b:int | p <= b; b <= tD1} .<7-l,24,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(p, b) = let
    val q2 = sqrt_index_end(d, p, b)
    val @(s, e, nx) = moperand(d, q2, b)
in
    mitem_of(nx, msqrt(f, r, d, s, e, c, paint), MItemPlain())
end

and mcmd_accent{nD1,tD1:nat}{l:nat | l <= 6}{p:nat}{b:int | p <= b; b <= tD1} .<7-l,24,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    accent: MCmdOf(1),
    p: int(p),
    b: int(b),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(p, b) = let
    val @(s, e, nx) = moperand(d, p, b)
in
    mitem_of(nx, maccent(f, r, d, accent, s, e, c, paint), MItemPlain())
end

and mcmd_group{nD1,tD1:nat}{l:nat | l <= 6}{s:nat}{e,nx:int | s <= e; e <= tD1} .<7-l,22,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    s: int(s),
    e: int(e),
    nx: int(nx),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(nx, nx) =
    mitem_of(nx, mrow(f, r, d, s, e, mctx_sub(c, MathSizeSame(), c.x, c.y), paint), MItemPlain())

and mcmd_delim{nD1,tD1:nat}{l:nat | l <= 6}{p:nat}{b:int | p <= b; b <= tD1} .<7-l,24,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(p, b) = let
    prval () = doc_bounds(d)
    val [q:int] q = math_skip_sp_m(d, p, b)
in
    if q >= b then
        mitem_zero(b)
    else let
        val ch = doc_byte_at(d, q)
    in
        if ieq(ch, MATH_DOT) then
            mitem_zero(q + 1)
        else if ieq(ch, CHAR_LBRACE) then let
            val @(s, e, nx) = moperand_braced(d, q, b)
        in
            mcmd_group(f, r, d, s, e, nx, c, paint)
        end else if ieq(ch, MATH_CARET) orelse ieq(ch, MATH_UNDERSCORE) then
            mitem_zero(q + 1)
        else if ieq(ch, MATH_BACKSLASH) then
            mdelim_command(f, r, d, q, b, c, paint)
        else
            matom_item(f, r, d, q, b, c, paint)
    end
end

and mbase{nD1,tD1:nat}{l:nat | l <= 6}{p:nat}{b:int | p < b; b <= tD1} .<7-l,32,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(p + 1, b) = let
    prval () = doc_bounds(d)
    val ch = doc_byte_at(d, p)
in
    if ieq(ch, MATH_BACKSLASH) then
        mcmd(f, r, d, p, b, c, paint)
    else if ieq(ch, CHAR_LBRACE) then let
        val @(s, e, nx) = moperand_braced(d, p, b)
    in
        mcmd_group(f, r, d, s, e, nx, c, paint)
    end else if ieq(ch, MATH_CARET) orelse ieq(ch, MATH_UNDERSCORE) then
        mitem_zero(p + 1)
    else
        matom_item(f, r, d, p, b, c, paint)
end

and mcmd{nD1,tD1:nat}{l:nat | l <= 6}{p:nat}{b:int | p < b; b <= tD1} .<7-l,30,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b),
    c: MBaseCtx(l),
    paint: Toggle
):<1> MItem(p + 1, b) = let
    prval () = doc_bounds(d)
    val ns = p + 1
    val ce = scan_alpha_end_m(d, ns, b)
in
    if ce > ns then
        mnamed(f, r, d, ns, ce, b, c, paint)
    else
        msymbol(f, r, d, p, b, c, paint)
end

and mitem{nD1,tD1:nat}{l:nat | l <= 6}{p:nat}{b:int | p < b; b <= tD1} .<7-l,34,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b),
    c: MItemCtx(l),
    paint: Toggle
):<1> MItem(p + 1, b) = let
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

and mitem_scripted{nD1,tD1:nat}{l:nat | l <= 6}{p:nat}{b:int | p < b; b <= tD1} .<7-l,33,0>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    b: int(b),
    c: MItemCtx(l),
    paint: Toggle,
    bi: MItem(p + 1, b),
    sc: MScr(p + 1, b)
):<1> MItem(p + 1, b) = let
    val @{us = us, ue = ue, ds = ds, de = de, nx = nx} = sc
    val cs = mctx_sub(c, MathSizeScript(), 0, 0)
    val sup =
        if us >= 0 then
            mrow(f, r, d, us, ue, cs, Off)
        else
            mbox_none()
    val sub =
        if ds >= 0 then
            mrow(f, r, d, ds, de, cs, Off)
        else
            mbox_none()
    val pl = mscr_place{l}{p + 1,b,p + 1}(c, bi, sc, sup, sub)
    val () =
        if is_on(paint) then let
            val _b = mbase(f, r, d, p, b, mctx_at(c, pl.bx, c.y), On)
            val _u =
                if us >= 0 then
                    mrow(f, r, d, us, ue, mctx_at(cs, pl.ux, pl.uy), On)
                else
                    mbox_none()
            val _v =
                if ds >= 0 then
                    mrow(f, r, d, ds, de, mctx_at(cs, pl.vx, pl.vy), On)
                else
                    mbox_none()
        in
        end else
            ()
in
    @{e = nx, w = pl.box.w, a = pl.box.a, d = pl.box.d, k = MItemPlain()}
end

(* ---- Girişler ---- *)

fn mctx_root(f: !Font, show: MathShow, x: PenPos, y: MathY):<1> MCtx(0) =
    @{
        sn = 1,
        sd = 1,
        ox = x,
        oy = y,
        x = 0,
        y = 0,
        lh = font_line_h(f),
        asc = font_asc(f),
        show = show,
        lvl = 0
    }

fn math_layout_measure{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    span: SpanIn(tD1),
    show: MathShow
):<1> MBox = let
    val @{start = a, finish = b} = span
in
    if a >= 0 then
        mrow(f, r, d, a, b, mctx_root(f, show, 0, 0), Off)
    else
        mbox_none()
end

fn math_layout_paint{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    span: SpanIn(tD1),
    show: MathShow,
    x: PenPos,
    base: MathY
):<1> void = let
    val @{start = a, finish = b} = span
    val _bx =
        if a >= 0 then
            mrow(f, r, d, a, b, mctx_root(f, show, x, base), On)
        else
            mbox_none()
in
end

(* The math between the "$$" fences of [a, b) of the text: a fence is dropped when the span
   holds more than it. *)
fn mathb_fenced{nD1,tD1:nat}{a:nat}{b:int | a <= b; b <= tD1}(
    d: !DocOf(nD1, tD1),
    a: int(a),
    b: int(b)
):<!ntm> SpanIn(tD1) = let
    prval () = doc_bounds(d)
    val [s0:int] st = (
        if a + 2 >= b then
            a
        else if doc_byte_at(d, a) = CHAR_DOLLAR andalso doc_byte_at(d, a + 1) = CHAR_DOLLAR then
            a + 2
        else
            a
    ): [s:int | a <= s; s < b || s == a] int(s)
    val en = (
        if b - 2 <= st then
            b
        else if doc_byte_at(d, b - 1) = CHAR_DOLLAR andalso doc_byte_at(d, b - 2) = CHAR_DOLLAR then
            b - 2
        else
            b
    ): [e:int | s0 <= e; e <= b] int(e)
in
    @{start = st, finish = en}
end

(* A node span that is not one of the text (span_in) stays none. *)
fn mathb_slice_bounds{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(k)
):<!ntm> SpanIn(tD1) = let
    val span = span_in(doc_text_len(d), doc_node_start_at(d, i), doc_node_end_at(d, i))
    val @{start = a, finish = b} = span
in
    if a >= 0 then mathb_fenced(d, a, b) else span
end
