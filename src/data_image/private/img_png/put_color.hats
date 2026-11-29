(* Pixel records of one raw row: k bytes per pixel, row span checked once per
   row in expand_row, so the pixel reads below are proven. *)
fun expand_px1{nr:nat}{b,w:nat | b + w <= nr}{x:nat | x <= w} .<w-x>. (
    dst: &Buf >> _,
    raw: !BufN(nr),
    b: int(b),
    w: int(w),
    x: int(x)
): void =
    if x >= w then
        ()
    else let
        val g = bufn_get(raw, b + x)
        val () = append_rgba_pixel(dst, g, g, g, 255)
    in
        expand_px1(dst, raw, b, w, x + 1)
    end

fun expand_px2{nr:nat}{b,w:nat | b + 2 * w <= nr}{x:nat | x <= w} .<w-x>. (
    dst: &Buf >> _,
    raw: !BufN(nr),
    b: int(b),
    w: int(w),
    x: int(x)
): void =
    if x >= w then
        ()
    else let
        val g = bufn_get(raw, b + 2 * x)
        val a = bufn_get(raw, b + 2 * x + 1)
        val () = append_rgba_pixel(dst, g, g, g, a)
    in
        expand_px2(dst, raw, b, w, x + 1)
    end

fun expand_px3{nr:nat}{b,w:nat | b + 3 * w <= nr}{x:nat | x <= w} .<w-x>. (
    dst: &Buf >> _,
    raw: !BufN(nr),
    b: int(b),
    w: int(w),
    x: int(x)
): void =
    if x >= w then
        ()
    else let
        val r = bufn_get(raw, b + 3 * x)
        val g = bufn_get(raw, b + 3 * x + 1)
        val bl = bufn_get(raw, b + 3 * x + 2)
        val () = append_rgba_pixel(dst, r, g, bl, 255)
    in
        expand_px3(dst, raw, b, w, x + 1)
    end

fun expand_px4{nr:nat}{b,w:nat | b + 4 * w <= nr}{x:nat | x <= w} .<w-x>. (
    dst: &Buf >> _,
    raw: !BufN(nr),
    b: int(b),
    w: int(w),
    x: int(x)
): void =
    if x >= w then
        ()
    else let
        val r = bufn_get(raw, b + 4 * x)
        val g = bufn_get(raw, b + 4 * x + 1)
        val bl = bufn_get(raw, b + 4 * x + 2)
        val a = bufn_get(raw, b + 4 * x + 3)
        val () = append_rgba_pixel(dst, r, g, bl, a)
    in
        expand_px4(dst, raw, b, w, x + 1)
    end

(* The raw buffer holds w * bpp * h bytes (png_raw_init) for validated
   dimensions, so every row span fits; if one did not, the row is not written
   and false rejects the image. *)
fun expand_row{nr:nat}{w:nat}(
    dst: &Buf >> _,
    raw: !BufN(nr),
    y: int,
    w: int(w),
    kind: PngColor
): bool =
    case+ kind of
    | ColGray() => let
            val b = airlock_int(imul(y, w))
        in
            if b >= 0 then (
                if b + w <= bufn_capacity(raw) then let
                    val () = expand_px1(dst, raw, b, w, 0)
                in
                    true
                end else
                    false
            ) else
                false
        end
    | ColGrayA() => let
            val b = airlock_int(imul(y, imul(w, 2)))
        in
            if b >= 0 then (
                if b + 2 * w <= bufn_capacity(raw) then let
                    val () = expand_px2(dst, raw, b, w, 0)
                in
                    true
                end else
                    false
            ) else
                false
        end
    | ColRgb() => let
            val b = airlock_int(imul(y, imul(w, 3)))
        in
            if b >= 0 then (
                if b + 3 * w <= bufn_capacity(raw) then let
                    val () = expand_px3(dst, raw, b, w, 0)
                in
                    true
                end else
                    false
            ) else
                false
        end
    | ColRgba() => let
            val b = airlock_int(imul(y, imul(w, 4)))
        in
            if b >= 0 then (
                if b + 4 * w <= bufn_capacity(raw) then let
                    val () = expand_px4(dst, raw, b, w, 0)
                in
                    true
                end else
                    false
            ) else
                false
        end
    | ColOther() => let
            val b = airlock_int(imul(y, imul(w, 4)))
        in
            if b >= 0 then (
                if b + 4 * w <= bufn_capacity(raw) then let
                    val () = expand_px4(dst, raw, b, w, 0)
                in
                    true
                end else
                    false
            ) else
                false
        end

fun expand_rows{nr:nat}{w,h:nat}{y:nat | y <= h} .<h-y>. (
    dst: &Buf >> _,
    raw: !BufN(nr),
    w: int(w),
    h: int(h),
    kind: PngColor,
    y: int(y)
): bool =
    if y >= h then
        true
    else if expand_row(dst, raw, y, w, kind) then
        expand_rows(dst, raw, w, h, kind, y + 1)
    else
        false

fun expand_bn{nr:nat}(raw: !BufN(nr), dst: &Buf >> _, w: int, h: int, kind: PngColor): bool = let
    val ww = airlock_int(w)
    val hh = airlock_int(h)
in
    if ww <= 0 then
        true
    else if hh <= 0 then
        true
    else
        expand_rows(dst, raw, ww, hh, kind, 0)
end

fun expand(raw: &Buf >> _, dst: &Buf >> _, w: int, h: int, kind: int, y: int, x: int): bool = let
    val () = buf_index_var(raw)
    val ok = expand_bn(raw, dst, w, h, color_of(kind))
    val () = buf_unindex_var(raw)
in
    ok
end

fun seal(b: &Buf >> _): int = 0

fun inflate_or{c:nat}(src: !BufN(c), n: int, dst: &Buf >> _, go: Toggle): int =
    if is_on(go) then
        inflate(src, n, dst)
    else let
        val () = seen_int(bufn_len(src)) (* the skipped stage reads nothing; the length only consumes the borrow *)
    in
        seal(dst)
    end

fun unfilter_or{ci,nr:nat}(
    inf: !BufN(ci),
    w: int,
    h: int,
    bpp: int,
    raw: !BufN(nr),
    go: Toggle
): int =
    if is_on(go) then
        unfilter(inf, w, h, bpp, raw)
    else let
        val () = seen_int(bufn_len(inf)) (* the skipped stage reads nothing; the length only consumes the borrow *)
    in
        0
    end

fun expand_or(raw: &Buf >> _, dst: &Buf >> _, w: int, h: int, kind: int, go: Toggle): int =
    if is_on(go) then (
        if expand(raw, dst, w, h, kind, 0, 0) then
            1
        else
            0
    ) else let
        val () = seen_buf(raw) (* the skipped stage reads nothing; touching the buffer only consumes the borrow *)
    in
        seal(dst)
    end

fun png_copy(orig: !Buf, idat: &Buf >> _, data: int, ln: int): void =
    buf_append_at(idat, orig, data, ln)

fun png_ihdr{c:nat}(
    src: !BufN(c),
    data: int,
    w: &int >> _,
    h: &int >> _,
    kind: &int >> _,
    depth: &int >> _,
    inter: &int >> _
): void = let
    val () = w := be32(src, data)
    val () = h := be32(src, iadd(data, 4))
    val () = depth := src_byte(src, iadd(data, 8))
    val () = kind := src_byte(src, iadd(data, 9))
    val () = inter := src_byte(src, iadd(data, 12))
in
end

datatype PngTag =
      TagBad
    | TagIhdr
    | TagIdat
    | TagIend
    | TagOther

fun tag_code(t: PngTag): int =
    case+ t of
    | TagBad() => 0
    | TagIhdr() => 1
    | TagIdat() => 2
    | TagIend() => 3
    | TagOther() => 4

fun is_tag(a: PngTag, b: PngTag): bool = tag_code(a) = tag_code(b)

fun png_tag{c:nat}(src: !BufN(c), p: int, ln: int, data: int, nxt: int): PngTag =
    if ilt(nxt, data) orelse igt(nxt, bufn_len(src)) then
        TagBad()
    else if four(src, iadd(p, 4), 73, 72, 68, 82) then
        TagIhdr()
    else if four(src, iadd(p, 4), 73, 68, 65, 84) then
        TagIdat()
    else if four(src, iadd(p, 4), 73, 69, 78, 68) then
        TagIend()
    else
        TagOther()

(* A chunk spans at least 12 bytes, so the cursor strictly advances; it stays
   within the buffer capacity c, and c - p is the measure. *)
fun png_chunks_loop{c:nat}{p:nat | p <= c} .<c-p>. (
    src: !BufN(c),
    orig: !Buf,
    idat: &Buf >> _,
    p: int(p),
    w: &int >> _,
    h: &int >> _,
    kind: &int >> _,
    depth: &int >> _,
    inter: &int >> _
): int =
    if ige(iadd(p, 8), bufn_len(src)) then
        0
    else let
        val ln = be32(src, p)
        val data = iadd(p, 8)
        val nxt = iadd(data, iadd(ln, 4))
        val tag = png_tag(src, p, ln, data, nxt)
        val () =
            if is_tag(tag, TagIhdr) then
                png_ihdr(src, data, w, h, kind, depth, inter)
            else
                ()
        val () =
            if is_tag(tag, TagIdat) then
                png_copy(orig, idat, data, ln)
            else
                ()
    in
        if is_tag(tag, TagBad) then
            0
        else if is_tag(tag, TagIend) then
            1
        else let
            val nx = airlock_int(nxt)
        in
            if nx > p then (
                if nx <= bufn_capacity(src) then
                    png_chunks_loop(src, orig, idat, nx, w, h, kind, depth, inter)
                else
                    0
            ) else
                0
        end
    end

fun png_chunks{c:nat}(
    src: !BufN(c),
    orig: !Buf,
    idat: &Buf >> _,
    p: int,
    w: &int >> _,
    h: &int >> _,
    kind: &int >> _,
    depth: &int >> _,
    inter: &int >> _
): bool = let
    val pp = airlock_int(p)
in
    if pp < 0 then
        false
    else if pp > bufn_capacity(src) then
        false
    else
        ieq(png_chunks_loop(src, orig, idat, pp, w, h, kind, depth, inter), 1)
end

fun png_bpp(kind: int): int = color_bpp(color_of(kind))

fun png_fit(w: int, h: int): bool =
    igt(w, 0)
        andalso igt(h, 0)
        andalso ile(w, PNG_MAX_SIDE)
        andalso ile(h, PNG_MAX_SIDE)
        andalso ile(imul(w, h), PNG_MAX_PIXELS)

fun png_inflate{c:nat}(idat: !BufN(c), saw: Toggle, inf: &Buf >> _): bool = let
    val nlen = bufn_len(idat)
    val goz = is_on(saw) andalso igt(nlen, 2)
in
    ieq(inflate_or(idat, nlen, inf, toggle_of(goz)), 1)
end

(* Every whole word of the raw buffer is cleared. *)
fun zero_raw_loop{nr:nat}{i:nat | i <= nr} .<nr-i>. (raw: !BufN(nr), i: int(i)): void =
    if 4 * i + 4 > bufn_capacity(raw) then
        ()
    else let
        val () = bufn_set32(raw, i, 0)
    in
        zero_raw_loop(raw, i + 1)
    end

(* The byte size is read as a natural number once; a negative size is a
   recorded rejection and the buffer keeps its length. *)
fun extend_checked(b: &Buf >> _, size: int): void = let
    val [n:int] n = airlock_int(size)
in
    if n >= 0 then
        buf_extend(b, n)
    else
        println!("event=png_decode status=rejected reason=negative_raw_size")
end

fun png_raw_fit(w: int, h: int, kind: int): Buf = let
    val bpp = png_bpp(kind)
    var raw = buf_make(imax(16, imul(imul(w, bpp), h)))
    val () = extend_checked(raw, imul(imul(w, imax(bpp, 1)), h))
    val () = buf_index_var(raw)
    val () = zero_raw_loop(raw, 0)
    val () = buf_unindex_var(raw)
in
    raw
end

(* Dimensions outside the accepted range get a minimal buffer: the products
   above are only formed for validated dimensions. *)
fun png_raw_init(w: int, h: int, kind: int): Buf =
    if png_fit(w, h) then
        png_raw_fit(w, h, kind)
    else
        buf_make(16)

fun png_unfilter{ci:nat}(
    inf: !BufN(ci),
    raw: &Buf >> _,
    w: int,
    h: int,
    kind: int,
    depth: int,
    inter: Toggle,
    okz: Toggle
): bool = let
    val bpp = png_bpp(kind)
    val fit = png_fit(w, h)
    val gou = is_on(okz) andalso fit andalso ieq(depth, 8) andalso is_off(inter) andalso igt(bpp, 0)
    val () = buf_index_var(raw)
    val ok = unfilter_or(inf, w, h, bpp, raw, toggle_of(gou))
    val () = buf_unindex_var(raw)
in
    ieq(ok, 1)
end

fun png_expand_size(w: int, h: int): int =
    if png_fit(w, h) then
        imax(16, imul(imul(w, h), 4))
    else
        16

fun png_expand_buf(
    raw: &Buf >> _,
    w: int,
    h: int,
    kind: int,
    oku: Toggle,
    okx: &int >> _
): Buf = let
    var dst = buf_make(png_expand_size(w, h))
    val () = okx := expand_or(raw, dst, w, h, kind, oku)
in
    dst
end

fun png_store_dims(oku: Toggle, w: int, h: int, wout: &int >> _, hout: &int >> _): void = let
    val wo = if is_on(oku) then w else 0
    val ho = if is_on(oku) then h else 0
    val () = wout := wo
    val () = hout := ho
in
end

fun png_result(dst: Buf, oku: Toggle): Buf =
    if is_on(oku) then
        dst
    else let
        val () = println!("event=png_decode status=rejected reason=invalid_stream")
        val () = buf_free(dst)
    in
        buf_make(PNG_RESULT_BUFFER_INITIAL_BYTES)
    end

(* The decoder reads owned copies of the borrowed input and of the inflated
   stream; a byte outside [0, capacity) reads as 0. *)
fun png_copy_in(src: !Buf): Buf = buf_clone(src, 1)

fun png_inflate_open(idat: &Buf >> _, saw: Toggle, inf: &Buf >> _): bool = let
    val () = buf_index_var(idat)
    val okz = png_inflate(idat, saw, inf)
    val () = buf_unindex_var(idat)
in
    okz
end

fun png_unfilter_open(
    inf: &Buf >> _,
    raw: &Buf >> _,
    w: int,
    h: int,
    kind: int,
    depth: int,
    inter: Toggle,
    okz: Toggle
): bool = let
    val () = buf_index_var(inf)
    val oku = png_unfilter(inf, raw, w, h, kind, depth, inter, okz)
    val () = buf_unindex_var(inf)
in
    oku
end

implement decode_png(src, wout, hout) = let
    var w: int = 0
    var h: int = 0
    var kind: int = ~1
    var depth: int = 0
    var inter: int = 0
    var idat = buf_make(DECODE_PNG_IDAT_INITIAL_BYTES)
    var cp: Buf = png_copy_in(src)
    val () = buf_index_var(cp)
    val saw = png_chunks(cp, src, idat, 8, w, h, kind, depth, inter)
    val () = buf_unindex_var(cp)
    val () = buf_free(cp)
    var inf = buf_make(DECODE_PNG_INF_INITIAL_BYTES)
    val okz = png_inflate_open(idat, toggle_of(saw), inf)
    var raw = png_raw_init(w, h, kind)
    val oku =
        png_unfilter_open(inf, raw, w, h, kind, depth, toggle_of(ieq(inter, 1)), toggle_of(okz))
    var okx: int = 0
    var dst = png_expand_buf(raw, w, h, kind, toggle_of(oku), okx)
    val oke = oku andalso ieq(okx, 1)
    val () = png_store_dims(toggle_of(oke), w, h, wout, hout)
    val () = buf_free(idat)
    val () = buf_free(inf)
    val () = buf_free(raw)
in
    png_result(dst, toggle_of(oke))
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
