#ifndef ANTHRACITE_STB_JPG_MARKERS_HATS
#define ANTHRACITE_STB_JPG_MARKERS_HATS

(* One frame component. hs and vs are the frame maxima over its factors; x and
   y are its sample counts, ceil(width / hs) and ceil(height / vs); w2 and h2
   are its plane stride and rows; plane_off is the plane's byte offset and also
   the word offset of its coefficient blocks (both are laid out alike). *)
typedef JpgComp = @{
    id = JpgByte,
    h = JpgFactor,
    v = JpgFactor,
    hs = JpgFactor,
    vs = JpgFactor,
    tq = JpgSel,
    x = JpgSide,
    y = JpgSide,
    w2 = JpgPlaneSide,
    h2 = JpgPlaneSide,
    plane_off = JpgPlaneOff
}

(* The decoder's header state: the frame (fixed by the SOF gate), the markers
   seen between segments, the entropy tables and DC predictor of each
   component, and the current scan (set by the SOS gate). *)
typedef JpgHeader = @{
    width = JpgSide,
    height = JpgSide,
    ncomp = JpgCount,
    progressive = int,
    hmax = JpgFactor,
    vmax = JpgFactor,
    mcu_x = JpgMcuCount,
    mcu_y = JpgMcuCount,
    plane_bytes = JpgPlaneOff,
    c0 = JpgComp,
    c1 = JpgComp,
    c2 = JpgComp,
    c3 = JpgComp,
    restart = JpgWord16,
    jfif = int,
    app14 = int,
    hd0 = JpgSel,
    hd1 = JpgSel,
    hd2 = JpgSel,
    hd3 = JpgSel,
    ha0 = JpgSel,
    ha1 = JpgSel,
    ha2 = JpgSel,
    ha3 = JpgSel,
    pred0 = int,
    pred1 = int,
    pred2 = int,
    pred3 = int,
    scan_n = JpgCount,
    spec_start = JpgByte,
    spec_end = JpgByte,
    succ_high = JpgNibble,
    succ_low = JpgNibble,
    order0 = JpgSel,
    order1 = JpgSel,
    order2 = JpgSel,
    order3 = JpgSel,
    decoded = int
}

fun jpg_comp_init(): JpgComp =
    @{id = 0, h = 1, v = 1, hs = 1, vs = 1, tq = 0, x = 1, y = 1, w2 = 8, h2 = 8, plane_off = 0}

(* The state before any marker: no frame yet (its fields are overwritten by the
   SOF gate before anything reads them), no Adobe transform. *)
fun jpg_header_init(): JpgHeader =
    @{
        width = 1,
        height = 1,
        ncomp = 1,
        progressive = 0,
        hmax = 1,
        vmax = 1,
        mcu_x = 1,
        mcu_y = 1,
        plane_bytes = 0,
        c0 = jpg_comp_init(),
        c1 = jpg_comp_init(),
        c2 = jpg_comp_init(),
        c3 = jpg_comp_init(),
        restart = 0,
        jfif = 0,
        app14 = JPG_ADOBE_UNKNOWN,
        hd0 = 0,
        hd1 = 0,
        hd2 = 0,
        hd3 = 0,
        ha0 = 0,
        ha1 = 0,
        ha2 = 0,
        ha3 = 0,
        pred0 = 0,
        pred1 = 0,
        pred2 = 0,
        pred3 = 0,
        scan_n = 1,
        spec_start = 0,
        spec_end = 0,
        succ_high = 0,
        succ_low = 0,
        order0 = 0,
        order1 = 0,
        order2 = 0,
        order3 = 0,
        decoded = 0
    }

fun jpg_comp{i:nat | i < 4}(hdr: &JpgHeader, i: int(i)): JpgComp =
    if i = 0 then
        hdr.c0
    else if i = 1 then
        hdr.c1
    else if i = 2 then
        hdr.c2
    else
        hdr.c3

fun jpg_comp_set{i:nat | i < 4}(hdr: &JpgHeader, i: int(i), cp: JpgComp): void =
    if i = 0 then
        hdr.c0 := cp
    else if i = 1 then
        hdr.c1 := cp
    else if i = 2 then
        hdr.c2 := cp
    else
        hdr.c3 := cp

fun jpg_hd{i:nat | i < 4}(hdr: &JpgHeader, i: int(i)): JpgSel =
    if i = 0 then
        hdr.hd0
    else if i = 1 then
        hdr.hd1
    else if i = 2 then
        hdr.hd2
    else
        hdr.hd3

fun jpg_ha{i:nat | i < 4}(hdr: &JpgHeader, i: int(i)): JpgSel =
    if i = 0 then
        hdr.ha0
    else if i = 1 then
        hdr.ha1
    else if i = 2 then
        hdr.ha2
    else
        hdr.ha3

fun jpg_tables_set{i:nat | i < 4}(hdr: &JpgHeader, i: int(i), hd: JpgSel, ha: JpgSel): void =
    if i = 0 then let
        val () = hdr.hd0 := hd
    in
        hdr.ha0 := ha
    end else if i = 1 then let
        val () = hdr.hd1 := hd
    in
        hdr.ha1 := ha
    end else if i = 2 then let
        val () = hdr.hd2 := hd
    in
        hdr.ha2 := ha
    end else let
        val () = hdr.hd3 := hd
    in
        hdr.ha3 := ha
    end

fun jpg_pred{i:nat | i < 4}(hdr: &JpgHeader, i: int(i)): int =
    if i = 0 then
        hdr.pred0
    else if i = 1 then
        hdr.pred1
    else if i = 2 then
        hdr.pred2
    else
        hdr.pred3

fun jpg_pred_set{i:nat | i < 4}(hdr: &JpgHeader, i: int(i), v: int): void =
    if i = 0 then
        hdr.pred0 := v
    else if i = 1 then
        hdr.pred1 := v
    else if i = 2 then
        hdr.pred2 := v
    else
        hdr.pred3 := v

fun jpg_preds_reset(hdr: &JpgHeader): void = let
    val () = hdr.pred0 := 0
    val () = hdr.pred1 := 0
    val () = hdr.pred2 := 0
in
    hdr.pred3 := 0
end

fun jpg_order{k:nat | k < 4}(hdr: &JpgHeader, k: int(k)): JpgSel =
    if k = 0 then
        hdr.order0
    else if k = 1 then
        hdr.order1
    else if k = 2 then
        hdr.order2
    else
        hdr.order3

fun jpg_order_set{k:nat | k < 4}(hdr: &JpgHeader, k: int(k), ci: JpgSel): void =
    if k = 0 then
        hdr.order0 := ci
    else if k = 1 then
        hdr.order1 := ci
    else if k = 2 then
        hdr.order2 := ci
    else
        hdr.order3 := ci

(* A marker payload starts two bytes after the stream position (the length
   word); every tag and field offset below is a few bytes past it. *)
stadef JPG_PAYLOAD_MAX = SZ_MAX + 65536

fun jpeg_is_jfif{c:nat}{p:nat | p <= JPG_PAYLOAD_MAX}(src: !BufN(c), offset: int(p)): bool =
    src_byte(src, offset) = char2int0('J')
        andalso src_byte(src, offset + 1) = char2int0('F')
        andalso src_byte(src, offset + 2) = char2int0('I')
        andalso src_byte(src, offset + 3) = char2int0('F')
        andalso src_byte(src, offset + 4) = 0

fun jpeg_is_adobe{c:nat}{p:nat | p <= JPG_PAYLOAD_MAX}(src: !BufN(c), offset: int(p)): bool =
    src_byte(src, offset) = char2int0('A')
        andalso src_byte(src, offset + 1) = char2int0('d')
        andalso src_byte(src, offset + 2) = char2int0('o')
        andalso src_byte(src, offset + 3) = char2int0('b')
        andalso src_byte(src, offset + 4) = char2int0('e')
        andalso src_byte(src, offset + 5) = 0

(* The segment gate of every marker with a length word: the segment [pos, pos +
   len) lies inside the input. *)
fun parse_color_marker{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader,
    marker: int
): bool = let
    val pos = bst.src_pos
    val length_bytes = be16_at(src, pos)
    val end_offset = pos + length_bytes
    val payload = pos + WORD16_BYTES
    val payload_bytes = length_bytes - WORD16_BYTES
in
    if length_bytes < WORD16_BYTES then
        false
    else if end_offset > nsrc then
        false
    else let
        val () =
            if ieq(marker, JPG_MARK_APP0)
                andalso payload_bytes >= JPG_JFIF_TAG_BYTES
                andalso jpeg_is_jfif(src, payload)
            then
                hdr.jfif := 1
            else
                ()
        val () =
            if ieq(marker, JPG_MARK_APP14)
                andalso payload_bytes >= JPG_ADOBE_PAYLOAD_BYTES
                andalso jpeg_is_adobe(src, payload)
            then
                hdr.app14 := src_byte(src, payload + JPG_ADOBE_TRANSFORM_OFFSET)
            else
                ()
        val () = bst.src_pos := end_offset
    in
        true
    end
end

fun get_marker{n:jpg_len}{c:nat}(src: !BufN(c), nsrc: int(n), bst: &JpgBits(n) >> _): int = let
    val pos = bst.src_pos
in
    if bst.marker <> JPG_MARK_NONE then let
        val m = bst.marker
        val () = bst.marker := JPG_MARK_NONE
    in
        m
    end else if pos >= nsrc then
        JPG_MARK_NONE
    else let
        val b = src_byte(src, pos)
        val () = bst.src_pos := pos + 1
    in
        if b <> 255 then
            JPG_MARK_NONE
        else let
            val res = skip_ff_bytes(src, nsrc, pos + 1)
            val () = bst.src_pos := res.pos
        in
            res.mark
        end
    end
end

(* A table is 64 entries of one or two bytes; the entry index is the measure.
   The returned cursor is between one and two bytes per remaining entry past p. *)
fun parse_dqt_entries
    {c:nat}
    {q,i,s:nat | i <= 64; s <= 1; q + 128 - 2 * i <= JPG_READ_MAX}
    .<64-i>.
(
    src: !BufN(c),
    p: int(q),
    dqt: !BufN(1024),
    t: int,
    sixteen: int(s),
    i: int(i)
): [r:int | q + 64 - i <= r; r <= q + 128 - 2 * i] int(r) =
    if i >= 64 then
        p
    else let
        val zig = dezigzag(i)
        val v =
            if sixteen > 0 then
                be16_at(src, p)
            else
                src_byte(src, p)
        val () = dequant_set(dqt, t, zig, v)
    in
        parse_dqt_entries(src, p + 1 + sixteen, dqt, t, sixteen, i + 1)
    end

(* Each table consumes at least 65 bytes, so the cursor strictly advances
   towards end_p; end_p - p is the measure. *)
fun parse_dqt_loop{c:nat}{n,p:nat | p <= n; n <= SZ_MAX} .<n-p>. (
    src: !BufN(c),
    p: int(p),
    end_p: int(n),
    dqt: !BufN(1024)
): bool =
    if p >= end_p then
        true
    else let
        val q = src_byte(src, p)
        val sixteen = q / 16
        val t = q % 16
    in
        if t > 3 then
            false
        else if sixteen > 1 then
            false
        else let
            val p2 = parse_dqt_entries(src, p + 1, dqt, t, sixteen, 0)
        in
            if p2 >= end_p then
                true
            else
                parse_dqt_loop(src, p2, end_p, dqt)
        end
    end

fun parse_dqt{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    dqt: !BufN(1024)
): bool = let
    val pos = bst.src_pos
    val len = be16_at(src, pos)
    val end_p = pos + len
in
    if len < WORD16_BYTES then
        false
    else if end_p > nsrc then
        false
    else let
        val ok = parse_dqt_loop(src, pos + WORD16_BYTES, end_p, dqt)
        val () = bst.src_pos := end_p
    in
        ok
    end
end

fun read_huff_values
    {c:nat}
    {t:nat | t < 8}
    {q,k,i:nat | i <= k; k <= 256; q + k - i <= JPG_READ_MAX}
    .<k-i>.
(
    src: !BufN(c),
    p: int(q),
    hs: &HuffSyms,
    slot: int(t),
    nsymbols: int(k),
    i: int(i)
): int(q + k - i) =
    if i >= nsymbols then
        p
    else let
        val () = huff_sym_put(hs, slot, i, src_byte(src, p))
    in
        read_huff_values(src, p + 1, hs, slot, nsymbols, i + 1)
    end

(* The cursor past one table: its 16 code counts and its values; ~1 when the
   table is refused (more than 256 codes). A DC table th goes to slot th, an
   AC table to slot 4 + th (with its fast AC table). *)
fun parse_dht_one{c:nat}{q:nat | q + 16 + 256 <= JPG_READ_MAX}{tc:nat | tc <= 1}(
    src: !BufN(c),
    p1: int(q),
    tc: int(tc),
    th: JpgSel,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab
): [r:int | r == ~1 || (q + 16 <= r && r <= q + 16 + 256)] int(r) = let
    val slot = 4 * tc + th
    val nsymbols = build_huffman_table(hf, hs, hl, slot, src, p1)
in
    if nsymbols < 0 then
        ~1
    else let
        val p3 = read_huff_values(src, p1 + 16, hs, slot, nsymbols, 0)
        val () =
            if tc = 1 then
                build_fast_ac(fac, hf, hs, th)
            else
                ()
    in
        p3
    end
end

(* Each table consumes at least 17 bytes: the cursor strictly advances. *)
fun parse_dht_loop{c:nat}{n,p:nat | p <= n; n <= SZ_MAX} .<n-p>. (
    src: !BufN(c),
    p: int(p),
    end_p: int(n),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab
): bool =
    if p >= end_p then
        true
    else let
        val q = src_byte(src, p)
        val tc = q / 16
        val th = q % 16
    in
        if tc > 1 then
            false
        else if th > 3 then
            false
        else let
            val p3 = parse_dht_one(src, p + 1, tc, th, hf, hs, hl, fac)
        in
            if p3 < 0 then
                false
            else if p3 >= end_p then
                true
            else
                parse_dht_loop(src, p3, end_p, hf, hs, hl, fac)
        end
    end

fun parse_dht{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab
): bool = let
    val pos = bst.src_pos
    val len = be16_at(src, pos)
    val end_p = pos + len
in
    if len < WORD16_BYTES then
        false
    else if end_p > nsrc then
        false
    else let
        val ok = parse_dht_loop(src, pos + WORD16_BYTES, end_p, hf, hs, hl, fac)
        val () = bst.src_pos := end_p
    in
        ok
    end
end

fun parse_dri{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader
): bool = let
    val pos = bst.src_pos
    val len = be16_at(src, pos)
in
    if len <> 4 then
        false
    else if pos + 4 > nsrc then
        false
    else let
        val () = hdr.restart := be16_at(src, pos + 2)
        val () = bst.src_pos := pos + 4
    in
        true
    end
end

(* m / f for two sampling factors when f divides m, else 0 (the frame is
   refused). A nonzero ratio also states f <= m. *)
fun factor_ratio{m,f:int | 1 <= m; m <= 4; 1 <= f; f <= 4}(
    m: int(m),
    f: int(f)
): [r:int | r == 0 || (1 <= r && r <= 4 && f <= m)] int(r) =
    if f = 1 then
        m
    else if f = 2 then
        (if m = 2 then 1 else if m = 4 then 2 else 0)
    else if f = 3 then
        (if m = 3 then 1 else 0)
    else if m = 4 then
        1
    else
        0

(* ceil(a / f) for a factor f: the samples of a component whose factor is f
   times smaller than the frame maximum (stb: ceil(a * h / h_max)). *)
fun ceil_by_factor{a:int | 1 <= a; a <= JPG_SIDE_MAX}{f:int | 1 <= f; f <= 4}(
    a: int(a),
    f: int(f)
): JpgSide =
    if f = 1 then
        a
    else if f = 2 then
        (a + 1) / 2
    else if f = 3 then
        (a + 2) / 3
    else
        (a + 3) / 4

(* The MCU bound of a side for the frame maximum m: count * 8 * m stays within
   JPG_PLANE_SIDE_MAX. *)
stadef MCU_FITS(m:int,k:int) =
    (m == 1 && k <= 1024) || (m == 2 && k <= 512) || (m == 3 && k <= 342) || (m == 4 && k <= 256)

(* ceil(a / (8 * m)): MCUs along a side of a samples. *)
fun mcu_count{a:int | 1 <= a; a <= JPG_SIDE_MAX}{m:int | 1 <= m; m <= 4}(
    a: int(a),
    m: int(m)
): [k:int | 1 <= k; MCU_FITS(m,k)] int(k) =
    if m = 1 then
        (a + 7) / 8
    else if m = 2 then
        (a + 15) / 16
    else if m = 3 then
        (a + 23) / 24
    else
        (a + 31) / 32

(* k MCUs of a component with factor f <= m: k * f * 8 samples. *)
fun plane_side{k,f,m:int | 1 <= k; 1 <= f; f <= m; m <= 4; MCU_FITS(m,k)}(
    k: int(k),
    f: int(f),
    m: int(m)
): JpgPlaneSide =
    if f = 1 then
        8 * k
    else if f = 2 then
        16 * k
    else if f = 3 then
        24 * k
    else
        32 * k

(* The component records of one SOF: identifier, factors in 1..4 and a
   quantization table below 4, read in order; anything else refuses the
   frame. The frame maxima of the factors are kept along. *)
fun parse_sof_comps{c:nat}{q,k,i:nat | i <= k; k <= 4; q + 3 * (k - i) <= JPG_READ_MAX} .<k-i>. (
    src: !BufN(c),
    p: int(q),
    hdr: &JpgHeader,
    ncomp: int(k),
    i: int(i),
    hmax: JpgFactor,
    vmax: JpgFactor
): bool =
    if i >= ncomp then let
        val () = hdr.hmax := hmax
        val () = hdr.vmax := vmax
    in
        true
    end else let
        val cid = src_byte(src, p)
        val hv = src_byte(src, p + 1)
        val tq = src_byte(src, p + 2)
        val ch = hv / 16
        val cv = hv % 16
    in
        if ch < 1 then
            false
        else if ch > JPG_MAX_SAMPLE_FACTOR then
            false
        else if cv < 1 then
            false
        else if cv > JPG_MAX_SAMPLE_FACTOR then
            false
        else if tq >= JPG_MAX_TABLES then
            false
        else let
            val () = jpg_comp_set(
                hdr,
                i,
                @{
                    id = cid,
                    h = ch,
                    v = cv,
                    hs = 1,
                    vs = 1,
                    tq = tq,
                    x = 1,
                    y = 1,
                    w2 = 8,
                    h2 = 8,
                    plane_off = 0
                }
            )
            val hm: JpgFactor = if ch > hmax then ch else hmax
            val vm: JpgFactor = if cv > vmax then cv else vmax
        in
            parse_sof_comps(src, p + 3, hdr, ncomp, i + 1, hm, vm)
        end
    end

(* Each component's factors divide the frame maxima (else the frame is
   refused); its sample counts, plane sides and plane offset follow. The planes
   are laid out one after another. *)
fun setup_comps
    {k,i:nat | i <= k; k <= 4}
    {hm,vm,mx,my:int |
        1 <= hm;
        hm <= 4;
        1 <= vm;
        vm <= 4;
        1 <= mx;
        MCU_FITS(hm,mx);
        1 <= my;
        MCU_FITS(vm,my)
    }
    {po:nat | po <= i * JPG_PLANE_MAX}
    .<k-i>.
(
    hdr: &JpgHeader,
    ncomp: int(k),
    i: int(i),
    w: JpgSide,
    h: JpgSide,
    hmax: int(hm),
    vmax: int(vm),
    mx: int(mx),
    my: int(my),
    poff: int(po)
): bool =
    if i >= ncomp then let
        val () = hdr.plane_bytes := poff
    in
        true
    end else let
        val cp = jpg_comp(hdr, i)
        val ch = cp.h
        val cv = cp.v
        val hs = factor_ratio(hmax, ch)
        val vs = factor_ratio(vmax, cv)
    in
        if hs = 0 then
            false
        else if vs = 0 then
            false
        else let
            val w2 = plane_side(mx, ch, hmax)
            val h2 = plane_side(my, cv, vmax)
            val (pf | size) = arith_mul_bounded{JPG_PLANE_SIDE_MAX,JPG_PLANE_SIDE_MAX}(w2, h2)
            prval () = arith_mul_nat_bound{JPG_PLANE_SIDE_MAX,JPG_PLANE_SIDE_MAX}(pf)
            val () = jpg_comp_set(
                hdr,
                i,
                @{
                    id = cp.id,
                    h = ch,
                    v = cv,
                    hs = hs,
                    vs = vs,
                    tq = cp.tq,
                    x = ceil_by_factor(w, hs),
                    y = ceil_by_factor(h, vs),
                    w2 = w2,
                    h2 = h2,
                    plane_off = poff
                }
            )
        in
            setup_comps(hdr, ncomp, i + 1, w, h, hmax, vmax, mx, my, poff + size)
        end
    end

(* The frame geometry: MCU counts from the factor maxima, then the
   components. *)
fun sof_setup(hdr: &JpgHeader, w: JpgSide, h: JpgSide): bool = let
    val hmax = hdr.hmax
    val vmax = hdr.vmax
    val mx = mcu_count(w, hmax)
    val my = mcu_count(h, vmax)
    val () = hdr.mcu_x := mx
    val () = hdr.mcu_y := my
in
    setup_comps(hdr, hdr.ncomp, 0, w, h, hmax, vmax, mx, my, 0)
end

(* A frame has 1 (gray), 3 or 4 components. *)
fun jpg_comp_count_ok{c:int}(c: int(c)): bool(c == 1 || c == 3 || c == 4) =
    if c = 1 then
        true
    else if c = 3 then
        true
    else
        c = 4

(* The frame header gate: sample precision 8, both sides in 1..8192, 1, 3 or 4
   components and a length word that matches the count, inside the input. *)
fun parse_sof{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader,
    prog: int
): bool = let
    val pos = bst.src_pos
    val len = be16_at(src, pos)
    val p = src_byte(src, pos + 2)
    val h = be16_at(src, pos + 3)
    val w = be16_at(src, pos + 5)
    val c = src_byte(src, pos + 7)
in
    if p <> 8 then
        false
    else if w <= 0 then
        false
    else if h <= 0 then
        false
    else if w > JPG_MAX_DIM_PIXELS then
        false
    else if h > JPG_MAX_DIM_PIXELS then
        false
    else if not(jpg_comp_count_ok(c)) then
        false
    else if len <> 8 + 3 * c then
        false
    else if pos + len > nsrc then
        false
    else let
        val () = hdr.width := w
        val () = hdr.height := h
        val () = hdr.ncomp := c
        val () = hdr.progressive := prog
        val ok = parse_sof_comps(src, pos + 8, hdr, c, 0, 1, 1)
        val () = bst.src_pos := pos + len
    in
        if ok then sof_setup(hdr, w, h) else false
    end
end

fun find_comp_loop{k,i:nat | i <= k; k <= 4} .<k-i>. (
    hdr: &JpgHeader,
    ncomp: int(k),
    cid: int,
    i: int(i)
): [r:int | ~1 <= r; r < k] int(r) =
    if i >= ncomp then
        ~1
    else if ieq((jpg_comp(hdr, i)).id, cid) then
        i
    else
        find_comp_loop(hdr, ncomp, cid, i + 1)

(* The scan's component records: a component of the frame and two entropy
   tables below 4, read in order; anything else refuses the scan. *)
fun parse_sos_comps
    {c:nat}
    {q,k,ns,i:nat | i <= ns; ns <= 4; k <= 4; q + 2 * (ns - i) <= JPG_READ_MAX}
    .<ns-i>.
(src: !BufN(c), p: int(q), hdr: &JpgHeader, ncomp: int(k), ns: int(ns), i: int(i)): bool =
    if i >= ns then
        true
    else let
        val cid = src_byte(src, p)
        val tables = src_byte(src, p + 1)
        val which = find_comp_loop(hdr, ncomp, cid, 0)
        val hd = tables / 16
        val ha = tables % 16
    in
        if which < 0 then
            false
        else if hd >= JPG_MAX_TABLES then
            false
        else if ha >= JPG_MAX_TABLES then
            false
        else let
            val () = jpg_tables_set(hdr, which, hd, ha)
            val () = jpg_order_set(hdr, i, which)
        in
            parse_sos_comps(src, p + 2, hdr, ncomp, ns, i + 1)
        end
    end

(* The spectral selection and successive approximation bytes at p_spec; the
   stream moves to the end of the segment (checked by parse_sos). *)
fun sos_init_scan{n:nat}{c:nat}{q:nat | q + 2 <= JPG_READ_MAX}{e:nat | e <= n}(
    src: !BufN(c),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader,
    p_spec: int(q),
    seg_end: int(e)
): void = let
    val aa = src_byte(src, p_spec + 2)
    val () = hdr.spec_start := src_byte(src, p_spec)
    val () = hdr.spec_end := src_byte(src, p_spec + 1)
    val () = hdr.succ_high := aa / 16
    val () = hdr.succ_low := aa % 16
    val () = bst.src_pos := seg_end
    val () = bst.code_buf := 0u
    val () = bst.code_bits := 0
    val () = bst.nomore := 0
    val () = bst.marker := JPG_MARK_NONE
in
end

fun jpeg_scan_parameters_valid(hdr: &JpgHeader): bool = let
    val start = hdr.spec_start
    val finish = hdr.spec_end
    val high = hdr.succ_high
    val low = hdr.succ_low
in
    if ieq(hdr.progressive, 0) then
        start = 0 andalso high = 0 andalso low = 0
    else
        start <= JPG_DCT_BLOCK_SIZE - 1
            andalso finish <= JPG_DCT_BLOCK_SIZE - 1
            andalso start <= finish
            andalso high <= JPG_MAX_SUCCESSIVE_BITS
            andalso low <= JPG_MAX_SUCCESSIVE_BITS
            andalso (high = 0 orelse high = low + 1)
            andalso (if start = 0 then finish = 0 else hdr.scan_n = 1)
end

(* The scan header gate: 1..4 components (at most the frame's), a length word
   that matches the count, inside the input. *)
fun parse_sos{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader
): bool = let
    val pos = bst.src_pos
    val len = be16_at(src, pos)
    val ns = src_byte(src, pos + 2)
    val ncomp = hdr.ncomp
in
    if ns < 1 then
        false
    else if ns > 4 then
        false
    else if ns > ncomp then
        false
    else if len <> 6 + 2 * ns then
        false
    else if pos + len > nsrc then
        false
    else let
        val () = hdr.scan_n := ns
        val ok = parse_sos_comps(src, pos + 3, hdr, ncomp, ns, 0)
    in
        if not(ok) then
            false
        else let
            val () = sos_init_scan{n}(src, bst, hdr, pos + 3 + 2 * ns, pos + len)
        in
            jpeg_scan_parameters_valid(hdr)
        end
    end
end

fun skip_marker_segment{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
): bool = let
    val pos = bst.src_pos
    val len = be16_at(src, pos)
    val next_p = pos + len
in
    if len < WORD16_BYTES then
        false
    else if next_p > nsrc then
        false
    else let
        val () = bst.src_pos := next_p
    in
        true
    end
end

#endif
