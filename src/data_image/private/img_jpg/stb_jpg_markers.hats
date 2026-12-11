#ifndef ANTHRACITE_STB_JPG_MARKERS_HATS
#define ANTHRACITE_STB_JPG_MARKERS_HATS

(* A frame component as its SOF record states it: identifier, sampling
   factors and quantization table. The SOF gate keeps it until the frame
   maxima of the factors are known. *)
typedef JpgRaw = @{
    id = JpgByte,
    h = JpgFactor,
    v = JpgFactor,
    tq = JpgSel
}

(* One component of a frame of mx x my MCUs whose planes take pb bytes. h and
   v are its factors, hs and vs the frame maxima over them; x and y are its
   sample counts, ceil(width / hs) and ceil(height / vs). Its plane is whole
   MCUs: bw x bh blocks of 8x8 samples (bw = mx * h, bh = my * v), w2 = 8 * bw
   bytes per row and h2 = 8 * bh rows, from byte plane_off of the planes
   buffer, which is also the word offset of its coefficient blocks (both are
   laid out alike). The plane ends inside the pb bytes and covers the
   samples. *)
typedef JpgComp(mx:int,my:int,pb:int) = [h:int | 1 <= h; h <= 4] [v:int | 1 <= v; v <= 4] [bw:int |
    bw == mx * h;
    1 <= bw;
    bw <= JPG_PLANE_BLOCKS
] [bh:int | bh == my * v; 1 <= bh; bh <= JPG_PLANE_BLOCKS] [po:nat |
    po + 64 * bw * bh <= pb;
    po + 64 <= pb
] [x:int | 1 <= x; x <= 8 * bw; x <= JPG_SIDE_MAX] [y:int |
    1 <= y;
    y <= 8 * bh;
    y <= JPG_SIDE_MAX
] @{
    id = JpgByte,
    h = int(h),
    v = int(v),
    hs = JpgFactor,
    vs = JpgFactor,
    tq = JpgSel,
    x = int(x),
    y = int(y),
    bw = int(bw),
    bh = int(bh),
    w2 = int(8 * bw),
    h2 = int(8 * bh),
    plane_off = int(po)
}

(* The decoder's header state: the frame (fixed by the SOF gate, which sets
   the indices), the markers seen between segments, the entropy tables and DC
   predictor of each component, and the current scan (set by the SOS gate). *)
typedef JpgHeader(mx:int,my:int,pb:int) = @{
    width = JpgSide,
    height = JpgSide,
    ncomp = JpgCount,
    progressive = int,
    hmax = JpgFactor,
    vmax = JpgFactor,
    mcu_x = int(mx),
    mcu_y = int(my),
    plane_bytes = int(pb),
    c0 = JpgComp(mx, my, pb),
    c1 = JpgComp(mx, my, pb),
    c2 = JpgComp(mx, my, pb),
    c3 = JpgComp(mx, my, pb),
    r0 = JpgRaw,
    r1 = JpgRaw,
    r2 = JpgRaw,
    r3 = JpgRaw,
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
    pred0 = JpgDiff,
    pred1 = JpgDiff,
    pred2 = JpgDiff,
    pred3 = JpgDiff,
    scan_n = JpgCount,
    spec_start = JpgByte,
    spec_end = JpgByte,
    succ_high = JpgNibble,
    succ_low = JpgNibble,
    succ_bit = JpgSuccBit,
    order0 = JpgSel,
    order1 = JpgSel,
    order2 = JpgSel,
    order3 = JpgSel,
    decoded = int
}

(* A header whose frame is not known statically: the decoder's variable. *)
typedef JpgHeaderAny =
    [mx,my,pb:int |
        1 <= mx;
        mx <= JPG_MCU_MAX;
        1 <= my;
        my <= JPG_MCU_MAX;
        64 <= pb;
        pb <= JPG_PLANES_MAX
    ] JpgHeader(mx, my, pb)

fun jpg_comp_init(): JpgComp(1, 1, 64) =
    @{
        id = 0,
        h = 1,
        v = 1,
        hs = 1,
        vs = 1,
        tq = 0,
        x = 1,
        y = 1,
        bw = 1,
        bh = 1,
        w2 = 8,
        h2 = 8,
        plane_off = 0
    }

fun jpg_raw_init(): JpgRaw = @{id = 0, h = 1, v = 1, tq = 0}

(* The state before any marker: no frame yet (its fields are overwritten by the
   SOF gate before anything reads them), no Adobe transform. *)
fun jpg_header_init(): JpgHeader(1, 1, 64) =
    @{
        width = 1,
        height = 1,
        ncomp = 1,
        progressive = 0,
        hmax = 1,
        vmax = 1,
        mcu_x = 1,
        mcu_y = 1,
        plane_bytes = 64,
        c0 = jpg_comp_init(),
        c1 = jpg_comp_init(),
        c2 = jpg_comp_init(),
        c3 = jpg_comp_init(),
        r0 = jpg_raw_init(),
        r1 = jpg_raw_init(),
        r2 = jpg_raw_init(),
        r3 = jpg_raw_init(),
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
        succ_bit = 1,
        order0 = 0,
        order1 = 0,
        order2 = 0,
        order3 = 0,
        decoded = 0
    }

fun jpg_comp{gx,gy:jpg_mcu}{gb:jpg_pb}{i:nat | i < 4}(
    hdr: &JpgHeader(gx, gy, gb),
    i: int(i)
): JpgComp(gx, gy, gb) =
    if i = 0 then
        hdr.c0
    else if i = 1 then
        hdr.c1
    else if i = 2 then
        hdr.c2
    else
        hdr.c3

fun jpg_raw{gx,gy:jpg_mcu}{gb:jpg_pb}{i:nat | i < 4}(
    hdr: &JpgHeader(gx, gy, gb),
    i: int(i)
): JpgRaw =
    if i = 0 then
        hdr.r0
    else if i = 1 then
        hdr.r1
    else if i = 2 then
        hdr.r2
    else
        hdr.r3

fun jpg_raw_set{gx,gy:jpg_mcu}{gb:jpg_pb}{i:nat | i < 4}(
    hdr: &JpgHeader(gx, gy, gb),
    i: int(i),
    r: JpgRaw
): void =
    if i = 0 then
        hdr.r0 := r
    else if i = 1 then
        hdr.r1 := r
    else if i = 2 then
        hdr.r2 := r
    else
        hdr.r3 := r

fun jpg_hd{gx,gy:jpg_mcu}{gb:jpg_pb}{i:nat | i < 4}(
    hdr: &JpgHeader(gx, gy, gb),
    i: int(i)
): JpgSel =
    if i = 0 then
        hdr.hd0
    else if i = 1 then
        hdr.hd1
    else if i = 2 then
        hdr.hd2
    else
        hdr.hd3

fun jpg_ha{gx,gy:jpg_mcu}{gb:jpg_pb}{i:nat | i < 4}(
    hdr: &JpgHeader(gx, gy, gb),
    i: int(i)
): JpgSel =
    if i = 0 then
        hdr.ha0
    else if i = 1 then
        hdr.ha1
    else if i = 2 then
        hdr.ha2
    else
        hdr.ha3

fun jpg_tables_set{gx,gy:jpg_mcu}{gb:jpg_pb}{i:nat | i < 4}(
    hdr: &JpgHeader(gx, gy, gb),
    i: int(i),
    hd: JpgSel,
    ha: JpgSel
): void =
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

fun jpg_pred{gx,gy:jpg_mcu}{gb:jpg_pb}{i:nat | i < 4}(
    hdr: &JpgHeader(gx, gy, gb),
    i: int(i)
): JpgDiff =
    if i = 0 then
        hdr.pred0
    else if i = 1 then
        hdr.pred1
    else if i = 2 then
        hdr.pred2
    else
        hdr.pred3

fun jpg_pred_set{gx,gy:jpg_mcu}{gb:jpg_pb}{i:nat | i < 4}(
    hdr: &JpgHeader(gx, gy, gb),
    i: int(i),
    v: JpgDiff
): void =
    if i = 0 then
        hdr.pred0 := v
    else if i = 1 then
        hdr.pred1 := v
    else if i = 2 then
        hdr.pred2 := v
    else
        hdr.pred3 := v

fun jpg_preds_reset{gx,gy:jpg_mcu}{gb:jpg_pb}(hdr: &JpgHeader(gx, gy, gb)): void = let
    val () = hdr.pred0 := 0
    val () = hdr.pred1 := 0
    val () = hdr.pred2 := 0
in
    hdr.pred3 := 0
end

fun jpg_order{gx,gy:jpg_mcu}{gb:jpg_pb}{k:nat | k < 4}(
    hdr: &JpgHeader(gx, gy, gb),
    k: int(k)
): JpgSel =
    if k = 0 then
        hdr.order0
    else if k = 1 then
        hdr.order1
    else if k = 2 then
        hdr.order2
    else
        hdr.order3

fun jpg_order_set{gx,gy:jpg_mcu}{gb:jpg_pb}{k:nat | k < 4}(
    hdr: &JpgHeader(gx, gy, gb),
    k: int(k),
    ci: JpgSel
): void =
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
    byte_or_zero(src, offset) = char2int0('J')
        andalso byte_or_zero(src, offset + 1) = char2int0('F')
        andalso byte_or_zero(src, offset + 2) = char2int0('I')
        andalso byte_or_zero(src, offset + 3) = char2int0('F')
        andalso byte_or_zero(src, offset + 4) = 0

fun jpeg_is_adobe{c:nat}{p:nat | p <= JPG_PAYLOAD_MAX}(src: !BufN(c), offset: int(p)): bool =
    byte_or_zero(src, offset) = char2int0('A')
        andalso byte_or_zero(src, offset + 1) = char2int0('d')
        andalso byte_or_zero(src, offset + 2) = char2int0('o')
        andalso byte_or_zero(src, offset + 3) = char2int0('b')
        andalso byte_or_zero(src, offset + 4) = char2int0('e')
        andalso byte_or_zero(src, offset + 5) = 0

(* The segment gate of every marker with a length word: the segment [pos, pos +
   len) lies inside the input. *)
fun parse_color_marker{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader(gx, gy, gb),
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
                hdr.app14 := byte_or_zero(src, payload + JPG_ADOBE_TRANSFORM_OFFSET)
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
        val b = byte_or_zero(src, pos)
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
    dqt: &JpgQuantTab,
    t: JpgSel,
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
                byte_or_zero(src, p)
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
    dqt: &JpgQuantTab
): bool =
    if p >= end_p then
        true
    else let
        val q = byte_or_zero(src, p)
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
    dqt: &JpgQuantTab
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
        val () = huff_sym_put(hs, slot, i, byte_or_zero(src, p))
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
        val q = byte_or_zero(src, p)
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

fun parse_dri{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader(gx, gy, gb)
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
): [r:int | r == 0 || (1 <= r && r <= 4 && f <= m && FACTOR_RATIO(m,f,r))] int(r) =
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
): [x:int | 1 <= x; x <= JPG_SIDE_MAX; CEIL_BY(a,f,x)] int(x) =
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
): [k:int | 1 <= k; MCU_FITS(m,k); MCU_COVERS(m,k,a)] int(k) =
    if m = 1 then
        (a + 7) / 8
    else if m = 2 then
        (a + 15) / 16
    else if m = 3 then
        (a + 23) / 24
    else
        (a + 31) / 32

(* One side of a component plane: k MCUs of a component with factor f whose
   frame maximum is m = f * s are b = k * f blocks, and they cover the
   ceil(a / s) samples of the side. *)
fun side_geom
    {a:int | 1 <= a; a <= JPG_SIDE_MAX}
    {m:int | 1 <= m; m <= 4}
    {k:int | 1 <= k; MCU_FITS(m,k); MCU_COVERS(m,k,a)}
    {f,s:int | 1 <= f; f <= 4; FACTOR_RATIO(m,f,s)}
(a: int(a), k: int(k), f: int(f), s: int(s)): [x,b:int |
    b == k * f;
    1 <= b;
    b <= JPG_PLANE_BLOCKS;
    1 <= x;
    x <= 8 * b;
    x <= JPG_SIDE_MAX
] (int(x), int(b)) = let
    val x = ceil_by_factor(a, s)
    val (pf | b) = arith_mul_bounded{JPG_MCU_MAX,4}(k, f)
    prval () = mul_elim(pf)
    prval () = mul_small{k,f}()
in
    (x, b)
end

(* A component built from its SOF record with its plane at byte po: ok and the
   plane size, or not ok when a factor does not divide the frame maximum (the
   frame is refused; the record is then a placeholder). *)
typedef JpgCompAt(mx:int,my:int,po:int) = [b:bool][sz:int | 64 <= sz; sz <= JPG_PLANE_MAX] @{
    ok = bool(b),
    comp = JpgComp(mx, my, po + sz),
    size = int(sz)
}

fun comp_from_raw
    {a,b:int | 1 <= a; a <= JPG_SIDE_MAX; 1 <= b; b <= JPG_SIDE_MAX}
    {hm,vm:int | 1 <= hm; hm <= 4; 1 <= vm; vm <= 4}
    {mx,my:int |
        1 <= mx;
        MCU_FITS(hm,mx);
        MCU_COVERS(hm,mx,a);
        1 <= my;
        MCU_FITS(vm,my);
        MCU_COVERS(vm,my,b)
    }
    {po:nat}
(
    r: JpgRaw,
    w: int(a),
    h: int(b),
    hmax: int(hm),
    vmax: int(vm),
    mx: int(mx),
    my: int(my),
    po: int(po)
): JpgCompAt(mx, my, po) = let
    val ch = r.h
    val cv = r.v
    val hs = factor_ratio(hmax, ch)
    val vs = factor_ratio(vmax, cv)
in
    if hs = 0 then
        comp_placeholder(mx, my, po)
    else if vs = 0 then
        comp_placeholder(mx, my, po)
    else let
        val (x, bw) = side_geom{a}{hm}(w, mx, ch, hs)
        val (y, bh) = side_geom{b}{vm}(h, my, cv, vs)
        val (pf | area) = arith_mul_bounded{JPG_PLANE_BLOCKS,JPG_PLANE_BLOCKS}(bw, bh)
        prval () = mul_elim(pf)
        prval () = mul_pos_pos_pos(pf)
    in
        @{
            ok = true,
            comp = @{
                id = r.id,
                h = ch,
                v = cv,
                hs = hs,
                vs = vs,
                tq = r.tq,
                x = x,
                y = y,
                bw = bw,
                bh = bh,
                w2 = 8 * bw,
                h2 = 8 * bh,
                plane_off = po
            },
            size = 64 * area
        }
    end
end

and comp_placeholder{mx,my:int | 1 <= mx; mx <= JPG_MCU_MAX; 1 <= my; my <= JPG_MCU_MAX}{po:nat}(
    mx: int(mx),
    my: int(my),
    po: int(po)
): JpgCompAt(mx, my, po) = let
    val (pf | area) = arith_mul_bounded{JPG_MCU_MAX,JPG_MCU_MAX}(mx, my)
    prval () = mul_elim(pf)
    prval () = mul_pos_pos_pos(pf)
in
    @{
        ok = false,
        comp = @{
            id = 0,
            h = 1,
            v = 1,
            hs = 1,
            vs = 1,
            tq = 0,
            x = 1,
            y = 1,
            bw = mx,
            bh = my,
            w2 = 8 * mx,
            h2 = 8 * my,
            plane_off = po
        },
        size = 64 * area
    }
end

(* The component records of one SOF: identifier, factors in 1..4 and a
   quantization table below 4, read in order; anything else refuses the
   frame. The frame maxima of the factors are kept along. *)
fun parse_sof_comps
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {c:nat}
    {q,k,i:nat | i <= k; k <= 4; q + 3 * (k - i) <= JPG_READ_MAX}
    .<k-i>.
(
    src: !BufN(c),
    p: int(q),
    hdr: &JpgHeader(gx, gy, gb),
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
        val cid = byte_or_zero(src, p)
        val hv = byte_or_zero(src, p + 1)
        val tq = byte_or_zero(src, p + 2)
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
            val () = jpg_raw_set(hdr, i, @{id = cid, h = ch, v = cv, tq = tq})
            val hm: JpgFactor = if ch > hmax then ch else hmax
            val vm: JpgFactor = if cv > vmax then cv else vmax
        in
            parse_sof_comps(src, p + 3, hdr, ncomp, i + 1, hm, vm)
        end
    end

(* The frame fields at once: the MCU counts, the planes' bytes and the
   component records (a component past the frame's count repeats the first:
   nothing reads it). *)
fun frame_set{gx,gy:jpg_mcu}{gb:jpg_pb}{gx2,gy2:jpg_mcu}{gb2:jpg_pb}(
    hdr: &JpgHeader(gx, gy, gb) >> JpgHeader(gx2, gy2, gb2),
    mx: int(gx2),
    my: int(gy2),
    pb: int(gb2),
    c0: JpgComp(gx2, gy2, gb2),
    c1: JpgComp(gx2, gy2, gb2),
    c2: JpgComp(gx2, gy2, gb2),
    c3: JpgComp(gx2, gy2, gb2)
): void = let
    val () = hdr.mcu_x := mx
    val () = hdr.mcu_y := my
    val () = hdr.plane_bytes := pb
    val () = hdr.c0 := c0
    val () = hdr.c1 := c1
    val () = hdr.c2 := c2
in
    hdr.c3 := c3
end

(* The frame geometry: MCU counts from the factor maxima, then the components,
   their planes laid out one after another. A factor that does not divide its
   frame maximum refuses the frame (the state keeps its indices). *)
fun sof_setup
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {a,b:int | 1 <= a; a <= JPG_SIDE_MAX; 1 <= b; b <= JPG_SIDE_MAX}
(hdr: &JpgHeader(gx, gy, gb) >> JpgHeader(gx2, gy2, gb2), w: int(a), h: int(b)): #[gx2,gy2,gb2:int |
    1 <= gx2;
    gx2 <= JPG_MCU_MAX;
    1 <= gy2;
    gy2 <= JPG_MCU_MAX;
    64 <= gb2;
    gb2 <= JPG_PLANES_MAX
] bool = let
    val hmax = hdr.hmax
    val vmax = hdr.vmax
    val mx = mcu_count(w, hmax)
    val my = mcu_count(h, vmax)
    val ncomp = hdr.ncomp
    val g0 = comp_from_raw(hdr.r0, w, h, hmax, vmax, mx, my, 0)
    val s0 = g0.size
in
    if not(g0.ok) then
        false
    else if ncomp < 2 then let
        val () = frame_set(hdr, mx, my, s0, g0.comp, g0.comp, g0.comp, g0.comp)
    in
        true
    end else let
        val g1 = comp_from_raw(hdr.r1, w, h, hmax, vmax, mx, my, s0)
        val s1 = s0 + g1.size
    in
        if not(g1.ok) then
            false
        else if ncomp < 3 then let
            val () = frame_set(hdr, mx, my, s1, g0.comp, g1.comp, g0.comp, g0.comp)
        in
            true
        end else let
            val g2 = comp_from_raw(hdr.r2, w, h, hmax, vmax, mx, my, s1)
            val s2 = s1 + g2.size
        in
            if not(g2.ok) then
                false
            else if ncomp < 4 then let
                val () = frame_set(hdr, mx, my, s2, g0.comp, g1.comp, g2.comp, g0.comp)
            in
                true
            end else let
                val g3 = comp_from_raw(hdr.r3, w, h, hmax, vmax, mx, my, s2)
                val s3 = s2 + g3.size
            in
                if not(g3.ok) then
                    false
                else let
                    val () = frame_set(hdr, mx, my, s3, g0.comp, g1.comp, g2.comp, g3.comp)
                in
                    true
                end
            end
        end
    end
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
fun parse_sof{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader(gx, gy, gb) >> JpgHeader(gx2, gy2, gb2),
    prog: int
): #[gx2,gy2,gb2:int |
    1 <= gx2;
    gx2 <= JPG_MCU_MAX;
    1 <= gy2;
    gy2 <= JPG_MCU_MAX;
    64 <= gb2;
    gb2 <= JPG_PLANES_MAX
] bool = let
    val pos = bst.src_pos
    val len = be16_at(src, pos)
    val p = byte_or_zero(src, pos + 2)
    val h = be16_at(src, pos + 3)
    val w = be16_at(src, pos + 5)
    val c = byte_or_zero(src, pos + 7)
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

fun find_comp_loop{gx,gy:jpg_mcu}{gb:jpg_pb}{k,i:nat | i <= k; k <= 4} .<k-i>. (
    hdr: &JpgHeader(gx, gy, gb),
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
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {c:nat}
    {q,k,ns,i:nat | i <= ns; ns <= 4; k <= 4; q + 2 * (ns - i) <= JPG_READ_MAX}
    .<ns-i>.
(
    src: !BufN(c),
    p: int(q),
    hdr: &JpgHeader(gx, gy, gb),
    ncomp: int(k),
    ns: int(ns),
    i: int(i)
): bool =
    if i >= ns then
        true
    else let
        val cid = byte_or_zero(src, p)
        val tables = byte_or_zero(src, p + 1)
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

(* 2^sl, the bit a refinement scan with successive approximation low sl
   refines. *)
fun succ_bit_of(sl: JpgNibble): JpgSuccBit =
    if sl = 0 then
        1
    else if sl = 1 then
        2
    else if sl = 2 then
        4
    else if sl = 3 then
        8
    else if sl = 4 then
        16
    else if sl = 5 then
        32
    else if sl = 6 then
        64
    else if sl = 7 then
        128
    else if sl = 8 then
        256
    else if sl = 9 then
        512
    else if sl = 10 then
        1024
    else if sl = 11 then
        2048
    else if sl = 12 then
        4096
    else if sl = 13 then
        8192
    else if sl = 14 then
        16384
    else
        32768

(* The spectral selection and successive approximation bytes at p_spec; the
   stream moves to the end of the segment (checked by parse_sos). *)
fun sos_init_scan
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:nat}
    {c:nat}
    {q:nat | q + 2 <= JPG_READ_MAX}
    {e:nat | e <= n}
(
    src: !BufN(c),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader(gx, gy, gb),
    p_spec: int(q),
    seg_end: int(e)
): void = let
    val aa = byte_or_zero(src, p_spec + 2)
    val () = hdr.spec_start := byte_or_zero(src, p_spec)
    val () = hdr.spec_end := byte_or_zero(src, p_spec + 1)
    val () = hdr.succ_high := aa / 16
    val () = hdr.succ_low := aa % 16
    val () = hdr.succ_bit := succ_bit_of(aa % 16)
    val () = bst.src_pos := seg_end
    val () = bits_clear{n}(bst)
    val () = bst.nomore := 0
    val () = bst.marker := JPG_MARK_NONE
in
end

fun jpeg_scan_parameters_valid{gx,gy:jpg_mcu}{gb:jpg_pb}(hdr: &JpgHeader(gx, gy, gb)): bool = let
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
fun parse_sos{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader(gx, gy, gb)
): bool = let
    val pos = bst.src_pos
    val len = be16_at(src, pos)
    val ns = byte_or_zero(src, pos + 2)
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
            val () = sos_init_scan{gx,gy}{gb}{n}(src, bst, hdr, pos + 3 + 2 * ns, pos + len)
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
