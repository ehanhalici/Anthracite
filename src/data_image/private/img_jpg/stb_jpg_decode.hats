#ifndef ANTHRACITE_STB_JPG_DECODE_HATS
#define ANTHRACITE_STB_JPG_DECODE_HATS

typedef PlaneSizes = @{
    plane_bytes = int,
    coeff_words = int
}

fun calc_plane_offsets(meta: !BufN(512), ncomp: int): PlaneSizes = let
    fun loop{n,i:nat | i <= n} .<n-i>. (
        meta: !BufN(512),
        ncomp: int(n),
        i: int(i),
        poff: int,
        coff: int
    ): PlaneSizes =
        if i >= ncomp then
            @{plane_bytes = poff, coeff_words = coff}
        else let
            val w2 = comp_get(meta, i, COMP_W2)
            val h2 = comp_get(meta, i, COMP_H2)
            val sz = imul(w2, h2)
            val () = comp_set(meta, i, COMP_PLANE_OFF, poff)
            val () = comp_set(meta, i, COMP_COEFF_OFF, coff)
        in
            loop(meta, ncomp, i + 1, iadd(poff, sz), iadd(coff, sz))
        end
in
    loop(meta, nat_of(ncomp), 0, 0, 0)
end

fun decode_mcu_subblock{c:nat}{np:nat}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    dqt: !BufN(1024),
    planes: !BufN(np),
    val_b: !BufN(256),
    blk_data: !BufN(256),
    c_idx: int,
    px: int,
    py: int,
    bst: &JpgBits >> _
): bool = let
    val ok = decode_block_baseline(src, nsrc, meta, hdc, hac, fab, dqt, c_idx, blk_data, 0, bst)
in
    if not(ok) then
        false
    else let
        val w2 = comp_get(meta, c_idx, COMP_W2)
        val poff = comp_get(meta, c_idx, COMP_PLANE_OFF)
        val dest_off = iadd(poff, iadd(imul(py, w2), px))
    in
        stbi_idct_block(planes, dest_off, w2, blk_data, 0, val_b)
    end
end

(* A component of an MCU is ch x cv blocks, visited row by row: the row
   counter is the leading measure and the column counter the second one. *)
fun decode_mcu_comp_y{c:nat}{np:nat}{ch,cv,y,x:nat | y <= cv; x <= ch} .<cv-y,ch-x>. (
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    dqt: !BufN(1024),
    planes: !BufN(np),
    val_b: !BufN(256),
    blk_data: !BufN(256),
    c_idx: int,
    mx: int,
    my: int,
    ch: int(ch),
    cv: int(cv),
    y: int(y),
    x: int(x),
    bst: &JpgBits >> _
): bool =
    if y >= cv then
        true
    else if x >= ch then
        decode_mcu_comp_y(
            src,
            nsrc,
            meta,
            hdc,
            hac,
            fab,
            dqt,
            planes,
            val_b,
            blk_data,
            c_idx,
            mx,
            my,
            ch,
            cv,
            y + 1,
            0,
            bst
        )
    else let
        val px = imul(iadd(imul(mx, ch), x), 8)
        val py = imul(iadd(imul(my, cv), y), 8)
        val ok = decode_mcu_subblock(
            src,
            nsrc,
            meta,
            hdc,
            hac,
            fab,
            dqt,
            planes,
            val_b,
            blk_data,
            c_idx,
            px,
            py,
            bst
        )
    in
        if not(ok) then
            false
        else
            decode_mcu_comp_y(
                src,
                nsrc,
                meta,
                hdc,
                hac,
                fab,
                dqt,
                planes,
                val_b,
                blk_data,
                c_idx,
                mx,
                my,
                ch,
                cv,
                y,
                x + 1,
                bst
            )
    end

fun decode_mcu_comp{c:nat}{np:nat}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    dqt: !BufN(1024),
    planes: !BufN(np),
    val_b: !BufN(256),
    blk_data: !BufN(256),
    c_idx: int,
    mx: int,
    my: int,
    bst: &JpgBits >> _
): bool = let
    val ch = nat_of(comp_get(meta, c_idx, COMP_H))
    val cv = nat_of(comp_get(meta, c_idx, COMP_V))
in
    decode_mcu_comp_y(
        src,
        nsrc,
        meta,
        hdc,
        hac,
        fab,
        dqt,
        planes,
        val_b,
        blk_data,
        c_idx,
        mx,
        my,
        ch,
        cv,
        0,
        0,
        bst
    )
end

fun decode_mcu_comps{c:nat}{np:nat}{ns,k:nat | k <= ns} .<ns-k>. (
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    dqt: !BufN(1024),
    planes: !BufN(np),
    val_b: !BufN(256),
    blk_data: !BufN(256),
    mx: int,
    my: int,
    ns: int(ns),
    k: int(k),
    bst: &JpgBits >> _
): bool =
    if k >= ns then
        true
    else let
        val c_idx = order_get(meta, k)
        val ok = decode_mcu_comp(
            src,
            nsrc,
            meta,
            hdc,
            hac,
            fab,
            dqt,
            planes,
            val_b,
            blk_data,
            c_idx,
            mx,
            my,
            bst
        )
    in
        if not(ok) then
            false
        else
            decode_mcu_comps(
                src,
                nsrc,
                meta,
                hdc,
                hac,
                fab,
                dqt,
                planes,
                val_b,
                blk_data,
                mx,
                my,
                ns,
                k + 1,
                bst
            )
    end

fun decode_baseline_mcu{c:nat}{np:nat}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    dqt: !BufN(1024),
    planes: !BufN(np),
    val_b: !BufN(256),
    blk_data: !BufN(256),
    mx: int,
    my: int,
    ns: int,
    bst: &JpgBits >> _
): bool =
    decode_mcu_comps(
        src,
        nsrc,
        meta,
        hdc,
        hac,
        fab,
        dqt,
        planes,
        val_b,
        blk_data,
        mx,
        my,
        nat_of(ns),
        0,
        bst
    )

fun decode_baseline_scan_loop
    {c:nat}
    {np:nat}
    {mcu_x,mcu_y,mx,my:nat | mx <= mcu_x; my <= mcu_y}
    .<mcu_y-my,mcu_x-mx>.
(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    dqt: !BufN(1024),
    planes: !BufN(np),
    val_b: !BufN(256),
    blk_data: !BufN(256),
    mx: int(mx),
    my: int(my),
    mcu_x: int(mcu_x),
    mcu_y: int(mcu_y),
    ns: int,
    bst: &JpgBits >> _,
    sst: &ScanState >> _
): bool =
    if my >= mcu_y then
        true
    else if mx >= mcu_x then
        decode_baseline_scan_loop(
            src,
            nsrc,
            meta,
            hdc,
            hac,
            fab,
            dqt,
            planes,
            val_b,
            blk_data,
            0,
            my + 1,
            mcu_x,
            mcu_y,
            ns,
            bst,
            sst
        )
    else let
        val ok = decode_baseline_mcu(
            src,
            nsrc,
            meta,
            hdc,
            hac,
            fab,
            dqt,
            planes,
            val_b,
            blk_data,
            mx,
            my,
            ns,
            bst
        )
    in
        if not(ok) then
            false
        else let
            val rst_ok =
                check_restart(src, nsrc, meta, bst, sst, scan_has_more(mx, my, mcu_x, mcu_y))
        in
            if not(rst_ok) then
                false
            else
                decode_baseline_scan_loop(
                    src,
                    nsrc,
                    meta,
                    hdc,
                    hac,
                    fab,
                    dqt,
                    planes,
                    val_b,
                    blk_data,
                    mx + 1,
                    my,
                    mcu_x,
                    mcu_y,
                    ns,
                    bst,
                    sst
                )
        end
    end

fun decode_prog_block_in{c:nat}{nd,db:nat | 4 * db + 256 <= nd}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    coeffs: !BufN(nd),
    c_idx: int,
    dbase: int(db),
    bst: &JpgBits >> _,
    sst: &ScanState >> _
): bool = let
    val ss = bufn_get32(meta, META_SPEC_START)
in
    if ieq(ss, 0) then
        decode_block_prog_dc(src, nsrc, meta, hdc, c_idx, coeffs, dbase, bst)
    else
        decode_block_prog_ac(src, nsrc, meta, hac, fab, c_idx, coeffs, dbase, bst, sst)
end

(* False when the block does not fit the coefficient buffer: the image is
   rejected. *)
fun decode_prog_block_at{c:nat}{nk:nat}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    coeffs: !BufN(nk),
    c_idx: int,
    bx: int,
    by: int,
    bst: &JpgBits >> _,
    sst: &ScanState >> _
): bool = let
    val cw = comp_get(meta, c_idx, COMP_COEFF_W)
    val coff = comp_get(meta, c_idx, COMP_COEFF_OFF)
    val dbase = airlock_int(iadd(coff, imul(iadd(bx, imul(by, cw)), 64)))
in
    if dbase >= 0 then (
        if 4 * dbase + 256 <= bufn_capacity(coeffs) then
            decode_prog_block_in(src, nsrc, meta, hdc, hac, fab, coeffs, c_idx, dbase, bst, sst)
        else
            false
    ) else
        false
end

fun decode_prog_mcu_comp{c:nat}{nk:nat}{ch,cv,y,x:nat | y <= cv; x <= ch} .<cv-y,ch-x>. (
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    coeffs: !BufN(nk),
    c_idx: int,
    mx: int,
    my: int,
    ch: int(ch),
    cv: int(cv),
    y: int(y),
    x: int(x),
    bst: &JpgBits >> _,
    sst: &ScanState >> _
): bool =
    if y >= cv then
        true
    else if x >= ch then
        decode_prog_mcu_comp(
            src,
            nsrc,
            meta,
            hdc,
            hac,
            fab,
            coeffs,
            c_idx,
            mx,
            my,
            ch,
            cv,
            y + 1,
            0,
            bst,
            sst
        )
    else let
        val bx = iadd(imul(mx, ch), x)
        val by = iadd(imul(my, cv), y)
        val ok =
            decode_prog_block_at(src, nsrc, meta, hdc, hac, fab, coeffs, c_idx, bx, by, bst, sst)
    in
        if not(ok) then
            false
        else
            decode_prog_mcu_comp(
                src,
                nsrc,
                meta,
                hdc,
                hac,
                fab,
                coeffs,
                c_idx,
                mx,
                my,
                ch,
                cv,
                y,
                x + 1,
                bst,
                sst
            )
    end

fun decode_prog_mcu_one{c:nat}{nk:nat}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    coeffs: !BufN(nk),
    c_idx: int,
    mx: int,
    my: int,
    bst: &JpgBits >> _,
    sst: &ScanState >> _
): bool = let
    val ch = nat_of(comp_get(meta, c_idx, COMP_H))
    val cv = nat_of(comp_get(meta, c_idx, COMP_V))
in
    decode_prog_mcu_comp(
        src,
        nsrc,
        meta,
        hdc,
        hac,
        fab,
        coeffs,
        c_idx,
        mx,
        my,
        ch,
        cv,
        0,
        0,
        bst,
        sst
    )
end

fun decode_prog_mcu_comps{c:nat}{nk:nat}{ns,k:nat | k <= ns} .<ns-k>. (
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    coeffs: !BufN(nk),
    mx: int,
    my: int,
    ns: int(ns),
    k: int(k),
    bst: &JpgBits >> _,
    sst: &ScanState >> _
): bool =
    if k >= ns then
        true
    else let
        val c_idx = order_get(meta, k)
        val ok =
            decode_prog_mcu_one(src, nsrc, meta, hdc, hac, fab, coeffs, c_idx, mx, my, bst, sst)
    in
        if not(ok) then
            false
        else
            decode_prog_mcu_comps(
                src,
                nsrc,
                meta,
                hdc,
                hac,
                fab,
                coeffs,
                mx,
                my,
                ns,
                k + 1,
                bst,
                sst
            )
    end

fun decode_prog_mcu{c:nat}{nk:nat}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    coeffs: !BufN(nk),
    mx: int,
    my: int,
    ns: int,
    bst: &JpgBits >> _,
    sst: &ScanState >> _
): bool =
    decode_prog_mcu_comps(src, nsrc, meta, hdc, hac, fab, coeffs, mx, my, nat_of(ns), 0, bst, sst)

fun decode_prog_scan_loop
    {c:nat}
    {nk:nat}
    {mcu_x,mcu_y,mx,my:nat | mx <= mcu_x; my <= mcu_y}
    .<mcu_y-my,mcu_x-mx>.
(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    coeffs: !BufN(nk),
    mx: int(mx),
    my: int(my),
    mcu_x: int(mcu_x),
    mcu_y: int(mcu_y),
    ns: int,
    bst: &JpgBits >> _,
    sst: &ScanState >> _
): bool =
    if my >= mcu_y then
        true
    else if mx >= mcu_x then
        decode_prog_scan_loop(
            src,
            nsrc,
            meta,
            hdc,
            hac,
            fab,
            coeffs,
            0,
            my + 1,
            mcu_x,
            mcu_y,
            ns,
            bst,
            sst
        )
    else let
        val ok = decode_prog_mcu(src, nsrc, meta, hdc, hac, fab, coeffs, mx, my, ns, bst, sst)
    in
        if not(ok) then
            false
        else let
            val rst_ok =
                check_restart(src, nsrc, meta, bst, sst, scan_has_more(mx, my, mcu_x, mcu_y))
        in
            if not(rst_ok) then
                false
            else
                decode_prog_scan_loop(
                    src,
                    nsrc,
                    meta,
                    hdc,
                    hac,
                    fab,
                    coeffs,
                    mx + 1,
                    my,
                    mcu_x,
                    mcu_y,
                    ns,
                    bst,
                    sst
                )
        end
    end

fun finish_prog_comp_block{np:nat}{nk:nat}(
    meta: !BufN(512),
    coeffs: !BufN(nk),
    planes: !BufN(np),
    dqt: !BufN(1024),
    val_b: !BufN(256),
    c_idx: int,
    bx: int,
    by: int
): bool = let
    val cw = comp_get(meta, c_idx, COMP_COEFF_W)
    val coff = comp_get(meta, c_idx, COMP_COEFF_OFF)
    val poff = comp_get(meta, c_idx, COMP_PLANE_OFF)
    val w2 = comp_get(meta, c_idx, COMP_W2)
    val tq = comp_get(meta, c_idx, COMP_TQ)
    val sbase = iadd(coff, imul(iadd(bx, imul(by, cw)), 64))
    val dbase = iadd(poff, iadd(imul(imul(by, 8), w2), imul(bx, 8)))
in
    if dequantize_bn(coeffs, sbase, dqt, tq) then
        stbi_idct_block(planes, dbase, w2, coeffs, sbase, val_b)
    else
        false
end

fun finish_prog_blocks_loop{np:nat}{nk:nat}{cw,ch,bx,by:nat | bx <= cw; by <= ch} .<ch-by,cw-bx>. (
    meta: !BufN(512),
    coeffs: !BufN(nk),
    planes: !BufN(np),
    dqt: !BufN(1024),
    val_b: !BufN(256),
    c_idx: int,
    cw: int(cw),
    ch: int(ch),
    bx: int(bx),
    by: int(by)
): bool =
    if by >= ch then
        true
    else if bx >= cw then
        finish_prog_blocks_loop(meta, coeffs, planes, dqt, val_b, c_idx, cw, ch, 0, by + 1)
    else if finish_prog_comp_block(meta, coeffs, planes, dqt, val_b, c_idx, bx, by) then
        finish_prog_blocks_loop(meta, coeffs, planes, dqt, val_b, c_idx, cw, ch, bx + 1, by)
    else
        false

fun finish_prog_comp{np:nat}{nk:nat}(
    meta: !BufN(512),
    coeffs: !BufN(nk),
    planes: !BufN(np),
    dqt: !BufN(1024),
    val_b: !BufN(256),
    i: int
): bool = let
    val cx = comp_get(meta, i, COMP_X)
    val cy = comp_get(meta, i, COMP_Y)
    val cw = nat_of(ishr(iadd(cx, 7), 3))
    val ch = nat_of(ishr(iadd(cy, 7), 3))
in
    finish_prog_blocks_loop(meta, coeffs, planes, dqt, val_b, i, cw, ch, 0, 0)
end

fun finish_prog_comps_loop{np:nat}{nk:nat}{n,i:nat | i <= n} .<n-i>. (
    meta: !BufN(512),
    coeffs: !BufN(nk),
    planes: !BufN(np),
    dqt: !BufN(1024),
    val_b: !BufN(256),
    ncomp: int(n),
    i: int(i)
): bool =
    if i >= ncomp then
        true
    else if finish_prog_comp(meta, coeffs, planes, dqt, val_b, i) then
        finish_prog_comps_loop(meta, coeffs, planes, dqt, val_b, ncomp, i + 1)
    else
        false

fun finish_prog_all{np:nat}{nk:nat}(
    meta: !BufN(512),
    coeffs: !BufN(nk),
    planes: !BufN(np),
    dqt: !BufN(1024),
    val_b: !BufN(256)
): bool = let
    val ncomp = bufn_get32(meta, META_NCOMP)
in
    finish_prog_comps_loop(meta, coeffs, planes, dqt, val_b, nat_of(ncomp), 0)
end

typedef ResampleRows = @{
    near_y = int,
    far_y = int
}

fun calc_resample_rows_v2(j: int, cy: int): ResampleRows =
    if ieq(iand(j, 1), 0) then let
        val yn = ishr(j, 1)
        val yf = if igt(yn, 0) then isub(yn, 1) else 0
    in
        @{near_y = yn, far_y = yf}
    end else let
        val yn = ishr(j, 1)
        val y1 = iadd(yn, 1)
        val yf = if ilt(y1, cy) then y1 else yn
    in
        @{near_y = yn, far_y = yf}
    end

fun calc_resample_rows(j: int, vs: int, cy: int): ResampleRows =
    if ieq(vs, 1) then
        @{near_y = j, far_y = j}
    else if ieq(vs, 2) then
        calc_resample_rows_v2(j, cy)
    else let
        (* Generic resampling is nearest-neighbour, without the v2 filter. *)
        val y0 = imin(idiv(j, vs), isub(cy, 1))
    in
        @{near_y = y0, far_y = y0}
    end

fun resample_comp_line{np,nl:nat}(
    meta: !BufN(512),
    planes: !BufN(np),
    lbuf: !BufN(nl),
    c_idx: int,
    j: int,
    w: int
): bool = let
    val h_max = bufn_get32(meta, META_HMAX)
    val v_max = bufn_get32(meta, META_VMAX)
    val ch = comp_get(meta, c_idx, COMP_H)
    val cv = comp_get(meta, c_idx, COMP_V)
    val hs = idiv(h_max, ch)
    val vs = idiv(v_max, cv)
    val w2 = comp_get(meta, c_idx, COMP_W2)
    val poff = comp_get(meta, c_idx, COMP_PLANE_OFF)
    val cy = comp_get(meta, c_idx, COMP_Y)
    val rr = calc_resample_rows(j, vs, cy)
    val noff = iadd(poff, imul(rr.near_y, w2))
    val foff = iadd(poff, imul(rr.far_y, w2))
    val w_lores = idiv(iadd(w, isub(hs, 1)), hs)
in
    resample_row_bn(lbuf, planes, noff, foff, w_lores, hs, vs)
end

fun render_scanline{np:nat}{no:nat}{nl0:nat}{nl1:nat}{nl2:nat}{nl3:nat}(
    meta: !BufN(512),
    planes: !BufN(np),
    out_buf: !BufN(no),
    lb0: !BufN(nl0),
    lb1: !BufN(nl1),
    lb2: !BufN(nl2),
    lb3: !BufN(nl3),
    w: int,
    ncomp: int,
    color: JpegColorSpace,
    j: int
): bool = let
    val ok0 = resample_comp_line(meta, planes, lb0, 0, j, w)
    val ok1 =
        if ige(ncomp, 3) then
            resample_comp_line(meta, planes, lb1, 1, j, w)
        else
            true
    val ok2 =
        if ige(ncomp, 3) then
            resample_comp_line(meta, planes, lb2, 2, j, w)
        else
            true
    val ok3 =
        if ieq(ncomp, JPG_MAX_COMPONENTS) then
            resample_comp_line(meta, planes, lb3, 3, j, w)
        else
            true
    val dest_off = imul(imul(j, w), JPG_COLOR_CHANNELS)
in
    if ok0 andalso ok1 andalso ok2 andalso ok3 then
        jpeg_render_row_bn(out_buf, dest_off, lb0, lb1, lb2, lb3, w, color)
    else
        false
end

fun render_scanlines_loop
    {np:nat}
    {no:nat}
    {nl0:nat}
    {nl1:nat}
    {nl2:nat}
    {nl3:nat}
    {h,j:nat | j <= h}
    .<h-j>.
(
    meta: !BufN(512),
    planes: !BufN(np),
    out_buf: !BufN(no),
    lb0: !BufN(nl0),
    lb1: !BufN(nl1),
    lb2: !BufN(nl2),
    lb3: !BufN(nl3),
    w: int,
    h: int(h),
    ncomp: int,
    color: JpegColorSpace,
    j: int(j)
): bool =
    if j >= h then
        true
    else if render_scanline(meta, planes, out_buf, lb0, lb1, lb2, lb3, w, ncomp, color, j) then
        render_scanlines_loop(meta, planes, out_buf, lb0, lb1, lb2, lb3, w, h, ncomp, color, j + 1)
    else
        false

fun resample_image_to_rgba{np:nat}{no:nat}{nl0:nat}{nl1:nat}{nl2:nat}{nl3:nat}(
    meta: !BufN(512),
    planes: !BufN(np),
    out_buf: !BufN(no),
    lb0: !BufN(nl0),
    lb1: !BufN(nl1),
    lb2: !BufN(nl2),
    lb3: !BufN(nl3)
): bool = let
    val w = bufn_get32(meta, META_WIDTH)
    val h = bufn_get32(meta, META_HEIGHT)
    val ncomp = bufn_get32(meta, META_NCOMP)
    val color = jpeg_color_space(meta)
in
    render_scanlines_loop(meta, planes, out_buf, lb0, lb1, lb2, lb3, w, nat_of(h), ncomp, color, 0)
end

fun process_marker{c:nat}(
    src: !BufN(c),
    nsrc: int,
    bst: &JpgBits >> _,
    meta: !BufN(512),
    dqt: !BufN(1024),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    m: int
): bool =
    if ieq(m, JPG_MARK_DQT) then
        parse_dqt(src, nsrc, bst, dqt)
    else if ieq(m, JPG_MARK_DHT) then
        parse_dht(src, nsrc, bst, hdc, hac, fab)
    else if ieq(m, JPG_MARK_DRI) then
        parse_dri(src, nsrc, bst, meta)
    else if ieq(m, JPG_MARK_APP0) orelse ieq(m, JPG_MARK_APP14) then
        parse_color_marker(src, nsrc, bst, meta, m)
    else
        skip_marker_segment(src, nsrc, bst)

(* Every iteration reads a marker and a segment, so the cursor strictly
   advances; nsrc - p is the measure. *)
fun find_sof_loop{c:nat}{n,p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    nsrc: int(n),
    p: int(p),
    bst: &JpgBits >> _,
    meta: !BufN(512),
    dqt: !BufN(1024),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192)
): bool = let
    val m = get_marker(src, nsrc, bst)
in
    if ieq(m, JPG_MARK_SOF0) orelse ieq(m, JPG_MARK_SOF1) then
        parse_sof(src, nsrc, bst, meta, 0)
    else if ieq(m, JPG_MARK_SOF2) then
        parse_sof(src, nsrc, bst, meta, 1)
    else if ieq(m, JPG_MARK_EOI) orelse ieq(m, JPG_MARK_NONE) then
        false
    else let
        val ok = process_marker(src, nsrc, bst, meta, dqt, hdc, hac, fab, m)
    in
        if not(ok) then
            false
        else let
            val np = airlock_int(bst.src_pos)
        in
            if np <= p then
                false
            else if np > nsrc then
                false
            else
                find_sof_loop(src, nsrc, np, bst, meta, dqt, hdc, hac, fab)
        end
    end
end

fun find_sof{c:nat}(
    src: !BufN(c),
    nsrc: int,
    bst: &JpgBits >> _,
    meta: !BufN(512),
    dqt: !BufN(1024),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192)
): bool = let
    val n = nat_of(nsrc)
    val p = nat_of(bst.src_pos)
in
    if p <= n then
        find_sof_loop(src, n, p, bst, meta, dqt, hdc, hac, fab)
    else
        false
end

(* Entropy-coded junk after a scan: the cursor strictly advances towards
   nsrc. The stream position is written back on every exit. *)
fun skip_jpeg_junk_loop{c:nat}{n,p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    nsrc: int(n),
    pos: int(p),
    bst: &JpgBits >> _
): int =
    if pos >= nsrc then let
        val () = bst.src_pos := pos
    in
        JPG_MARK_NONE
    end else let
        val x = src_byte(src, pos)
    in
        if ine(x, 255) then
            skip_jpeg_junk_loop(src, nsrc, pos + 1, bst)
        else let
            val res = skip_ff_bytes(src, nsrc, pos + 1)
            val rp = airlock_int(res.pos)
        in
            if ine(res.mark, 0) andalso ine(res.mark, JPG_MARK_NONE) then let
                val () = bst.src_pos := rp
            in
                res.mark
            end else if rp <= pos then let
                val () = bst.src_pos := rp
            in
                JPG_MARK_NONE
            end else if rp > nsrc then let
                val () = bst.src_pos := rp
            in
                JPG_MARK_NONE
            end else
                skip_jpeg_junk_loop(src, nsrc, rp, bst)
        end
    end

fun skip_jpeg_junk{c:nat}(src: !BufN(c), nsrc: int, bst: &JpgBits >> _): int = let
    val n = nat_of(nsrc)
    val p = nat_of(bst.src_pos)
in
    if p <= n then
        skip_jpeg_junk_loop(src, n, p, bst)
    else
        JPG_MARK_NONE
end

fun decode_prog_single_loop{c:nat}{nk:nat}{bw,bh,bx,by:nat | bx <= bw; by <= bh} .<bh-by,bw-bx>. (
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    coeffs: !BufN(nk),
    c_idx: int,
    bx: int(bx),
    by: int(by),
    bw: int(bw),
    bh: int(bh),
    bst: &JpgBits >> _,
    sst: &ScanState >> _
): bool =
    if by >= bh then
        true
    else if bx >= bw then
        decode_prog_single_loop(
            src,
            nsrc,
            meta,
            hdc,
            hac,
            fab,
            coeffs,
            c_idx,
            0,
            by + 1,
            bw,
            bh,
            bst,
            sst
        )
    else let
        val ok =
            decode_prog_block_at(src, nsrc, meta, hdc, hac, fab, coeffs, c_idx, bx, by, bst, sst)
    in
        if not(ok) then
            false
        else let
            val rst_ok = check_restart(src, nsrc, meta, bst, sst, scan_has_more(bx, by, bw, bh))
        in
            if not(rst_ok) then
                false
            else
                decode_prog_single_loop(
                    src,
                    nsrc,
                    meta,
                    hdc,
                    hac,
                    fab,
                    coeffs,
                    c_idx,
                    bx + 1,
                    by,
                    bw,
                    bh,
                    bst,
                    sst
                )
        end
    end

fun reset_entropy_for_scan(meta: !BufN(512), bst: &JpgBits >> _): void = let
    val () = bst.code_buf := 0
    val () = bst.code_bits := 0
    val () = bst.nomore := 0
    val () = bst.marker := JPG_MARK_NONE
    val () = comp_set(meta, 0, COMP_DC_PRED, 0)
    val () = comp_set(meta, 1, COMP_DC_PRED, 0)
    val () = comp_set(meta, 2, COMP_DC_PRED, 0)
    val () = comp_set(meta, 3, COMP_DC_PRED, 0)
in
    ()
end

fun decode_prog_single_comp{c:nat}{nk:nat}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    coeffs: !BufN(nk),
    bst: &JpgBits >> _,
    sst: &ScanState >> _
): bool = let
    val c_idx = order_get(meta, 0)
    val cx = comp_get(meta, c_idx, COMP_X)
    val cy = comp_get(meta, c_idx, COMP_Y)
    val bw = nat_of(ishr(iadd(cx, 7), 3))
    val bh = nat_of(ishr(iadd(cy, 7), 3))
in
    decode_prog_single_loop(src, nsrc, meta, hdc, hac, fab, coeffs, c_idx, 0, 0, bw, bh, bst, sst)
end

fun decode_one_prog_scan{c:nat}{nk:nat}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    coeffs: !BufN(nk),
    bst: &JpgBits >> _
): bool = let
    val () = reset_entropy_for_scan(meta, bst)
    val ns = bufn_get32(meta, META_SCAN_N)
    val ri = bufn_get32(meta, META_RESTART_INTERVAL)
    var sst: ScanState = scan_state_init(ri)
in
    if ieq(ns, 1) then
        decode_prog_single_comp(src, nsrc, meta, hdc, hac, fab, coeffs, bst, sst)
    else let
        val mcu_x = bufn_get32(meta, META_MCU_X)
        val mcu_y = bufn_get32(meta, META_MCU_Y)
    in
        decode_prog_scan_loop(
            src,
            nsrc,
            meta,
            hdc,
            hac,
            fab,
            coeffs,
            0,
            0,
            nat_of(mcu_x),
            nat_of(mcu_y),
            ns,
            bst,
            sst
        )
    end
end

fun get_marker_after_scan{c:nat}(src: !BufN(c), nsrc: int, bst: &JpgBits >> _): int = let
    val m0 =
        if bst.marker <> JPG_MARK_NONE then
            bst.marker
        else
            skip_jpeg_junk(src, nsrc, bst)
    val () = bst.marker := JPG_MARK_NONE
in
    if is_restart_marker(m0) then
        get_marker(src, nsrc, bst)
    else
        m0
end

fun prog_scan_step{c:nat}{nk:nat}(
    src: !BufN(c),
    nsrc: int,
    bst: &JpgBits >> _,
    meta: !BufN(512),
    dqt: !BufN(1024),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    coeffs: !BufN(nk),
    m: int,
    m_next: &int >> _
): bool =
    if ieq(m, JPG_MARK_SOS) then let
        val ok_sos = parse_sos(src, nsrc, bst, meta)
    in
        if not(ok_sos) then
            false
        else let
            val ok = decode_one_prog_scan(src, nsrc, meta, hdc, hac, fab, coeffs, bst)
            val () = m_next := get_marker_after_scan(src, nsrc, bst)
        in
            ok
        end
    end else let
        val ok = process_marker(src, nsrc, bst, meta, dqt, hdc, hac, fab, m)
        val () = m_next := get_marker(src, nsrc, bst)
    in
        ok
    end

(* Every iteration consumes a marker segment or a scan, so the stream
   position strictly advances; nsrc - p is the measure. *)
fun prog_scans_loop{c:nat}{nk:nat}{n,p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    nsrc: int(n),
    p: int(p),
    bst: &JpgBits >> _,
    meta: !BufN(512),
    dqt: !BufN(1024),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    coeffs: !BufN(nk),
    m: int
): bool =
    if ieq(m, JPG_MARK_EOI) orelse ieq(m, JPG_MARK_NONE) then
        true
    else let
        var m_next: int = JPG_MARK_NONE
        val ok = prog_scan_step(src, nsrc, bst, meta, dqt, hdc, hac, fab, coeffs, m, m_next)
        val np = airlock_int(bst.src_pos)
    in
        if not(ok) then
            false
        else if np <= p then
            false
        else if np > nsrc then
            false
        else
            prog_scans_loop(src, nsrc, np, bst, meta, dqt, hdc, hac, fab, coeffs, m_next)
    end

fun prog_scans{c:nat}{nk:nat}(
    src: !BufN(c),
    nsrc: int,
    bst: &JpgBits >> _,
    meta: !BufN(512),
    dqt: !BufN(1024),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    coeffs: !BufN(nk),
    m: int
): bool = let
    val n = nat_of(nsrc)
    val p = nat_of(bst.src_pos)
in
    if p <= n then
        prog_scans_loop(src, n, p, bst, meta, dqt, hdc, hac, fab, coeffs, m)
    else
        false
end

#include "data_image/private/img_jpg/jpeg_baseline.hats"

fun render_rgba_output{np,no:nat}(
    meta: !BufN(512),
    planes: !BufN(np),
    out_buf: !BufN(no),
    w: int
): bool = let
    val [n0:int] lb0 = buf_index_open(buf_make(iadd(w, JPG_MAX_SAMPLE_FACTOR)))
    val [n1:int] lb1 = buf_index_open(buf_make(iadd(w, JPG_MAX_SAMPLE_FACTOR)))
    val [n2:int] lb2 = buf_index_open(buf_make(iadd(w, JPG_MAX_SAMPLE_FACTOR)))
    val [n3:int] lb3 = buf_index_open(buf_make(iadd(w, JPG_MAX_SAMPLE_FACTOR)))
    val ok = resample_image_to_rgba(meta, planes, out_buf, lb0, lb1, lb2, lb3)
    val () = bufn_free(lb0)
    val () = bufn_free(lb1)
    val () = bufn_free(lb2)
    val () = bufn_free(lb3)
in
    ok
end

fun decode_image_pass{c,np:nat}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    dqt: !BufN(1024),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    val_b: !BufN(256),
    blk_data: !BufN(256),
    planes: !BufN(np),
    prog: int,
    ps_coeff_words: int,
    bst: &JpgBits >> _
): bool =
    if prog <> 0 then let
        val [nk:int] coeffs = buf_index_open(buf_make(imul(ps_coeff_words, 4)))
        val m = get_marker(src, nsrc, bst)
        val ok0 = prog_scans(src, nsrc, bst, meta, dqt, hdc, hac, fab, coeffs, m)
        val ok =
            if ok0 then
                finish_prog_all(meta, coeffs, planes, dqt, val_b)
            else
                false
        val () = bufn_free(coeffs)
    in
        ok
    end else
        decode_baseline_all(src, nsrc, meta, hdc, hac, fab, dqt, planes, val_b, blk_data, bst)

fun finish_and_render{np:nat}(
    meta: !BufN(512),
    planes: !BufN(np),
    ok: bool,
    wout: &int >> _,
    hout: &int >> _
): Buf =
    if not(ok) then let
        val () = wout := 0
        val () = hout := 0
    in
        buf_make(4)
    end else let
        val w = bufn_get32(meta, META_WIDTH)
        val h = bufn_get32(meta, META_HEIGHT)
        val size_bytes = imul(imul(w, h), JPG_COLOR_CHANNELS)
        val [no:int] out_buf = buf_index_open(buf_make(size_bytes))
        val rendered = render_rgba_output(meta, planes, out_buf, w)
        val sb = airlock_int(size_bytes)
        val sized =
            if sb >= 0 then (
                if sb <= bufn_capacity(out_buf) then let
                    val () = bufn_set_len(out_buf, sb)
                in
                    true
                end else
                    false
            ) else
                false
    in
        if rendered andalso sized then let
            val () = wout := w
            val () = hout := h
        in
            buf_index_close(out_buf)
        end else let
            val () = bufn_free(out_buf)
            val () = wout := 0
            val () = hout := 0
        in
            buf_make(4)
        end
    end

fun stbi_jpeg_decode_buffers{c:nat}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    dqt: !BufN(1024),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    val_b: !BufN(256),
    blk_data: !BufN(256),
    bst: &JpgBits >> _,
    wout: &int >> _,
    hout: &int >> _
): Buf = let
    val sof_ok = find_sof(src, nsrc, bst, meta, dqt, hdc, hac, fab)
in
    if not(sof_ok) then let
        val () = wout := 0
        val () = hout := 0
    in
        buf_make(4)
    end else let
        val ncomp = bufn_get32(meta, META_NCOMP)
        val prog = bufn_get32(meta, META_PROGRESSIVE)
        val ps = calc_plane_offsets(meta, ncomp)
        val [np:int] planes = buf_index_open(buf_make(ps.plane_bytes))
        val ok = decode_image_pass(
            src,
            nsrc,
            meta,
            dqt,
            hdc,
            hac,
            fab,
            val_b,
            blk_data,
            planes,
            prog,
            ps.coeff_words,
            bst
        )
        val res = finish_and_render(meta, planes, ok, wout, hout)
        val () = bufn_free(planes)
    in
        res
    end
end

fun alloc_and_decode_jpg{c:nat}(
    src: !BufN(c),
    nsrc: int,
    wout: &int >> _,
    hout: &int >> _
): Buf = let
    var bst: JpgBits = bitstream_init(2)
    val meta = bufn_make(512)
    val dqt = bufn_make(1024)
    val () = bufn_set32(meta, META_APP14, JPG_ADOBE_UNKNOWN)
    val hdc = bufn_make(21056)
    val hac = bufn_make(21056)
    val fab = bufn_make(8192)
    val val_b = bufn_make(256)
    val blk_data = bufn_make(256)
    val res = stbi_jpeg_decode_buffers(
        src,
        nsrc,
        meta,
        dqt,
        hdc,
        hac,
        fab,
        val_b,
        blk_data,
        bst,
        wout,
        hout
    )
    val () = bufn_free(meta)
    val () = bufn_free(dqt)
    val () = bufn_free(hdc)
    val () = bufn_free(hac)
    val () = bufn_free(fab)
    val () = bufn_free(val_b)
    val () = bufn_free(blk_data)
in
    res
end

fun stbi_jpeg_decode_entry{c:nat}(
    src: !BufN(c),
    nsrc: int,
    wout: &int >> _,
    hout: &int >> _
): Buf = let
    val is_valid =
        igt(nsrc, 3) andalso ieq(src_byte(src, 0), 255) andalso ieq(src_byte(src, 1), 216)
in
    if not(is_valid) then let
        val () = wout := 0
        and () = hout := 0
    in
        buf_make(4)
    end else
        alloc_and_decode_jpg(src, nsrc, wout, hout)
end

#endif
