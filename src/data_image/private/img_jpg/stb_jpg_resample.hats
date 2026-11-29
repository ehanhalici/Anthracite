#ifndef ANTHRACITE_STB_JPG_RESAMPLE_HATS
#define ANTHRACITE_STB_JPG_RESAMPLE_HATS

macdef YCBCR_R_CR = 1470208
macdef YCBCR_G_CR = ~748800
macdef YCBCR_G_CB = ~360960
macdef YCBCR_B_CB = 1858048

fun div4(x: int): int = ishr(x, 2)

fun div16(x: int): int = ishr(x, 4)

fun blinn_8x8(x: int, y: int): int = let
    val t = iadd(imul(x, y), 128)
in
    ishr(iadd(t, ishr(t, 8)), 8)
end

(* Row resampling works on local BufN views. Sources are the component plane
   (read at near/far row offsets taken from the frame header) and the line
   buffer is the destination. Each routine requires its source spans and its
   destination span as proven constraints; resample_try_row checks them once per
   row. A source span that does not fit the plane is gathered into a zeroed
   scratch row first (bytes outside the plane read as 0, as buf_get_or_zero
   did), so the result is the same for truncated or oddly sampled frames. *)
fun rs_row1{nd,ns:nat}{so,w:nat | so + w <= ns; w <= nd}{i:nat | i <= w} .<w-i>. (
    dst: !BufN(nd),
    src: !BufN(ns),
    so: int(so),
    w: int(w),
    i: int(i)
): void =
    if i >= w then
        ()
    else let
        val () = bufn_set(dst, i, bufn_get(src, so + i))
    in
        rs_row1(dst, src, so, w, i + 1)
    end

fun rs_v2{nd,nn:nat}{no,fo,w:nat | no + w <= nn; fo + w <= nn; w <= nd}{i:nat | i <= w} .<w-i>. (
    dst: !BufN(nd),
    src: !BufN(nn),
    no: int(no),
    fo: int(fo),
    w: int(w),
    i: int(i)
): void =
    if i >= w then
        ()
    else let
        val n = bufn_get(src, no + i)
        val f = bufn_get(src, fo + i)
        val () = bufn_set(dst, i, div4(iadd(iadd(imul(3, n), f), 2)))
    in
        rs_v2(dst, src, no, fo, w, i + 1)
    end

fun rs_h2_mid
    {nd,ns:nat}
    {so,w:nat | w >= 2; so + w <= ns; 2 * w <= nd}
    {i:int | 1 <= i; i <= w - 1}
    .<w-1-i>.
(dst: !BufN(nd), src: !BufN(ns), so: int(so), w: int(w), i: int(i)): void =
    if i >= w - 1 then
        ()
    else let
        val in_cur = bufn_get(src, so + i)
        val in_prv = bufn_get(src, so + i - 1)
        val in_nxt = bufn_get(src, so + i + 1)
        val n = iadd(imul(3, in_cur), 2)
        val () = bufn_set(dst, 2 * i, div4(iadd(n, in_prv)))
        val () = bufn_set(dst, 2 * i + 1, div4(iadd(n, in_nxt)))
    in
        rs_h2_mid(dst, src, so, w, i + 1)
    end

fun rs_h2{nd,ns:nat}{so,w:nat | w >= 1; so + w <= ns; 2 * w <= nd}(
    dst: !BufN(nd),
    src: !BufN(ns),
    so: int(so),
    w: int(w)
): void =
    if w >= 2 then let
        val v0 = bufn_get(src, so)
        val v1 = bufn_get(src, so + 1)
        val () = bufn_set(dst, 0, v0)
        val () = bufn_set(dst, 1, div4(iadd(iadd(imul(v0, 3), v1), 2)))
        val () = rs_h2_mid(dst, src, so, w, 1)
        val vn2 = bufn_get(src, so + w - 2)
        val vn1 = bufn_get(src, so + w - 1)
        val () = bufn_set(dst, 2 * w - 2, div4(iadd(iadd(imul(vn2, 3), vn1), 2)))
    in
        bufn_set(dst, 2 * w - 1, vn1)
    end else let
        val v = bufn_get(src, so)
        val () = bufn_set(dst, 0, v)
    in
        bufn_set(dst, 1, v)
    end

fun rs_hv2_mid
    {nd,nn:nat}
    {no,fo,w:nat | w >= 2; no + w <= nn; fo + w <= nn; 2 * w <= nd}
    {i:int | 1 <= i; i <= w}
    .<w-i>.
(dst: !BufN(nd), src: !BufN(nn), no: int(no), fo: int(fo), w: int(w), t_prev: int, i: int(i)): int =
    if i >= w then
        t_prev
    else let
        val n = bufn_get(src, no + i)
        val f = bufn_get(src, fo + i)
        val t_cur = iadd(imul(3, n), f)
        val () = bufn_set(dst, 2 * i - 1, div16(iadd(iadd(imul(3, t_prev), t_cur), 8)))
        val () = bufn_set(dst, 2 * i, div16(iadd(iadd(imul(3, t_cur), t_prev), 8)))
    in
        rs_hv2_mid(dst, src, no, fo, w, t_cur, i + 1)
    end

fun rs_hv2{nd,nn:nat}{no,fo,w:nat | w >= 1; no + w <= nn; fo + w <= nn; 2 * w <= nd}(
    dst: !BufN(nd),
    src: !BufN(nn),
    no: int(no),
    fo: int(fo),
    w: int(w)
): void =
    if w >= 2 then let
        val n0 = bufn_get(src, no)
        val f0 = bufn_get(src, fo)
        val t1 = iadd(imul(3, n0), f0)
        val () = bufn_set(dst, 0, div4(iadd(t1, 2)))
        val t_last = rs_hv2_mid(dst, src, no, fo, w, t1, 1)
    in
        bufn_set(dst, 2 * w - 1, div4(iadd(t_last, 2)))
    end else let
        val n = bufn_get(src, no)
        val f = bufn_get(src, fo)
        val v = div4(iadd(iadd(imul(3, n), f), 2))
        val () = bufn_set(dst, 0, v)
    in
        bufn_set(dst, 1, v)
    end

(* Nearest-neighbour replication by a literal factor k (2, 3 or 4). *)
fun rs_gen2{nd,ns:nat}{so,w:nat | so + w <= ns; 2 * w <= nd}{i:nat | i <= w} .<w-i>. (
    dst: !BufN(nd),
    src: !BufN(ns),
    so: int(so),
    w: int(w),
    i: int(i)
): void =
    if i >= w then
        ()
    else let
        val v = bufn_get(src, so + i)
        val () = bufn_set(dst, 2 * i, v)
        val () = bufn_set(dst, 2 * i + 1, v)
    in
        rs_gen2(dst, src, so, w, i + 1)
    end

fun rs_gen3{nd,ns:nat}{so,w:nat | so + w <= ns; 3 * w <= nd}{i:nat | i <= w} .<w-i>. (
    dst: !BufN(nd),
    src: !BufN(ns),
    so: int(so),
    w: int(w),
    i: int(i)
): void =
    if i >= w then
        ()
    else let
        val v = bufn_get(src, so + i)
        val () = bufn_set(dst, 3 * i, v)
        val () = bufn_set(dst, 3 * i + 1, v)
        val () = bufn_set(dst, 3 * i + 2, v)
    in
        rs_gen3(dst, src, so, w, i + 1)
    end

fun rs_gen4{nd,ns:nat}{so,w:nat | so + w <= ns; 4 * w <= nd}{i:nat | i <= w} .<w-i>. (
    dst: !BufN(nd),
    src: !BufN(ns),
    so: int(so),
    w: int(w),
    i: int(i)
): void =
    if i >= w then
        ()
    else let
        val v = bufn_get(src, so + i)
        val () = bufn_set(dst, 4 * i, v)
        val () = bufn_set(dst, 4 * i + 1, v)
        val () = bufn_set(dst, 4 * i + 2, v)
        val () = bufn_set(dst, 4 * i + 3, v)
    in
        rs_gen4(dst, src, so, w, i + 1)
    end

datatype ResampleKind =
      RsRow1
    | RsV2
    | RsH2
    | RsHv2
    | RsGen2
    | RsGen3
    | RsGen4
    | RsNone

fun resample_kind(hs: int, vs: int): ResampleKind =
    if ieq(hs, 1) andalso ieq(vs, 1) then
        RsRow1()
    else if ieq(hs, 1) andalso ieq(vs, 2) then
        RsV2()
    else if ieq(hs, 2) andalso ieq(vs, 1) then
        RsH2()
    else if ieq(hs, 2) andalso ieq(vs, 2) then
        RsHv2()
    else if ieq(hs, 1) then
        RsRow1()
    else if ieq(hs, 2) then
        RsGen2()
    else if ieq(hs, 3) then
        RsGen3()
    else if ieq(hs, 4) then
        RsGen4()
    else
        RsNone()

(* Source spans [no, no + w) and [fo, fo + w) and the destination span checked
   once. 0: written; 1: a source span does not fit its plane (nothing written);
   2: the destination or the sampling kind is unusable (reject). *)
fun resample_run{nd,nn:nat}{w:nat}(
    dst: !BufN(nd),
    srcn: !BufN(nn),
    no: int,
    fo: int,
    w: int(w),
    kind: ResampleKind
): int = let
    val n0 = airlock_int(no)
    val f0 = airlock_int(fo)
in
    if w = 0 then
        0
    else if n0 < 0 then
        1
    else if n0 + w > bufn_capacity(srcn) then
        1
    else
        case+ kind of
        | RsRow1() =>
            if w <= bufn_capacity(dst) then let
                val () = rs_row1(dst, srcn, n0, w, 0)
            in
                0
            end else
                2
        | RsGen2() =>
            if 2 * w <= bufn_capacity(dst) then let
                val () = rs_gen2(dst, srcn, n0, w, 0)
            in
                0
            end else
                2
        | RsGen3() =>
            if 3 * w <= bufn_capacity(dst) then let
                val () = rs_gen3(dst, srcn, n0, w, 0)
            in
                0
            end else
                2
        | RsGen4() =>
            if 4 * w <= bufn_capacity(dst) then let
                val () = rs_gen4(dst, srcn, n0, w, 0)
            in
                0
            end else
                2
        | RsH2() =>
            if 2 * w <= bufn_capacity(dst) then let
                val () = rs_h2(dst, srcn, n0, w)
            in
                0
            end else
                2
        | RsV2() =>
            if f0 < 0 then
                1
            else if f0 + w > bufn_capacity(srcn) then
                1
            else if w <= bufn_capacity(dst) then let
                val () = rs_v2(dst, srcn, n0, f0, w, 0)
            in
                0
            end else
                2
        | RsHv2() =>
            if f0 < 0 then
                1
            else if f0 + w > bufn_capacity(srcn) then
                1
            else if 2 * w <= bufn_capacity(dst) then let
                val () = rs_hv2(dst, srcn, n0, f0, w)
            in
                0
            end else
                2
        | RsNone() => 2
end

(* Gather: the w bytes at off of src into a zeroed scratch row; bytes outside
   src stay 0. The only place a source offset is tested per byte; reached only
   by rows that leave their plane. *)
fun gather_loop{nt,ns:nat}{tb,w:nat | tb + w <= nt}{i:nat | i <= w} .<w-i>. (
    tmp: !BufN(nt),
    tb: int(tb),
    src: !BufN(ns),
    off: int,
    w: int(w),
    i: int(i)
): void =
    if i >= w then
        ()
    else let
        val p = airlock_int(iadd(off, i))
        val () =
            if p >= 0 then (
                if p < bufn_capacity(src) then
                    bufn_set(tmp, tb + i, bufn_get(src, p))
                else
                    ()
            ) else
                ()
    in
        gather_loop(tmp, tb, src, off, w, i + 1)
    end

fun resample_gather{nd,ns:nat}{w:nat}(
    dst: !BufN(nd),
    src: !BufN(ns),
    noff: int,
    foff: int,
    ww: int(w),
    kind: ResampleKind
): bool = let
    val tmp = bufn_make(2 * ww + 1)
    val () = gather_loop(tmp, 0, src, noff, ww, 0)
    val () = gather_loop(tmp, ww, src, foff, ww, 0)
    val st = resample_run(dst, tmp, 0, ww, ww, kind)
    val () = bufn_free(tmp)
in
    ieq(st, 0)
end

fun resample_row_bn{nd,ns:nat}(
    dst: !BufN(nd),
    src: !BufN(ns),
    noff: int,
    foff: int,
    w: int,
    hs: int,
    vs: int
): bool = let
    val ww = airlock_int(w)
    val kind = resample_kind(hs, vs)
in
    if ww < 0 then
        false
    else let
        val st = resample_run(dst, src, noff, foff, ww, kind)
    in
        if st = 0 then
            true
        else if st = 1 then
            resample_gather(dst, src, noff, foff, ww, kind)
        else
            false
    end
end

typedef Rgb = @{
    r = int,
    g = int,
    b = int
}

(* YCbCr to clamped RGB; the caller stores the three channels. *)
fun ycbcr_rgb(y_val: int, cb_val: int, cr_val: int): Rgb = let
    val y_fixed = iadd(ishl(y_val, 20), ishl(1, 19))
    val cr = isub(cr_val, 128)
    val cb = isub(cb_val, 128)
    val r = ashr(iadd(y_fixed, imul(cr, YCBCR_R_CR)), 20)
    val g_cb = iand(imul(cb, YCBCR_G_CB), ishl(~1, 16))
    val g = ashr(iadd(y_fixed, iadd(imul(cr, YCBCR_G_CR), g_cb)), 20)
    val b = ashr(iadd(y_fixed, imul(cb, YCBCR_B_CB)), 20)
in
    @{r = clamp255(r), g = clamp255(g), b = clamp255(b)}
end

#endif
