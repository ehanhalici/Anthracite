#ifndef ANTHRACITE_STB_JPG_RESAMPLE_HATS
#define ANTHRACITE_STB_JPG_RESAMPLE_HATS

macdef YCBCR_R_CR = 1470208
macdef YCBCR_G_CR = ~748800
macdef YCBCR_G_CB = ~360960
macdef YCBCR_B_CB = 1858048

fn div4{x:nat | x < 1024}(x: int(x)):<> JpgByte = x / 4

fn div16{x:nat | x < 4096}(x: int(x)):<> JpgByte = x / 16

(* x and y are samples (0..255): their product is a natural below 65026, so t + t / 256 fits an
   int by type. *)
fn blinn_8x8(x: JpgByte, y: JpgByte):<> JpgByte = let
    val (pf | xy) = arith_mul_bounded{255,255}(x, y)
    prval () = arith_mul_nat_bound{255,255}(pf)
    val t = xy + 128
in
    (t + t / 256) / 256
end

(* A tap sum of the 3:1 filters: 3 * near + far, at most 3 * 255 + 255. *)
typedef JpgTap = [t:nat | t <= 1020] int(t)

(* Row resampling works on local BufN views. Sources are the component plane
   (read at near/far row offsets taken from the frame header) and the line
   buffer is the destination. Each routine requires its source spans and its
   destination span as proven constraints; resample_try_row checks them once per
   row. A source span that does not fit the plane is gathered into a zeroed
   scratch row first (bytes outside the plane read as 0, as buf_get_or_zero
   did), so the result is the same for truncated or oddly sampled frames. *)
fun rs_row1
    {nd,ns:nat | nd <= SZ_MAX; ns <= SZ_MAX}
    {so,w:nat | so + w <= ns; w <= nd}
    {i:nat | i <= w}
    .<w-i>.
(dst: !BufN(nd), src: !BufN(ns), so: int(so), w: int(w), i: int(i)):<!wrt> void =
    if i >= w then
        ()
    else let
        val () = bufn_set(dst, i, bufn_get(src, so + i))
    in
        rs_row1(dst, src, so, w, i + 1)
    end

fun rs_v2
    {nd,nn:nat | nd <= SZ_MAX; nn <= SZ_MAX}
    {no,fo,w:nat | no + w <= nn; fo + w <= nn; w <= nd}
    {i:nat | i <= w}
    .<w-i>.
(dst: !BufN(nd), src: !BufN(nn), no: int(no), fo: int(fo), w: int(w), i: int(i)):<!ntm,!wrt> void =
    if i >= w then
        ()
    else let
        val n = bufn_get(src, no + i)
        val f = bufn_get(src, fo + i)
        val () = bufn_set(dst, i, div4(3 * n + f + 2))
    in
        rs_v2(dst, src, no, fo, w, i + 1)
    end

fun rs_h2_mid
    {nd,ns:nat | nd <= SZ_MAX; ns <= SZ_MAX}
    {so,w:nat | w >= 2; so + w <= ns; 2 * w <= nd}
    {i:int | 1 <= i; i <= w - 1}
    .<w-1-i>.
(dst: !BufN(nd), src: !BufN(ns), so: int(so), w: int(w), i: int(i)):<!ntm,!wrt> void =
    if i >= w - 1 then
        ()
    else let
        val in_cur = bufn_get(src, so + i)
        val in_prv = bufn_get(src, so + i - 1)
        val in_nxt = bufn_get(src, so + i + 1)
        val n = 3 * in_cur + 2
        val () = bufn_set(dst, 2 * i, div4(n + in_prv))
        val () = bufn_set(dst, 2 * i + 1, div4(n + in_nxt))
    in
        rs_h2_mid(dst, src, so, w, i + 1)
    end

fun rs_h2{nd,ns:nat | nd <= SZ_MAX; ns <= SZ_MAX}{so,w:nat | w >= 1; so + w <= ns; 2 * w <= nd}(
    dst: !BufN(nd),
    src: !BufN(ns),
    so: int(so),
    w: int(w)
):<!ntm,!wrt> void =
    if w >= 2 then let
        val v0 = bufn_get(src, so)
        val v1 = bufn_get(src, so + 1)
        val () = bufn_set(dst, 0, v0)
        val () = bufn_set(dst, 1, div4(3 * v0 + v1 + 2))
        val () = rs_h2_mid(dst, src, so, w, 1)
        val vn2 = bufn_get(src, so + w - 2)
        val vn1 = bufn_get(src, so + w - 1)
        val () = bufn_set(dst, 2 * w - 2, div4(3 * vn2 + vn1 + 2))
    in
        bufn_set(dst, 2 * w - 1, vn1)
    end else let
        val v = bufn_get(src, so)
        val () = bufn_set(dst, 0, v)
    in
        bufn_set(dst, 1, v)
    end

fun rs_hv2_mid
    {nd,nn:nat | nd <= SZ_MAX; nn <= SZ_MAX}
    {no,fo,w:nat | w >= 2; no + w <= nn; fo + w <= nn; 2 * w <= nd}
    {i:int | 1 <= i; i <= w}
    .<w-i>.
(
    dst: !BufN(nd),
    src: !BufN(nn),
    no: int(no),
    fo: int(fo),
    w: int(w),
    t_prev: JpgTap,
    i: int(i)
):<!ntm,!wrt> JpgTap =
    if i >= w then
        t_prev
    else let
        val n = bufn_get(src, no + i)
        val f = bufn_get(src, fo + i)
        val t_cur = 3 * n + f
        val () = bufn_set(dst, 2 * i - 1, div16(3 * t_prev + t_cur + 8))
        val () = bufn_set(dst, 2 * i, div16(3 * t_cur + t_prev + 8))
    in
        rs_hv2_mid(dst, src, no, fo, w, t_cur, i + 1)
    end

fun rs_hv2
    {nd,nn:nat | nd <= SZ_MAX; nn <= SZ_MAX}
    {no,fo,w:nat | w >= 1; no + w <= nn; fo + w <= nn; 2 * w <= nd}
(dst: !BufN(nd), src: !BufN(nn), no: int(no), fo: int(fo), w: int(w)):<!ntm,!wrt> void =
    if w >= 2 then let
        val n0 = bufn_get(src, no)
        val f0 = bufn_get(src, fo)
        val t1 = 3 * n0 + f0
        val () = bufn_set(dst, 0, div4(t1 + 2))
        val t_last = rs_hv2_mid(dst, src, no, fo, w, t1, 1)
    in
        bufn_set(dst, 2 * w - 1, div4(t_last + 2))
    end else let
        val n = bufn_get(src, no)
        val f = bufn_get(src, fo)
        val v = div4(3 * n + f + 2)
        val () = bufn_set(dst, 0, v)
    in
        bufn_set(dst, 1, v)
    end

(* Nearest-neighbour replication by a literal factor k (2, 3 or 4). *)
fun rs_gen2
    {nd,ns:nat | nd <= SZ_MAX; ns <= SZ_MAX}
    {so,w:nat | so + w <= ns; 2 * w <= nd}
    {i:nat | i <= w}
    .<w-i>.
(dst: !BufN(nd), src: !BufN(ns), so: int(so), w: int(w), i: int(i)):<!wrt> void =
    if i >= w then
        ()
    else let
        val v = bufn_get(src, so + i)
        val () = bufn_set(dst, 2 * i, v)
        val () = bufn_set(dst, 2 * i + 1, v)
    in
        rs_gen2(dst, src, so, w, i + 1)
    end

fun rs_gen3
    {nd,ns:nat | nd <= SZ_MAX; ns <= SZ_MAX}
    {so,w:nat | so + w <= ns; 3 * w <= nd}
    {i:nat | i <= w}
    .<w-i>.
(dst: !BufN(nd), src: !BufN(ns), so: int(so), w: int(w), i: int(i)):<!wrt> void =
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

fun rs_gen4
    {nd,ns:nat | nd <= SZ_MAX; ns <= SZ_MAX}
    {so,w:nat | so + w <= ns; 4 * w <= nd}
    {i:nat | i <= w}
    .<w-i>.
(dst: !BufN(nd), src: !BufN(ns), so: int(so), w: int(w), i: int(i)):<!wrt> void =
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

fn resample_kind(hs: JpgFactor, vs: JpgFactor):<> ResampleKind =
    if hs = 1 then
        (if vs = 2 then RsV2() else RsRow1())
    else if hs = 2 then (
        if vs = 1 then
            RsH2()
        else if vs = 2 then
            RsHv2()
        else
            RsGen2()
    ) else if hs = 3 then
        RsGen3()
    else
        RsGen4()

(* Source spans [no, no + w) and [fo, fo + w) and the destination span checked
   once. *)
datatype ResampleRun =
    | RunWritten of () (* the row is written *)
    | RunSourceShort of () (* a source span does not fit its plane (nothing written) *)
    | RunTargetShort of () (* the destination is too short (reject) *)

fun resample_run
    {nd,nn:nat}
    {no,fo:nat | no <= JPG_ROW_OFF_MAX; fo <= JPG_ROW_OFF_MAX}
    {w:nat | w <= JPG_SIDE_MAX}
(
    dst: !BufN(nd),
    srcn: !BufN(nn),
    no: int(no),
    fo: int(fo),
    w: int(w),
    kind: ResampleKind
):<!ntm,!wrt> ResampleRun = let
    val ns = bufn_capacity(srcn)
    val nd = bufn_capacity(dst)
in
    if w = 0 then
        RunWritten()
    else if no + w > ns then
        RunSourceShort()
    else
        case+ kind of
        | RsRow1() =>
            if w <= nd then let
                val () = rs_row1(dst, srcn, no, w, 0)
            in
                RunWritten()
            end else
                RunTargetShort()
        | RsGen2() =>
            if 2 * w <= nd then let
                val () = rs_gen2(dst, srcn, no, w, 0)
            in
                RunWritten()
            end else
                RunTargetShort()
        | RsGen3() =>
            if 3 * w <= nd then let
                val () = rs_gen3(dst, srcn, no, w, 0)
            in
                RunWritten()
            end else
                RunTargetShort()
        | RsGen4() =>
            if 4 * w <= nd then let
                val () = rs_gen4(dst, srcn, no, w, 0)
            in
                RunWritten()
            end else
                RunTargetShort()
        | RsH2() =>
            if 2 * w <= nd then let
                val () = rs_h2(dst, srcn, no, w)
            in
                RunWritten()
            end else
                RunTargetShort()
        | RsV2() =>
            if fo + w > ns then
                RunSourceShort()
            else if w <= nd then let
                val () = rs_v2(dst, srcn, no, fo, w, 0)
            in
                RunWritten()
            end else
                RunTargetShort()
        | RsHv2() =>
            if fo + w > ns then
                RunSourceShort()
            else if 2 * w <= nd then let
                val () = rs_hv2(dst, srcn, no, fo, w)
            in
                RunWritten()
            end else
                RunTargetShort()
end

(* Gather: the m bytes at off of src into the zeroed scratch row at tb; the
   bytes past them stay 0. The caller proves that the m source bytes exist. *)
fun gather_loop
    {nt,ns:nat}
    {tb,m:nat | tb + m <= nt; nt <= SZ_MAX}
    {o:nat | o <= JPG_ROW_OFF_MAX; o + m <= ns; m <= JPG_SIDE_MAX}
    {i:nat | i <= m}
    .<m-i>.
(tmp: !BufN(nt), tb: int(tb), src: !BufN(ns), off: int(o), m: int(m), i: int(i)):<!wrt> void =
    if i >= m then
        ()
    else let
        val () = bufn_set(tmp, tb + i, bufn_get(src, off + i))
    in
        gather_loop(tmp, tb, src, off, m, i + 1)
    end

(* The w bytes at off of src, those past its end read as 0: the row is copied up
   to the end of src once, not tested byte by byte. *)
fun gather_row
    {nt,ns:nat}
    {tb,w:nat | tb + w <= nt; nt <= SZ_MAX; w <= JPG_SIDE_MAX}
    {o:nat | o <= JPG_ROW_OFF_MAX}
(
    tmp: !BufN(nt),
    tb: int(tb),
    src: !BufN(ns),
    off: int(o),
    w: int(w),
    ns: int(ns)
):<!ntm,!wrt> void =
    if off >= ns then
        ()
    else let
        val room = ns - off
    in
        if room >= w then
            gather_loop(tmp, tb, src, off, w, 0)
        else
            gather_loop(tmp, tb, src, off, room, 0)
    end

fun resample_gather
    {nd,ns:nat}
    {no,fo:nat | no <= JPG_ROW_OFF_MAX; fo <= JPG_ROW_OFF_MAX}
    {w:nat | w <= JPG_SIDE_MAX}
(
    dst: !BufN(nd),
    src: !BufN(ns),
    noff: int(no),
    foff: int(fo),
    ww: int(w),
    kind: ResampleKind
):<1> bool = let
    val tmp = bufn_make(2 * ww + 1)
    val cap = bufn_capacity(src)
    val () = gather_row(tmp, 0, src, noff, ww, cap)
    val () = gather_row(tmp, ww, src, foff, ww, cap)
    val st = resample_run(dst, tmp, 0, ww, ww, kind)
    val () = bufn_free(tmp)
in
    case+ st of
    | RunWritten() => true
    | RunSourceShort() => false
    | RunTargetShort() => false
end

fun resample_row_bn{nd,ns:nat}(
    dst: !BufN(nd),
    src: !BufN(ns),
    noff: JpgRowOff,
    foff: JpgRowOff,
    w: JpgSide,
    hs: JpgFactor,
    vs: JpgFactor
):<1> bool = let
    val kind = resample_kind(hs, vs)
in
    case+ resample_run(dst, src, noff, foff, w, kind) of
    | RunWritten() => true
    | RunSourceShort() => resample_gather(dst, src, noff, foff, w, kind)
    | RunTargetShort() => false
end

typedef Rgb = @{
    r = JpgByte,
    g = JpgByte,
    b = JpgByte
}

(* The 20-bit fixed-point value s as a sample: s >> 20 saturated to 0..255. A negative s
   shifts to a negative sample, and s >= 2^28 to one above 255; in between the shift is the
   division of a natural. *)
fn clamp_fixed20{s:int}(s: int(s)):<> JpgByte =
    if s < 0 then
        0
    else if s >= 268435456 then
        255
    else
        s / 1048576

(* The green term cb * G_CB with its low 16 bits cleared (the stb_image fixed-point
   rounding). |cb * G_CB| is below 2^26, so biased by 2^26 it is a natural whose
   remainder by 65536 is its low 16 bits. *)
fn ycbcr_green_cb{c:int | ~128 <= c; c <= 127}(
    cb: int(c)
):<> [g:int | ~46000000 <= g; g <= 46300000] int(g) = let
    val u = cb * YCBCR_G_CB
    val low = (u + 67108864) % 65536
in
    u - low
end

(* YCbCr to clamped RGB; the caller stores the three channels. *)
fn ycbcr_rgb(y_val: JpgByte, cb_val: JpgByte, cr_val: JpgByte):<> Rgb = let
    val y_fixed = y_val * 1048576 + 524288
    val cr = cr_val - 128
    val cb = cb_val - 128
    val r = y_fixed + cr * YCBCR_R_CR
    val g_cb = ycbcr_green_cb(cb)
    val g = y_fixed + (cr * YCBCR_G_CR + g_cb)
    val b = y_fixed + cb * YCBCR_B_CB
in
    @{r = clamp_fixed20(r), g = clamp_fixed20(g), b = clamp_fixed20(b)}
end

#endif
