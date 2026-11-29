#ifndef ANTHRACITE_STB_JPG_MARKERS_HATS
#define ANTHRACITE_STB_JPG_MARKERS_HATS

macdef META_WIDTH = 0
macdef META_HEIGHT = 1
macdef META_NCOMP = 2
macdef META_PROGRESSIVE = 3
macdef META_HMAX = 4
macdef META_VMAX = 5
macdef META_MCU_X = 6
macdef META_MCU_Y = 7
macdef META_MCU_W = 8
macdef META_MCU_H = 9
macdef META_RESTART_INTERVAL = 10
macdef META_SCAN_N = 11
macdef META_SPEC_START = 12
macdef META_SPEC_END = 13
macdef META_SUCC_HIGH = 14
macdef META_SUCC_LOW = 15
macdef META_JFIF = 16
macdef META_APP14 = 17
macdef META_RGB = 18
macdef META_DECODED_COMPONENTS = 19
macdef META_HEADER_WORDS = 20

macdef COMP_STRIDE = 16
macdef COMP_ID = 0
macdef COMP_H = 1
macdef COMP_V = 2
macdef COMP_TQ = 3
macdef COMP_HD = 4
macdef COMP_HA = 5
macdef COMP_DC_PRED = 6
macdef COMP_X = 7
macdef COMP_Y = 8
macdef COMP_W2 = 9
macdef COMP_H2 = 10
macdef COMP_COEFF_W = 11
macdef COMP_COEFF_H = 12
macdef COMP_PLANE_OFF = 13
macdef COMP_COEFF_OFF = 14
macdef META_ORDER_BASE = 84

(* Component records are at word 20 + 16 * (c & 3); order slots at word 84 + (i & 3). *)
fun comp_get{f:nat | f < 16}(meta: !BufN(512), c: int, fld: int(f)): int = let
    val c3 = mask3(c)
in
    bufn_get32(meta, 20 + 16 * c3 + fld)
end

fun comp_set{f:nat | f < 16}(meta: !BufN(512), c: int, fld: int(f), v: int): void = let
    val c3 = mask3(c)
in
    bufn_set32(meta, 20 + 16 * c3 + fld, v)
end

fun order_get(meta: !BufN(512), i: int): int = let
    val i3 = mask3(i)
in
    bufn_get32(meta, 84 + i3)
end

fun order_set(meta: !BufN(512), i: int, v: int): void = let
    val i3 = mask3(i)
in
    bufn_set32(meta, 84 + i3, v)
end

fun jpeg_is_jfif{c:nat}(src: !BufN(c), offset: int): bool =
    ieq(src_byte(src, offset), char2int0('J'))
        andalso ieq(src_byte(src, iadd(offset, 1)), char2int0('F'))
        andalso ieq(src_byte(src, iadd(offset, 2)), char2int0('I'))
        andalso ieq(src_byte(src, iadd(offset, 3)), char2int0('F'))
        andalso ieq(src_byte(src, iadd(offset, 4)), 0)

fun jpeg_is_adobe{c:nat}(src: !BufN(c), offset: int): bool =
    ieq(src_byte(src, offset), char2int0('A'))
        andalso ieq(src_byte(src, iadd(offset, 1)), char2int0('d'))
        andalso ieq(src_byte(src, iadd(offset, 2)), char2int0('o'))
        andalso ieq(src_byte(src, iadd(offset, 3)), char2int0('b'))
        andalso ieq(src_byte(src, iadd(offset, 4)), char2int0('e'))
        andalso ieq(src_byte(src, iadd(offset, 5)), 0)

fun parse_color_marker{c:nat}(
    src: !BufN(c),
    nsrc: int,
    bst: &JpgBits >> _,
    meta: !BufN(512),
    marker: int
): bool = let
    val length_bytes = be16_at(src, bst.src_pos)
    val end_offset = iadd(bst.src_pos, length_bytes)
    val payload = iadd(bst.src_pos, WORD16_BYTES)
    val payload_bytes = isub(length_bytes, WORD16_BYTES)
in
    if ilt(length_bytes, WORD16_BYTES) orelse igt(end_offset, nsrc) then
        false
    else let
        val () =
            if ieq(marker, JPG_MARK_APP0)
                andalso ige(payload_bytes, JPG_JFIF_TAG_BYTES)
                andalso jpeg_is_jfif(src, payload)
            then
                bufn_set32(meta, META_JFIF, 1)
            else
                ()
        val () =
            if ieq(marker, JPG_MARK_APP14)
                andalso ige(payload_bytes, JPG_ADOBE_PAYLOAD_BYTES)
                andalso jpeg_is_adobe(src, payload)
            then
                bufn_set32(
                    meta,
                    META_APP14,
                    src_byte(src, iadd(payload, JPG_ADOBE_TRANSFORM_OFFSET))
                )
            else
                ()
        val () = bst.src_pos := end_offset
    in
        true
    end
end

fun get_marker{c:nat}(src: !BufN(c), nsrc: int, bst: &JpgBits >> _): int =
    if bst.marker <> JPG_MARK_NONE then let
        val m = bst.marker
        val () = bst.marker := JPG_MARK_NONE
    in
        m
    end else if ige(bst.src_pos, nsrc) then
        JPG_MARK_NONE
    else let
        val b = src_byte(src, bst.src_pos)
        val () = bst.src_pos := iadd(bst.src_pos, 1)
    in
        if ine(b, 255) then
            JPG_MARK_NONE
        else let
            val res = skip_ff_bytes(src, nsrc, bst.src_pos)
            val () = bst.src_pos := res.pos
        in
            res.mark
        end
    end

(* A table is 64 entries of one or two bytes; the entry index is the measure. *)
fun parse_dqt_entries{c:nat}{i:nat | i <= 64} .<64-i>. (
    src: !BufN(c),
    p: int,
    dqt: !BufN(1024),
    t: int,
    sixteen: int,
    i: int(i)
): int =
    if i >= 64 then
        p
    else let
        val zig = dezigzag(i)
        val v =
            if sixteen <> 0 then
                be16_at(src, p)
            else
                src_byte(src, p)
        val p_next = iadd(p, if sixteen <> 0 then 2 else 1)
        val () = dequant_set(dqt, t, zig, v)
    in
        parse_dqt_entries(src, p_next, dqt, t, sixteen, i + 1)
    end

(* Each table consumes at least 65 bytes, so the cursor strictly advances
   towards end_p; end_p - p is the measure. *)
fun parse_dqt_loop{c:nat}{n,p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    p: int(p),
    end_p: int(n),
    dqt: !BufN(1024)
): bool =
    if p >= end_p then
        true
    else let
        val q = src_byte(src, p)
        val sixteen = ishr(q, 4)
        val t = iand(q, 15)
        val p1 = iadd(p, 1)
    in
        if igt(t, 3) then
            false
        else if (sixteen <> 0 andalso sixteen <> 1) then
            false
        else let
            val p2 = airlock_int(parse_dqt_entries(src, p1, dqt, t, sixteen, 0))
        in
            if p2 <= p then
                false
            else if p2 >= end_p then
                true
            else
                parse_dqt_loop(src, p2, end_p, dqt)
        end
    end

fun parse_dqt{c:nat}(src: !BufN(c), nsrc: int, bst: &JpgBits >> _, dqt: !BufN(1024)): bool = let
    val len = be16_at(src, bst.src_pos)
    val end_p = iadd(bst.src_pos, len)
    val () = bst.src_pos := iadd(bst.src_pos, 2)
in
    if ilt(len, 2) orelse igt(end_p, nsrc) then
        false
    else let
        val pp = nat_of(bst.src_pos)
        val ee = nat_of(end_p)
        val ok =
            if pp <= ee then
                parse_dqt_loop(src, pp, ee, dqt)
            else
                true
        val () = bst.src_pos := end_p
    in
        ok
    end
end

fun read_huff_loop{c:nat}{n,i:nat | i <= n} .<n-i>. (
    src: !BufN(c),
    p: int,
    hb: !BufN(21056),
    t: int,
    nsymbols: int(n),
    i: int(i)
): int =
    if i >= nsymbols then
        p
    else let
        val v = src_byte(src, p)
        val () = huff_val_set(hb, t, i, v)
    in
        read_huff_loop(src, iadd(p, 1), hb, t, nsymbols, i + 1)
    end

fun read_huff_values{c:nat}(
    src: !BufN(c),
    p: int,
    hb: !BufN(21056),
    t: int,
    nsymbols: int,
    i: int
): int = let
    val nn = nat_of(nsymbols)
    val ii = nat_of(i)
in
    if ii <= nn then
        read_huff_loop(src, p, hb, t, nn, ii)
    else
        p
end

(* -1 when the table is refused (more than 256 codes). *)
fun parse_dht_one{c:nat}(
    src: !BufN(c),
    p1: int,
    tc: int,
    th: int,
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192)
): int =
    if tc = 0 then let
        val nsymbols = build_huffman_table(hdc, th, src, p1)
    in
        if ilt(nsymbols, 0) then
            ~1
        else
            read_huff_values(src, iadd(p1, 16), hdc, th, nsymbols, 0)
    end else let
        val nsymbols = build_huffman_table(hac, th, src, p1)
    in
        if ilt(nsymbols, 0) then
            ~1
        else let
            val p3 = read_huff_values(src, iadd(p1, 16), hac, th, nsymbols, 0)
            val () = build_fast_ac(fab, hac, th)
        in
            p3
        end
    end

(* Each table consumes at least 17 bytes: the cursor strictly advances. *)
fun parse_dht_loop{c:nat}{n,p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    p: int(p),
    end_p: int(n),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192)
): bool =
    if p >= end_p then
        true
    else let
        val q = src_byte(src, p)
        val tc = ishr(q, 4)
        val th = iand(q, 15)
        val p1 = iadd(p, 1)
    in
        if igt(tc, 1) orelse igt(th, 3) then
            false
        else let
            val p3 = airlock_int(parse_dht_one(src, p1, tc, th, hdc, hac, fab))
        in
            if p3 < 0 then
                false
            else if p3 <= p then
                false
            else if p3 >= end_p then
                true
            else
                parse_dht_loop(src, p3, end_p, hdc, hac, fab)
        end
    end

fun parse_dht{c:nat}(
    src: !BufN(c),
    nsrc: int,
    bst: &JpgBits >> _,
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192)
): bool = let
    val len = be16_at(src, bst.src_pos)
    val end_p = iadd(bst.src_pos, len)
    val () = bst.src_pos := iadd(bst.src_pos, 2)
in
    if ilt(len, 2) orelse igt(end_p, nsrc) then
        false
    else let
        val pp = nat_of(bst.src_pos)
        val ee = nat_of(end_p)
        val ok =
            if pp <= ee then
                parse_dht_loop(src, pp, ee, hdc, hac, fab)
            else
                true
        val () = bst.src_pos := end_p
    in
        ok
    end
end

fun parse_dri{c:nat}(src: !BufN(c), nsrc: int, bst: &JpgBits >> _, meta: !BufN(512)): bool = let
    val len = be16_at(src, bst.src_pos)
in
    if ine(len, 4) orelse igt(iadd(bst.src_pos, 4), nsrc) then
        false
    else let
        val ri = be16_at(src, iadd(bst.src_pos, 2))
        val () = bufn_set32(meta, META_RESTART_INTERVAL, ri)
        val () = bst.src_pos := iadd(bst.src_pos, 4)
    in
        true
    end
end

fun calc_mcu_info(meta: !BufN(512), w: int, h: int, h_max: int, v_max: int): void = let
    val mcu_w = imul(h_max, 8)
    val mcu_h = imul(v_max, 8)
    val mcu_x = idiv(iadd(iadd(w, mcu_w), ~1), mcu_w)
    val mcu_y = idiv(iadd(iadd(h, mcu_h), ~1), mcu_h)
    val () = bufn_set32(meta, META_HMAX, h_max)
    val () = bufn_set32(meta, META_VMAX, v_max)
    val () = bufn_set32(meta, META_MCU_W, mcu_w)
    val () = bufn_set32(meta, META_MCU_H, mcu_h)
    val () = bufn_set32(meta, META_MCU_X, mcu_x)
    val () = bufn_set32(meta, META_MCU_Y, mcu_y)
in
    ()
end

fun init_comp_dims(
    meta: !BufN(512),
    w: int,
    h: int,
    h_max: int,
    v_max: int,
    mcu_x: int,
    mcu_y: int,
    i: int
): void = let
    val ch = comp_get(meta, i, COMP_H)
    val cv = comp_get(meta, i, COMP_V)
    val cx = idiv(iadd(imul(w, ch), isub(h_max, 1)), h_max)
    val cy = idiv(iadd(imul(h, cv), isub(v_max, 1)), v_max)
    val w2 = imul(imul(mcu_x, ch), 8)
    val h2 = imul(imul(mcu_y, cv), 8)
    val () = comp_set(meta, i, COMP_X, cx)
    val () = comp_set(meta, i, COMP_Y, cy)
    val () = comp_set(meta, i, COMP_W2, w2)
    val () = comp_set(meta, i, COMP_H2, h2)
    val () = comp_set(meta, i, COMP_COEFF_W, idiv(w2, 8))
    val () = comp_set(meta, i, COMP_COEFF_H, idiv(h2, 8))
in
    ()
end

fun check_subsampling_loop{n,i:nat | i <= n} .<n-i>. (
    meta: !BufN(512),
    ncomp: int(n),
    h_max: int,
    v_max: int,
    i: int(i)
): bool =
    if i >= ncomp then
        true
    else let
        val ch = comp_get(meta, i, COMP_H)
        val cv = comp_get(meta, i, COMP_V)
    in
        if ilt(ch, 1)
            orelse igt(ch, JPG_MAX_SAMPLE_FACTOR)
            orelse ilt(cv, 1)
            orelse igt(cv, JPG_MAX_SAMPLE_FACTOR)
            orelse imod(h_max, ch) <> 0
            orelse imod(v_max, cv) <> 0
            orelse ige(comp_get(meta, i, COMP_TQ), JPG_MAX_TABLES)
        then
            false
        else
            check_subsampling_loop(meta, ncomp, h_max, v_max, i + 1)
    end

fun check_subsampling(meta: !BufN(512), ncomp: int, h_max: int, v_max: int): bool =
    check_subsampling_loop(meta, nat_of(ncomp), h_max, v_max, 0)

fun setup_comps_loop{n,i:nat | i <= n} .<n-i>. (
    meta: !BufN(512),
    ncomp: int(n),
    w: int,
    h: int,
    h_max: int,
    v_max: int,
    mx: int,
    my: int,
    i: int(i)
): void =
    if i >= ncomp then
        ()
    else let
        val () = init_comp_dims(meta, w, h, h_max, v_max, mx, my, i)
    in
        setup_comps_loop(meta, ncomp, w, h, h_max, v_max, mx, my, i + 1)
    end

typedef SofComps = @{
    p = int,
    h_max = int,
    v_max = int
}

fun parse_sof_loop{c:nat}{n,i:nat | i <= n} .<n-i>. (
    src: !BufN(c),
    p: int,
    meta: !BufN(512),
    ncomp: int(n),
    i: int(i),
    h_max: int,
    v_max: int
): SofComps =
    if i >= ncomp then
        @{p = p, h_max = h_max, v_max = v_max}
    else let
        val cid = src_byte(src, p)
        val q = src_byte(src, iadd(p, 1))
        val tq = src_byte(src, iadd(p, 2))
        val ch = ishr(q, 4)
        val cv = iand(q, 15)
        val () = comp_set(meta, i, COMP_ID, cid)
        val () = comp_set(meta, i, COMP_H, ch)
        val () = comp_set(meta, i, COMP_V, cv)
        val () = comp_set(meta, i, COMP_TQ, tq)
        val hm = if igt(ch, h_max) then ch else h_max
        val vm = if igt(cv, v_max) then cv else v_max
    in
        parse_sof_loop(src, iadd(p, 3), meta, ncomp, i + 1, hm, vm)
    end

fun parse_sof_comps{c:nat}(
    src: !BufN(c),
    p: int,
    meta: !BufN(512),
    ncomp: int,
    h_max: int,
    v_max: int
): SofComps = parse_sof_loop(src, p, meta, nat_of(ncomp), 0, h_max, v_max)

fun sof_setup_meta(meta: !BufN(512), w: int, h: int, c: int, res: SofComps): void = let
    val () = calc_mcu_info(meta, w, h, res.h_max, res.v_max)
    val mx = bufn_get32(meta, META_MCU_X)
    val my = bufn_get32(meta, META_MCU_Y)
in
    setup_comps_loop(meta, nat_of(c), w, h, res.h_max, res.v_max, mx, my, 0)
end

fun parse_sof_body{c:nat}(
    src: !BufN(c),
    bst: &JpgBits >> _,
    meta: !BufN(512),
    prog: int,
    len: int,
    w: int,
    h: int,
    c: int
): bool = let
    val () = bufn_set32(meta, META_WIDTH, w)
    val () = bufn_set32(meta, META_HEIGHT, h)
    val () = bufn_set32(meta, META_NCOMP, c)
    val () = bufn_set32(meta, META_PROGRESSIVE, prog)
    val res = parse_sof_comps(src, iadd(bst.src_pos, 8), meta, c, 1, 1)
    val () = bst.src_pos := iadd(bst.src_pos, len)
    val valid_subs = check_subsampling(meta, c, res.h_max, res.v_max)
in
    if not(valid_subs) then
        false
    else let
        val () = sof_setup_meta(meta, w, h, c, res)
    in
        true
    end
end

fun parse_sof{c:nat}(
    src: !BufN(c),
    nsrc: int,
    bst: &JpgBits >> _,
    meta: !BufN(512),
    prog: int
): bool = let
    val len = be16_at(src, bst.src_pos)
    val p = src_byte(src, iadd(bst.src_pos, 2))
    val h = be16_at(src, iadd(bst.src_pos, 3))
    val w = be16_at(src, iadd(bst.src_pos, 5))
    val c = src_byte(src, iadd(bst.src_pos, 7))
in
    if ine(p, 8)
        orelse ile(w, 0)
        orelse ile(h, 0)
        orelse igt(w, JPG_MAX_DIM_PIXELS)
        orelse igt(h, JPG_MAX_DIM_PIXELS)
        orelse (c <> 1 andalso c <> 3 andalso c <> 4)
        orelse ine(len, iadd(8, imul(c, 3)))
        orelse igt(iadd(bst.src_pos, len), nsrc)
    then
        false
    else
        parse_sof_body(src, bst, meta, prog, len, w, h, c)
end

fun find_comp_loop{n,i:nat | i <= n} .<n-i>. (
    meta: !BufN(512),
    ncomp: int(n),
    cid: int,
    i: int(i)
): int =
    if i >= ncomp then
        ~1
    else if ieq(comp_get(meta, i, COMP_ID), cid) then
        i
    else
        find_comp_loop(meta, ncomp, cid, i + 1)

fun find_comp_id(meta: !BufN(512), ncomp: int, cid: int): int =
    find_comp_loop(meta, nat_of(ncomp), cid, 0)

fun parse_sos_comps{c:nat}{n,i:nat | i <= n} .<n-i>. (
    src: !BufN(c),
    p: int,
    meta: !BufN(512),
    ncomp: int,
    ns: int(n),
    i: int(i)
): bool =
    if i >= ns then
        true
    else let
        val cid = src_byte(src, p)
        val q = src_byte(src, iadd(p, 1))
        val which = find_comp_id(meta, ncomp, cid)
    in
        if ilt(which, 0)
            orelse ige(ishr(q, 4), JPG_MAX_TABLES)
            orelse ige(iand(q, 15), JPG_MAX_TABLES)
        then
            false
        else let
            val () = comp_set(meta, which, COMP_HD, ishr(q, 4))
            val () = comp_set(meta, which, COMP_HA, iand(q, 15))
            val () = order_set(meta, i, which)
        in
            parse_sos_comps(src, iadd(p, 2), meta, ncomp, ns, i + 1)
        end
    end

fun sos_init_scan{c:nat}(
    src: !BufN(c),
    bst: &JpgBits >> _,
    meta: !BufN(512),
    len: int,
    ns: int
): void = let
    val p_spec = iadd(bst.src_pos, iadd(3, imul(ns, 2)))
    val ss = src_byte(src, p_spec)
    val se = src_byte(src, iadd(p_spec, 1))
    val aa = src_byte(src, iadd(p_spec, 2))
    val () = bufn_set32(meta, META_SPEC_START, ss)
    val () = bufn_set32(meta, META_SPEC_END, se)
    val () = bufn_set32(meta, META_SUCC_HIGH, ishr(aa, 4))
    val () = bufn_set32(meta, META_SUCC_LOW, iand(aa, 15))
    val () = bst.src_pos := iadd(bst.src_pos, len)
    val () = bst.code_buf := 0
    val () = bst.code_bits := 0
    val () = bst.nomore := 0
    val () = bst.marker := JPG_MARK_NONE
in
end

fun jpeg_scan_parameters_valid(meta: !BufN(512)): bool = let
    val start = bufn_get32(meta, META_SPEC_START)
    val finish = bufn_get32(meta, META_SPEC_END)
    val high = bufn_get32(meta, META_SUCC_HIGH)
    val low = bufn_get32(meta, META_SUCC_LOW)
    val progressive = bufn_get32(meta, META_PROGRESSIVE)
in
    if ieq(progressive, 0) then
        ieq(start, 0) andalso ieq(high, 0) andalso ieq(low, 0)
    else
        ile(start, JPG_DCT_BLOCK_SIZE - 1)
            andalso ile(finish, JPG_DCT_BLOCK_SIZE - 1)
            andalso ile(start, finish)
            andalso ile(high, JPG_MAX_SUCCESSIVE_BITS)
            andalso ile(low, JPG_MAX_SUCCESSIVE_BITS)
            andalso (ieq(high, 0) orelse ieq(high, iadd(low, 1)))
            andalso (
                if ieq(start, 0) then
                    ieq(finish, 0)
                else
                    ieq(bufn_get32(meta, META_SCAN_N), 1)
            )
end

fun parse_sos{c:nat}(src: !BufN(c), nsrc: int, bst: &JpgBits >> _, meta: !BufN(512)): bool = let
    val len = be16_at(src, bst.src_pos)
    val ns = src_byte(src, iadd(bst.src_pos, 2))
    val ncomp = bufn_get32(meta, META_NCOMP)
in
    if ilt(ns, 1)
        orelse igt(ns, 4)
        orelse igt(ns, ncomp)
        orelse ine(len, iadd(6, imul(ns, 2)))
        orelse igt(iadd(bst.src_pos, len), nsrc)
    then
        false
    else let
        val () = bufn_set32(meta, META_SCAN_N, ns)
        val ok = parse_sos_comps(src, iadd(bst.src_pos, 3), meta, ncomp, nat_of(ns), 0)
    in
        if not(ok) then
            false
        else let
            val () = sos_init_scan(src, bst, meta, len, ns)
        in
            jpeg_scan_parameters_valid(meta)
        end
    end
end

fun skip_marker_segment{c:nat}(src: !BufN(c), nsrc: int, bst: &JpgBits >> _): bool = let
    val len = be16_at(src, bst.src_pos)
    val next_p = iadd(bst.src_pos, len)
in
    if ilt(len, 2) orelse igt(next_p, nsrc) then
        false
    else let
        val () = bst.src_pos := next_p
    in
        true
    end
end

#endif
