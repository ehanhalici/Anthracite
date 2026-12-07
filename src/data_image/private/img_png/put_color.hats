(* ---- raw rows ----
   A raw image of h rows of s bytes holds r * s bytes for the r rows left; taking a row is proven
   (rem >= s) and leaves the product of the rows after it. *)
prfn row_take{r,s,rem:nat | 1 <= r}(pf: MUL(r, s, rem)): [s <= rem] MUL(r - 1, s, rem - s) = let
    prval pf1 = mul_add_const{~1}(pf)
    prval () = mul_nat_nat_nat(pf1)
in
    pf1
end

(* ---- the filters of a scanline ---- *)
datatype PngFilt =
      FiltNone
    | FiltSub
    | FiltUp
    | FiltAvg
    | FiltPaeth

fun filt_of(n: int): PngFilt =
    if n = 1 then
        FiltSub()
    else if n = 2 then
        FiltUp()
    else if n = 3 then
        FiltAvg()
    else if n = 4 then
        FiltPaeth()
    else
        FiltNone()

(* |x - y| of two small values. *)
fun abs_diff{x,y:int | ~1024 <= x; x <= 1024; ~1024 <= y; y <= 1024}(
    x: int(x),
    y: int(y)
): [d:nat | d <= 2048] int(d) = if x >= y then x - y else y - x

fun paeth{a,b,c:nat | a < 256; b < 256; c < 256}(
    a: int(a),
    b: int(b),
    c: int(c)
): [r:nat | r < 256] int(r) = let
    val p = a + b - c
    val pa = abs_diff(p, a)
    val pb = abs_diff(p, b)
    val pc = abs_diff(p, c)
in
    if pa <= pb andalso pa <= pc then
        a
    else if pb <= pc then
        b
    else
        c
end

fun pred_of{l,u,k:nat | l < 256; u < 256; k < 256}(
    f: PngFilt,
    left: int(l),
    up: int(u),
    ul: int(k)
): [r:nat | r < 256] int(r) =
    case+ f of
    | FiltSub() => left
    | FiltUp() => up
    | FiltAvg() => (left + up) / 2
    | FiltPaeth() => paeth(left, up, ul)
    | FiltNone() => 0

(* The byte bpp to the left in the row at pos, or 0 left of the row start. *)
fun left_byte{nc:nat | nc <= SZ_MAX}{pos,x,bpp:nat | pos + x < nc}(
    raw: !BufN(nc),
    pos: int(pos),
    x: int(x),
    bpp: int(bpp)
): [v:nat | v < 256] int(v) =
    if x >= bpp then
        bufn_get(raw, pos + x - bpp)
    else
        0

(* One raw row ys .. ys + s of the first image row: the row above reads as 0. *)
fun unfilter_px_first
    {ci,nc:nat | ci <= SZ_MAX; nc <= SZ_MAX}
    {ys,s,base,bpp:nat | ys + s <= nc; base + s <= ci}
    {x:nat | x <= s}
    .<s-x>.
(
    inf: !BufN(ci),
    raw: !BufN(nc),
    base: int(base),
    ys: int(ys),
    s: int(s),
    bpp: int(bpp),
    f: PngFilt,
    x: int(x)
): void =
    if x >= s then
        ()
    else let
        val v = bufn_get(inf, base + x)
        val left = left_byte(raw, ys, x, bpp)
        val pred = pred_of(f, left, 0, 0)
        val () = bufn_set(raw, ys + x, (v + pred) % 256)
    in
        unfilter_px_first(inf, raw, base, ys, s, bpp, f, x + 1)
    end

(* One raw row of a later image row: yu is the start of the row above. *)
fun unfilter_px_up
    {ci,nc:nat | ci <= SZ_MAX; nc <= SZ_MAX}
    {yu,ys,s,base,bpp:nat | yu + s <= nc; ys + s <= nc; base + s <= ci}
    {x:nat | x <= s}
    .<s-x>.
(
    inf: !BufN(ci),
    raw: !BufN(nc),
    base: int(base),
    ys: int(ys),
    yu: int(yu),
    s: int(s),
    bpp: int(bpp),
    f: PngFilt,
    x: int(x)
): void =
    if x >= s then
        ()
    else let
        val v = bufn_get(inf, base + x)
        val left = left_byte(raw, ys, x, bpp)
        val up = bufn_get(raw, yu + x)
        val ul = left_byte(raw, yu, x, bpp)
        val pred = pred_of(f, left, up, ul)
        val () = bufn_set(raw, ys + x, (v + pred) % 256)
    in
        unfilter_px_up(inf, raw, base, ys, yu, s, bpp, f, x + 1)
    end

(* The rows after the first. The cursor p is the filter byte of the next row in the inflated stream;
   the rem raw bytes and the r rows left are inside the capacities (rows read only inside the
   inflated buffer, whose bytes past its length are 0, as before). A row that starts past the
   inflated length rejects the image. *)
fun unfilter_rest
    {ci,nc:nat | ci <= SZ_MAX; nc <= SZ_MAX}
    {r,rem,s,bpp,p,yu:nat | yu + s + rem <= nc; p + rem + r <= ci}
    .<r>.
(
    pf: MUL(r, s, rem) | inf: !BufN(ci),
    raw: !BufN(nc),
    r: int(r),
    rem: int(rem),
    s: int(s),
    bpp: int(bpp),
    p: int(p),
    yu: int(yu)
): bool =
    if r <= 0 then
        true
    else if p >= bufn_len(inf) then
        false
    else let
        prval pf1 = row_take(pf)
        val f = bufn_get(inf, p)
        val () = unfilter_px_up(inf, raw, p + 1, yu + s, yu, s, bpp, filt_of(f), 0)
    in
        unfilter_rest(pf1 | inf, raw, r - 1, rem - s, s, bpp, p + s + 1, yu + s)
    end

(* All rows: the first, then the rest. nr = h * s raw bytes; the inflated buffer holds nr + h. *)
fun unfilter_rows{ci,nc:nat | ci <= SZ_MAX; nc <= SZ_MAX}{h,s,nr,bpp:nat | nr <= nc; nr + h <= ci}(
    pf: MUL(h, s, nr) | inf: !BufN(ci),
    raw: !BufN(nc),
    h: int(h),
    nr: int(nr),
    s: int(s),
    bpp: int(bpp)
): bool =
    if h <= 0 then
        true
    else if 0 >= bufn_len(inf) then
        false
    else let
        prval pf1 = row_take(pf)
        val f = bufn_get(inf, 0)
        val () = unfilter_px_first(inf, raw, 1, 0, s, bpp, filt_of(f), 0)
    in
        unfilter_rest(pf1 | inf, raw, h - 1, nr - s, s, bpp, s + 1, 0)
    end

(* ---- pixels ----
   Every pixel of a raw row is written as four bytes red, green, blue, alpha. *)
fun put_rgba{nd:nat | nd <= SZ_MAX}{o:nat | o + 4 <= nd}(
    dst: !BufN(nd),
    o: int(o),
    r: int,
    g: int,
    b: int,
    a: int
): void = let
    val () = bufn_set(dst, o, r)
    val () = bufn_set(dst, o + 1, g)
    val () = bufn_set(dst, o + 2, b)
in
    bufn_set(dst, o + 3, a)
end

fun expand_px1
    {nc,nd:nat | nc <= SZ_MAX; nd <= SZ_MAX}
    {rb,o,w:nat | rb + w <= nc; o + 4 * w <= nd}
    {x:nat | x <= w}
    .<w-x>.
(raw: !BufN(nc), dst: !BufN(nd), rb: int(rb), o: int(o), w: int(w), x: int(x)): void =
    if x >= w then
        ()
    else let
        val g = bufn_get(raw, rb + x)
        val () = put_rgba(dst, o + 4 * x, g, g, g, 255)
    in
        expand_px1(raw, dst, rb, o, w, x + 1)
    end

fun expand_px2
    {nc,nd:nat | nc <= SZ_MAX; nd <= SZ_MAX}
    {rb,o,w:nat | rb + 2 * w <= nc; o + 4 * w <= nd}
    {x:nat | x <= w}
    .<w-x>.
(raw: !BufN(nc), dst: !BufN(nd), rb: int(rb), o: int(o), w: int(w), x: int(x)): void =
    if x >= w then
        ()
    else let
        val g = bufn_get(raw, rb + 2 * x)
        val a = bufn_get(raw, rb + 2 * x + 1)
        val () = put_rgba(dst, o + 4 * x, g, g, g, a)
    in
        expand_px2(raw, dst, rb, o, w, x + 1)
    end

fun expand_px3
    {nc,nd:nat | nc <= SZ_MAX; nd <= SZ_MAX}
    {rb,o,w:nat | rb + 3 * w <= nc; o + 4 * w <= nd}
    {x:nat | x <= w}
    .<w-x>.
(raw: !BufN(nc), dst: !BufN(nd), rb: int(rb), o: int(o), w: int(w), x: int(x)): void =
    if x >= w then
        ()
    else let
        val r = bufn_get(raw, rb + 3 * x)
        val g = bufn_get(raw, rb + 3 * x + 1)
        val bl = bufn_get(raw, rb + 3 * x + 2)
        val () = put_rgba(dst, o + 4 * x, r, g, bl, 255)
    in
        expand_px3(raw, dst, rb, o, w, x + 1)
    end

fun expand_px4
    {nc,nd:nat | nc <= SZ_MAX; nd <= SZ_MAX}
    {rb,o,w:nat | rb + 4 * w <= nc; o + 4 * w <= nd}
    {x:nat | x <= w}
    .<w-x>.
(raw: !BufN(nc), dst: !BufN(nd), rb: int(rb), o: int(o), w: int(w), x: int(x)): void =
    if x >= w then
        ()
    else let
        val r = bufn_get(raw, rb + 4 * x)
        val g = bufn_get(raw, rb + 4 * x + 1)
        val bl = bufn_get(raw, rb + 4 * x + 2)
        val a = bufn_get(raw, rb + 4 * x + 3)
        val () = put_rgba(dst, o + 4 * x, r, g, bl, a)
    in
        expand_px4(raw, dst, rb, o, w, x + 1)
    end

(* One raw row of s = bpp * w bytes at rb, its w pixels at o. *)
fun expand_row
    {nc,nd:nat | nc <= SZ_MAX; nd <= SZ_MAX}
    {rb,o,w,s,bpp:nat | 1 <= bpp; bpp <= 4; rb + s <= nc; o + 4 * w <= nd}
(
    pfb: MUL(bpp, w, s) | raw: !BufN(nc),
    dst: !BufN(nd),
    rb: int(rb),
    o: int(o),
    w: int(w),
    bpp: int(bpp)
): void =
    if bpp = 1 then let
        prval () = mul_isfun(pfb, mul_make{1,w}())
    in
        expand_px1(raw, dst, rb, o, w, 0)
    end else if bpp = 2 then let
        prval () = mul_isfun(pfb, mul_make{2,w}())
    in
        expand_px2(raw, dst, rb, o, w, 0)
    end else if bpp = 3 then let
        prval () = mul_isfun(pfb, mul_make{3,w}())
    in
        expand_px3(raw, dst, rb, o, w, 0)
    end else let
        prval () = mul_isfun(pfb, mul_make{4,w}())
    in
        expand_px4(raw, dst, rb, o, w, 0)
    end

fun expand_rows
    {nc,nd:nat | nc <= SZ_MAX; nd <= SZ_MAX}
    {r,rem,remPx,w,s,bpp,rb,o:nat | 1 <= bpp; bpp <= 4; rb + rem <= nc; o + 4 * remPx <= nd}
    .<r>.
(
    pfs: MUL(r, s, rem), pfp: MUL(r, w, remPx), pfb: MUL(bpp, w, s) | raw: !BufN(nc),
    dst: !BufN(nd),
    r: int(r),
    rem: int(rem),
    remPx: int(remPx),
    w: int(w),
    s: int(s),
    bpp: int(bpp),
    rb: int(rb),
    o: int(o)
): void =
    if r <= 0 then
        ()
    else let
        prval pfs1 = row_take(pfs)
        prval pfp1 = row_take(pfp)
        val () = expand_row(pfb | raw, dst, rb, o, w, bpp)
    in
        expand_rows(
            pfs1, pfp1, pfb | raw,
            dst,
            r - 1,
            rem - s,
            remPx - w,
            w,
            s,
            bpp,
            rb + s,
            o + 4 * w
        )
    end

(* ---- the chunks ---- *)

(* A length or dimension of 2^30 or more is capped at 2^30: it exceeds every real chunk and the
   dimension limit, and keeps the arithmetic in range. *)
fun be32{c:nat | c <= SZ_MAX}{p:nat | p + 4 <= c}(
    src: !BufN(c),
    p: int(p)
): [v:nat | v <= 1073741824] int(v) = let
    val b0 = bufn_get(src, p)
in
    if b0 >= 64 then
        1073741824
    else
        16777216 * b0
            + 65536 * bufn_get(src, p + 1)
            + 256 * bufn_get(src, p + 2)
            + bufn_get(src, p + 3)
end

(* The header fields are read where a short chunk ends the file: a byte outside the buffer reads as
   0. *)
fun hdr_byte{c:nat}{i:nat}(src: !BufN(c), i: int(i)): [v:nat | v < 256] int(v) =
    if i < bufn_capacity(src) then
        bufn_get(src, i)
    else
        0

fun hdr_be32{c:nat}{i:nat | i <= 2000000000}(
    src: !BufN(c),
    i: int(i)
): [v:nat | v <= 1073741824] int(v) = let
    val b0 = hdr_byte(src, i)
in
    if b0 >= 64 then
        1073741824
    else
        16777216 * b0
            + 65536 * hdr_byte(src, i + 1)
            + 256 * hdr_byte(src, i + 2)
            + hdr_byte(src, i + 3)
end

(* The one parse of the image header, the last IHDR of the stream: an image this decoder takes (both
   sides 1..PNG_SIDE, at most PNG_PIXELS pixels, 8 bits per sample, not interlaced, grey, grey with
   alpha, colour or colour with alpha) with its bytes per pixel less one, or none (all fields 0). *)
typedef PngHdr = [b:bool][w,h,x:nat |
    w <= PNG_SIDE;
    h <= PNG_SIDE;
    x <= 3;
    b || (w == 0 && h == 0 && x == 0);
    ~b || (w >= 1 && h >= 1)
] @{
    usable = bool(b),
    w = int(w),
    h = int(h),
    bx = int(x)
}

fun png_hdr_none(): PngHdr = @{usable = false, w = 0, h = 0, bx = 0}

(* Bytes per pixel less one of a colour type; 4 when the decoder takes none. *)
fun png_color_bx(kind: int): [x:nat | x <= 4] int(x) =
    if kind = 0 then
        0
    else if kind = 4 then
        1
    else if kind = 2 then
        2
    else if kind = 6 then
        3
    else
        4

fun png_hdr_of{w,h:pos | w <= PNG_SIDE; h <= PNG_SIDE}(
    w: int(w),
    h: int(h),
    depth: int,
    kind: int,
    inter: int
): PngHdr = let
    val (pf | px) = arith_mul_bounded{PNG_SIDE,PNG_SIDE}(w, h)
    val x = png_color_bx(kind)
in
    if px > PNG_MAX_PIXELS then
        png_hdr_none()
    else if depth <> 8 then
        png_hdr_none()
    else if inter = 1 then
        png_hdr_none()
    else if x > 3 then
        png_hdr_none()
    else
        @{usable = true, w = w, h = h, bx = x}
end

fun png_ihdr{c:nat}{data:nat | data <= SZ_MAX}(src: !BufN(c), data: int(data)): PngHdr = let
    val w = hdr_be32(src, data)
    val h = hdr_be32(src, data + 4)
    val depth = hdr_byte(src, data + 8)
    val kind = hdr_byte(src, data + 9)
    val inter = hdr_byte(src, data + 12)
in
    if w < 1 then
        png_hdr_none()
    else if w > PNG_MAX_SIDE then
        png_hdr_none()
    else if h < 1 then
        png_hdr_none()
    else if h > PNG_MAX_SIDE then
        png_hdr_none()
    else
        png_hdr_of(w, h, depth, kind, inter)
end

datatype PngTag =
      TagIhdr
    | TagIdat
    | TagIend
    | TagOther

fun four{c:nat | c <= SZ_MAX}{i:nat | i + 4 <= c}(
    src: !BufN(c),
    i: int(i),
    a: int,
    b: int,
    c0: int,
    d: int
): bool =
    bufn_get(src, i) = a
        andalso bufn_get(src, i + 1) = b
        andalso bufn_get(src, i + 2) = c0
        andalso bufn_get(src, i + 3) = d

fun png_tag{c:nat | c <= SZ_MAX}{p:nat | p + 8 <= c}(src: !BufN(c), p: int(p)): PngTag =
    if four(src, p + 4, 73, 72, 68, 82) then
        TagIhdr()
    else if four(src, p + 4, 73, 68, 65, 84) then
        TagIdat()
    else if four(src, p + 4, 73, 69, 78, 68) then
        TagIend()
    else
        TagOther()

fun tag_ends(t: PngTag): bool =
    case+ t of
    | TagIend() => true
    | TagIhdr() => false
    | TagIdat() => false
    | TagOther() => false

(* A chunk spans at least 12 bytes, so the cursor strictly advances; it stays within the buffer
   capacity c, and c - p is the measure. The chunk is inside the stream when its data and the four
   bytes after it fit before the stream length; a chunk that does not fit ends the walk unread. *)
fun png_chunks_loop{c:nat | c <= SZ_MAX}{p:nat | p <= c} .<c-p>. (
    src: !BufN(c),
    idat: &Buf,
    p: int(p),
    hdr: &PngHdr
): bool = let
    val len = bufn_len(src)
in
    if p + 8 >= len then
        false
    else let
        val ln = be32(src, p)
        val data = p + 8
    in
        if ln + 4 > len - data then
            false
        else let
            val tag = png_tag(src, p)
            val () =
                case+ tag of
                | TagIhdr() => hdr := png_ihdr(src, data)
                | TagIdat() => buf_append_range(idat, src, data, ln)
                | TagIend() => ()
                | TagOther() => ()
        in
            if tag_ends(tag) then
                true
            else
                png_chunks_loop(src, idat, data + (ln + 4), hdr)
        end
    end
end

(* The chunks after the 8-byte signature: true when the walk reached IEND. *)
fun png_chunks{c:nat | c <= SZ_MAX}(src: !BufN(c), idat: &Buf, hdr: &PngHdr): bool =
    if 8 <= bufn_capacity(src) then
        png_chunks_loop(src, idat, 8, hdr)
    else
        false

(* ---- the pixels of the inflated stream ---- *)

(* The stream must be longer than its two header bytes. *)
fun inflate_stream{c:nat}{m:nat | m <= c; m <= SZ_MAX}(src: !BufN(c), n: int(m), dst: &Buf): bool =
    if n > 2 then inflate(src, n, dst) else false

(* The zlib stream of the IDAT chunks, inflated. *)
fun png_inflate_open(idat: &Buf, inf: &Buf): bool = let
    val () = buf_index_var(idat)
    val n = bufn_len(idat)
    val ok = inflate_stream(idat, n, inf)
    val () = buf_unindex_var(idat)
in
    ok
end

(* The scanlines of the inflated stream (h rows of s = bpp * w bytes, each after a filter byte)
   unfiltered into a raw image, then expanded to w x h RGBA pixels; false and an empty buffer when a
   row is missing from the stream. *)
fun png_pixels{w,h,x:nat | w <= PNG_SIDE; h <= PNG_SIDE; x <= 3}(
    inf: &Buf,
    w: int(w),
    h: int(h),
    x: int(x),
    ok: &Toggle
): Buf = let
    val bpp = x + 1
    val (pfa | s) = arith_mul_bounded{4,PNG_SIDE}(bpp, w)
    prval () = mul_nat_nat_nat(pfa)
    val (pfb | nr) = arith_mul_bounded{PNG_SIDE,PNG_STRIDE}(h, s)
    prval () = mul_nat_nat_nat(pfb)
    var raw = buf_make(if nr < 16 then 16 else nr)
    val () = buf_index_var(raw)
    val () = bufn_reserve(raw, nr)
    val () = buf_index_var(inf)
    val () = bufn_reserve(inf, nr + h)
    val oku = unfilter_rows(pfb | inf, raw, h, nr, s, bpp)
    val () = buf_unindex_var(inf)
in
    if oku then let
        val (pfp | px) = arith_mul_bounded{PNG_SIDE,PNG_SIDE}(h, w)
        prval () = mul_nat_nat_nat(pfp)
        var dst = buf_make(if 4 * px < 16 then 16 else 4 * px)
        val () = buf_index_var(dst)
        val () = bufn_reserve(dst, 4 * px)
        val () = expand_rows(pfb, pfp, pfa | raw, dst, h, nr, px, w, s, bpp, 0, 0)
        val () = bufn_set_len(dst, 4 * px)
        val () = buf_unindex_var(dst)
        val () = buf_unindex_var(raw)
        val () = buf_free(raw)
        val () = ok := On
    in
        dst
    end else let
        val () = buf_unindex_var(raw)
        val () = buf_free(raw)
        val () = ok := Off
    in
        buf_make(PNG_RESULT_BUFFER_INITIAL_BYTES)
    end
end

(* The rejection: the line, and the empty buffer the caller frees. *)
fun png_rejected(pixels: Buf): Decoded = let
    val () = println!("event=png_decode status=rejected reason=invalid_stream")
in
    DecodedRejected(pixels)
end

(* The accepted image's size on success; the rejection otherwise (the buffer is then the empty
   rejection buffer). *)
fun png_finish{w,h:pos | w <= PNG_SIDE; h <= PNG_SIDE}(
    ok: Toggle,
    pixels: Buf,
    w: int(w),
    h: int(h)
): Decoded =
    if is_on(ok) then
        DecodedPixels(w, h, pixels)
    else
        png_rejected(pixels)

fun png_decode_stream{w,h:pos}{x:nat | w <= PNG_SIDE; h <= PNG_SIDE; x <= 3}(
    idat: &Buf,
    w: int(w),
    h: int(h),
    x: int(x)
): Decoded = let
    var inf = buf_make(DECODE_PNG_INF_INITIAL_BYTES)
    val okz = png_inflate_open(idat, inf)
in
    if okz then let
        var ok: Toggle = Off
        val pixels = png_pixels(inf, w, h, x, ok)
        val () = buf_free(inf)
    in
        png_finish(ok, pixels, w, h)
    end else let
        val () = buf_free(inf)
    in
        png_rejected(buf_make(PNG_RESULT_BUFFER_INITIAL_BYTES))
    end
end

fun png_decoded(saw: Toggle, hdr: PngHdr, idat: &Buf): Decoded = let
    val @{usable = usable, w = w, h = h, bx = x} = hdr
in
    if is_on(saw) then (
        if usable then
            png_decode_stream(idat, w, h, x)
        else
            png_rejected(buf_make(PNG_RESULT_BUFFER_INITIAL_BYTES))
    ) else
        png_rejected(buf_make(PNG_RESULT_BUFFER_INITIAL_BYTES))
end

implement decode_png_sized(src) = let
    var idat = buf_make(DECODE_PNG_IDAT_INITIAL_BYTES)
    var hdr: PngHdr = png_hdr_none()
    val () = buf_index_borrow(src)
    val saw = png_chunks(src, idat, hdr)
    val () = buf_unindex_borrow(src)
    val dst = png_decoded(toggle_of(saw), hdr, idat)
    val () = buf_free(idat)
in
    dst
end

(* The size faces of the verdict: 0 x 0 for a rejection. *)
implement decode_png(src, wout, hout) =
    case+ decode_png_sized(src) of
    | ~DecodedPixels(w, h, px) => let
            val () = wout := w
            val () = hout := h
        in
            px
        end
    | ~DecodedRejected(px) => let
            val () = wout := 0
            val () = hout := 0
        in
            px
        end

fun png_byte(i: int): int =
    if ieq(i, 0) then
        137
    else if ieq(i, 1) then
        80
    else if ieq(i, 2) then
        78
    else if ieq(i, 3) then
        71
    else if ieq(i, 4) then
        13
    else if ieq(i, 5) then
        10
    else if ieq(i, 6) then
        26
    else if ieq(i, 7) then
        10
    else if ieq(i, 8) then
        0
    else if ieq(i, 9) then
        0
    else if ieq(i, 10) then
        0
    else if ieq(i, 11) then
        13
    else if ieq(i, 12) then
        73
    else if ieq(i, 13) then
        72
    else if ieq(i, 14) then
        68
    else if ieq(i, 15) then
        82
    else if ieq(i, 16) then
        0
    else if ieq(i, 17) then
        0
    else if ieq(i, 18) then
        0
    else if ieq(i, 19) then
        1
    else if ieq(i, 20) then
        0
    else if ieq(i, 21) then
        0
    else if ieq(i, 22) then
        0
    else if ieq(i, 23) then
        1
    else if ieq(i, 24) then
        8
    else if ieq(i, 25) then
        2
    else if ieq(i, 26) then
        0
    else if ieq(i, 27) then
        0
    else if ieq(i, 28) then
        0
    else if ieq(i, 29) then
        144
    else if ieq(i, 30) then
        119
    else if ieq(i, 31) then
        83
    else if ieq(i, 32) then
        222
    else if ieq(i, 33) then
        0
    else if ieq(i, 34) then
        0
    else if ieq(i, 35) then
        0
    else if ieq(i, 36) then
        12
    else if ieq(i, 37) then
        73
    else if ieq(i, 38) then
        68
    else if ieq(i, 39) then
        65
    else if ieq(i, 40) then
        84
    else if ieq(i, 41) then
        120
    else if ieq(i, 42) then
        156
    else if ieq(i, 43) then
        99
    else if ieq(i, 44) then
        224
    else if ieq(i, 45) then
        18
    else if ieq(i, 46) then
        145
    else if ieq(i, 47) then
        3
    else if ieq(i, 48) then
        0
    else if ieq(i, 49) then
        0
    else if ieq(i, 50) then
        104
    else if ieq(i, 51) then
        0
    else if ieq(i, 52) then
        61
    else if ieq(i, 53) then
        84
    else if ieq(i, 54) then
        8
    else if ieq(i, 55) then
        163
    else if ieq(i, 56) then
        247
    else if ieq(i, 57) then
        0
    else if ieq(i, 58) then
        0
    else if ieq(i, 59) then
        0
    else if ieq(i, 60) then
        0
    else if ieq(i, 61) then
        73
    else if ieq(i, 62) then
        69
    else if ieq(i, 63) then
        78
    else if ieq(i, 64) then
        68
    else if ieq(i, 65) then
        174
    else if ieq(i, 66) then
        66
    else if ieq(i, 67) then
        96
    else if ieq(i, 68) then
        130
    else
        0
