#ifndef ANTHRACITE_STB_JPG_DECODE_HATS
#define ANTHRACITE_STB_JPG_DECODE_HATS

(* One block of an MCU: its coefficients into blk_data, then its 8x8 samples
   into the component's plane (stride w2, at byte poff) at column px, row py. *)
fun decode_mcu_subblock
    {n:jpg_len}
    {c:nat}
    {np:nat}
    {px,py:nat | px <= JPG_PIXEL_MAX; py <= JPG_PIXEL_MAX}
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: !BufN(1024),
    planes: !BufN(np),
    val_b: !BufN(256),
    blk_data: !BufN(256),
    c_idx: JpgSel,
    tq: JpgSel,
    w2: JpgPlaneSide,
    poff: JpgPlaneOff,
    px: int(px),
    py: int(py),
    bst: &JpgBits(n) >> _
): bool = let
    val ok =
        decode_block_baseline(src, nsrc, hdr, hf, hs, hl, fac, dqt, c_idx, tq, blk_data, 0, bst)
in
    if not(ok) then
        false
    else let
        val (pf | row) = arith_mul_bounded{JPG_PIXEL_MAX,JPG_PLANE_SIDE_MAX}(py, w2)
        prval () = arith_mul_nat_bound{JPG_PIXEL_MAX,JPG_PLANE_SIDE_MAX}(pf)
    in
        stbi_idct_block(planes, poff + row + px, w2, blk_data, 0, val_b)
    end
end

(* The block column (or row) of block x of MCU m in a component with factor f:
   m * f + x, below 4096. *)
fun mcu_block{m,f,x:nat | m < JPG_MCU_MAX; f <= 4; x < f}(
    m: int(m),
    f: int(f),
    x: int(x)
): [b:nat | b <= JPG_BLOCK_MAX] int(b) = let
    val (pf | mf) = arith_mul_bounded{JPG_MCU_MAX - 1,4}(m, f)
    prval () = arith_mul_nat_bound{JPG_MCU_MAX - 1,4}(pf)
in
    mf + x
end

(* A component of an MCU is ch x cv blocks, visited row by row: the row
   counter is the leading measure and the column counter the second one. *)
fun decode_mcu_comp_y
    {n:jpg_len}
    {c:nat}
    {np:nat}
    {ch,cv,y,x:nat | y <= cv; x <= ch; ch <= 4; cv <= 4}
    {mx,my:nat | mx < JPG_MCU_MAX; my < JPG_MCU_MAX}
    .<cv-y,ch-x>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: !BufN(1024),
    planes: !BufN(np),
    val_b: !BufN(256),
    blk_data: !BufN(256),
    c_idx: JpgSel,
    tq: JpgSel,
    w2: JpgPlaneSide,
    poff: JpgPlaneOff,
    mx: int(mx),
    my: int(my),
    ch: int(ch),
    cv: int(cv),
    y: int(y),
    x: int(x),
    bst: &JpgBits(n) >> _
): bool =
    if y >= cv then
        true
    else if x >= ch then
        decode_mcu_comp_y(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            dqt,
            planes,
            val_b,
            blk_data,
            c_idx,
            tq,
            w2,
            poff,
            mx,
            my,
            ch,
            cv,
            y + 1,
            0,
            bst
        )
    else let
        val px = 8 * mcu_block(mx, ch, x)
        val py = 8 * mcu_block(my, cv, y)
        val ok = decode_mcu_subblock(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            dqt,
            planes,
            val_b,
            blk_data,
            c_idx,
            tq,
            w2,
            poff,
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
                hdr,
                hf,
                hs,
                hl,
                fac,
                dqt,
                planes,
                val_b,
                blk_data,
                c_idx,
                tq,
                w2,
                poff,
                mx,
                my,
                ch,
                cv,
                y,
                x + 1,
                bst
            )
    end

fun decode_mcu_comp{n:jpg_len}{c:nat}{np:nat}{mx,my:nat | mx < JPG_MCU_MAX; my < JPG_MCU_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: !BufN(1024),
    planes: !BufN(np),
    val_b: !BufN(256),
    blk_data: !BufN(256),
    c_idx: JpgSel,
    mx: int(mx),
    my: int(my),
    bst: &JpgBits(n) >> _
): bool = let
    val cp = jpg_comp(hdr, c_idx)
in
    decode_mcu_comp_y(
        src,
        nsrc,
        hdr,
        hf,
        hs,
        hl,
        fac,
        dqt,
        planes,
        val_b,
        blk_data,
        c_idx,
        cp.tq,
        cp.w2,
        cp.plane_off,
        mx,
        my,
        cp.h,
        cp.v,
        0,
        0,
        bst
    )
end

fun decode_mcu_comps
    {n:jpg_len}
    {c:nat}
    {np:nat}
    {mx,my:nat | mx < JPG_MCU_MAX; my < JPG_MCU_MAX}
    {ns,k:nat | k <= ns; ns <= 4}
    .<ns-k>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: !BufN(1024),
    planes: !BufN(np),
    val_b: !BufN(256),
    blk_data: !BufN(256),
    mx: int(mx),
    my: int(my),
    ns: int(ns),
    k: int(k),
    bst: &JpgBits(n) >> _
): bool =
    if k >= ns then
        true
    else let
        val c_idx = jpg_order(hdr, k)
        val ok = decode_mcu_comp(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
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
                hdr,
                hf,
                hs,
                hl,
                fac,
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

fun decode_baseline_scan_loop
    {n:jpg_len}
    {c:nat}
    {np:nat}
    {mcu_x,mcu_y,mx,my:nat | mx <= mcu_x; my <= mcu_y; mcu_x <= JPG_MCU_MAX; mcu_y <= JPG_MCU_MAX}
    .<mcu_y-my,mcu_x-mx>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: !BufN(1024),
    planes: !BufN(np),
    val_b: !BufN(256),
    blk_data: !BufN(256),
    mx: int(mx),
    my: int(my),
    mcu_x: int(mcu_x),
    mcu_y: int(mcu_y),
    ns: JpgCount,
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool =
    if my >= mcu_y then
        true
    else if mx >= mcu_x then
        decode_baseline_scan_loop(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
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
        val ok = decode_mcu_comps(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            dqt,
            planes,
            val_b,
            blk_data,
            mx,
            my,
            ns,
            0,
            bst
        )
    in
        if not(ok) then
            false
        else let
            val rst_ok =
                check_restart(src, nsrc, hdr, bst, sst, scan_has_more(mx, my, mcu_x, mcu_y))
        in
            if not(rst_ok) then
                false
            else
                decode_baseline_scan_loop(
                    src,
                    nsrc,
                    hdr,
                    hf,
                    hs,
                    hl,
                    fac,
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

fun decode_prog_block_in{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nd),
    c_idx: JpgSel,
    dbase: int(db),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool =
    if hdr.spec_start = 0 then
        decode_block_prog_dc(src, nsrc, hdr, hf, hs, hl, c_idx, coeffs, dbase, bst)
    else
        decode_block_prog_ac(src, nsrc, hdr, hf, hs, hl, fac, c_idx, coeffs, dbase, bst, sst)

(* The coefficient word of block (bx, by) of a component: its blocks start at
   word coff (the plane offset), cw = w2 / 8 blocks per row, 64 words each. *)
fun coeff_block_word{bx,by:nat | bx <= JPG_BLOCK_MAX; by <= JPG_BLOCK_MAX}(
    coff: JpgPlaneOff,
    w2: JpgPlaneSide,
    bx: int(bx),
    by: int(by)
): [d:nat | d <= JPG_PLANES_MAX + 64 * (JPG_BLOCK_MAX + JPG_BLOCK_MAX * 1026)] int(d) = let
    val cw = w2 / 8
    val (pf | rows) = arith_mul_bounded{JPG_BLOCK_MAX,1026}(by, cw)
    prval () = arith_mul_nat_bound{JPG_BLOCK_MAX,1026}(pf)
in
    coff + 64 * (bx + rows)
end

(* False when the block does not fit the coefficient buffer: the image is
   rejected. 4 * dbase + 256 <= capacity, compared without forming the
   product. *)
fun decode_prog_block_at
    {n:jpg_len}
    {c:nat}
    {nk:nat}
    {bx,by:nat | bx <= JPG_BLOCK_MAX; by <= JPG_BLOCK_MAX}
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    c_idx: JpgSel,
    w2: JpgPlaneSide,
    coff: JpgPlaneOff,
    bx: int(bx),
    by: int(by),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool = let
    val dbase = coeff_block_word(coff, w2, bx, by)
in
    if dbase + 64 <= bufn_capacity(coeffs) / 4 then
        decode_prog_block_in(src, nsrc, hdr, hf, hs, hl, fac, coeffs, c_idx, dbase, bst, sst)
    else
        false
end

fun decode_prog_mcu_comp
    {n:jpg_len}
    {c:nat}
    {nk:nat}
    {ch,cv,y,x:nat | y <= cv; x <= ch; ch <= 4; cv <= 4}
    {mx,my:nat | mx < JPG_MCU_MAX; my < JPG_MCU_MAX}
    .<cv-y,ch-x>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    c_idx: JpgSel,
    w2: JpgPlaneSide,
    coff: JpgPlaneOff,
    mx: int(mx),
    my: int(my),
    ch: int(ch),
    cv: int(cv),
    y: int(y),
    x: int(x),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool =
    if y >= cv then
        true
    else if x >= ch then
        decode_prog_mcu_comp(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            coeffs,
            c_idx,
            w2,
            coff,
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
        val bx = mcu_block(mx, ch, x)
        val by = mcu_block(my, cv, y)
        val ok = decode_prog_block_at(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            coeffs,
            c_idx,
            w2,
            coff,
            bx,
            by,
            bst,
            sst
        )
    in
        if not(ok) then
            false
        else
            decode_prog_mcu_comp(
                src,
                nsrc,
                hdr,
                hf,
                hs,
                hl,
                fac,
                coeffs,
                c_idx,
                w2,
                coff,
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

fun decode_prog_mcu_one{n:jpg_len}{c:nat}{nk:nat}{mx,my:nat | mx < JPG_MCU_MAX; my < JPG_MCU_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    c_idx: JpgSel,
    mx: int(mx),
    my: int(my),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool = let
    val cp = jpg_comp(hdr, c_idx)
in
    decode_prog_mcu_comp(
        src,
        nsrc,
        hdr,
        hf,
        hs,
        hl,
        fac,
        coeffs,
        c_idx,
        cp.w2,
        cp.plane_off,
        mx,
        my,
        cp.h,
        cp.v,
        0,
        0,
        bst,
        sst
    )
end

fun decode_prog_mcu_comps
    {n:jpg_len}
    {c:nat}
    {nk:nat}
    {mx,my:nat | mx < JPG_MCU_MAX; my < JPG_MCU_MAX}
    {ns,k:nat | k <= ns; ns <= 4}
    .<ns-k>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    mx: int(mx),
    my: int(my),
    ns: int(ns),
    k: int(k),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool =
    if k >= ns then
        true
    else let
        val c_idx = jpg_order(hdr, k)
        val ok =
            decode_prog_mcu_one(src, nsrc, hdr, hf, hs, hl, fac, coeffs, c_idx, mx, my, bst, sst)
    in
        if not(ok) then
            false
        else
            decode_prog_mcu_comps(
                src,
                nsrc,
                hdr,
                hf,
                hs,
                hl,
                fac,
                coeffs,
                mx,
                my,
                ns,
                k + 1,
                bst,
                sst
            )
    end

fun decode_prog_scan_loop
    {n:jpg_len}
    {c:nat}
    {nk:nat}
    {mcu_x,mcu_y,mx,my:nat | mx <= mcu_x; my <= mcu_y; mcu_x <= JPG_MCU_MAX; mcu_y <= JPG_MCU_MAX}
    .<mcu_y-my,mcu_x-mx>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    mx: int(mx),
    my: int(my),
    mcu_x: int(mcu_x),
    mcu_y: int(mcu_y),
    ns: JpgCount,
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool =
    if my >= mcu_y then
        true
    else if mx >= mcu_x then
        decode_prog_scan_loop(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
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
        val ok =
            decode_prog_mcu_comps(src, nsrc, hdr, hf, hs, hl, fac, coeffs, mx, my, ns, 0, bst, sst)
    in
        if not(ok) then
            false
        else let
            val rst_ok =
                check_restart(src, nsrc, hdr, bst, sst, scan_has_more(mx, my, mcu_x, mcu_y))
        in
            if not(rst_ok) then
                false
            else
                decode_prog_scan_loop(
                    src,
                    nsrc,
                    hdr,
                    hf,
                    hs,
                    hl,
                    fac,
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

(* The end of a progressive image: block (bx, by) of a component dequantized
   and transformed into its plane. One capacity check covers both. *)
fun finish_prog_comp_block{np,nk:nat}{bx,by:nat | bx < JPG_MCU_MAX; by < JPG_MCU_MAX}(
    coeffs: !BufN(nk),
    planes: !BufN(np),
    dqt: !BufN(1024),
    val_b: !BufN(256),
    w2: JpgPlaneSide,
    poff: JpgPlaneOff,
    tq: JpgSel,
    bx: int(bx),
    by: int(by)
): bool = let
    val sbase = coeff_block_word(poff, w2, bx, by)
    val (pf | row) = arith_mul_bounded{JPG_PIXEL_MAX,JPG_PLANE_SIDE_MAX}(8 * by, w2)
    prval () = arith_mul_nat_bound{JPG_PIXEL_MAX,JPG_PLANE_SIDE_MAX}(pf)
    val dbase = poff + row + 8 * bx
in
    if sbase + 64 <= bufn_capacity(coeffs) / 4 then (
        if dequantize_bn(coeffs, sbase, dqt, tq) then
            stbi_idct_block(planes, dbase, w2, coeffs, sbase, val_b)
        else
            false
    ) else
        false
end

fun finish_prog_blocks_loop
    {np:nat}
    {nk:nat}
    {cw,ch,bx,by:nat | bx <= cw; by <= ch; cw <= JPG_MCU_MAX; ch <= JPG_MCU_MAX}
    .<ch-by,cw-bx>.
(
    coeffs: !BufN(nk),
    planes: !BufN(np),
    dqt: !BufN(1024),
    val_b: !BufN(256),
    w2: JpgPlaneSide,
    poff: JpgPlaneOff,
    tq: JpgSel,
    cw: int(cw),
    ch: int(ch),
    bx: int(bx),
    by: int(by)
): bool =
    if by >= ch then
        true
    else if bx >= cw then
        finish_prog_blocks_loop(coeffs, planes, dqt, val_b, w2, poff, tq, cw, ch, 0, by + 1)
    else if finish_prog_comp_block(coeffs, planes, dqt, val_b, w2, poff, tq, bx, by) then
        finish_prog_blocks_loop(coeffs, planes, dqt, val_b, w2, poff, tq, cw, ch, bx + 1, by)
    else
        false

(* The 8x8 blocks that cover a side of a samples. *)
fun side_blocks{a:int | 1 <= a; a <= JPG_SIDE_MAX}(
    a: int(a)
): [b:int | 1 <= b; b <= JPG_MCU_MAX] int(b) = (a + 7) / 8

fun finish_prog_comp{np:nat}{nk:nat}(
    coeffs: !BufN(nk),
    planes: !BufN(np),
    dqt: !BufN(1024),
    val_b: !BufN(256),
    cp: JpgComp
): bool =
    finish_prog_blocks_loop(
        coeffs,
        planes,
        dqt,
        val_b,
        cp.w2,
        cp.plane_off,
        cp.tq,
        side_blocks(cp.x),
        side_blocks(cp.y),
        0,
        0
    )

fun finish_prog_comps_loop{np:nat}{nk:nat}{k,i:nat | i <= k; k <= 4} .<k-i>. (
    hdr: &JpgHeader,
    coeffs: !BufN(nk),
    planes: !BufN(np),
    dqt: !BufN(1024),
    val_b: !BufN(256),
    ncomp: int(k),
    i: int(i)
): bool =
    if i >= ncomp then
        true
    else if finish_prog_comp(coeffs, planes, dqt, val_b, jpg_comp(hdr, i)) then
        finish_prog_comps_loop(hdr, coeffs, planes, dqt, val_b, ncomp, i + 1)
    else
        false

fun finish_prog_all{np:nat}{nk:nat}(
    hdr: &JpgHeader,
    coeffs: !BufN(nk),
    planes: !BufN(np),
    dqt: !BufN(1024),
    val_b: !BufN(256)
): bool = finish_prog_comps_loop(hdr, coeffs, planes, dqt, val_b, hdr.ncomp, 0)

typedef JpgRow = [r:nat | r < JPG_SIDE_MAX] int(r)

typedef ResampleRows = @{
    near_y = JpgRow,
    far_y = JpgRow
}

(* The row above r, or r itself at the top. *)
fun row_above(r: JpgRow): JpgRow = if r > 0 then r - 1 else 0

(* The row below r, or r itself at the bottom of a plane of cy rows. *)
fun row_below(r: JpgRow, cy: JpgSide): JpgRow = if r + 1 < cy then r + 1 else r

fun calc_resample_rows_v2{j:nat | j < JPG_SIDE_MAX}(j: int(j), cy: JpgSide): ResampleRows = let
    val yn = j / 2
in
    if j % 2 = 0 then
        @{near_y = yn, far_y = row_above(yn)}
    else
        @{near_y = yn, far_y = row_below(yn, cy)}
end

fun calc_resample_rows{j:nat | j < JPG_SIDE_MAX}(
    j: int(j),
    vs: JpgFactor,
    cy: JpgSide
): ResampleRows =
    if vs = 1 then
        @{near_y = j, far_y = j}
    else if vs = 2 then
        calc_resample_rows_v2(j, cy)
    else let
        (* Generic resampling is nearest-neighbour, without the v2 filter. *)
        val q = (if vs = 3 then j / 3 else j / 4): JpgRow
        val y0: JpgRow = if q < cy - 1 then q else cy - 1
    in
        @{near_y = y0, far_y = y0}
    end

(* The byte offset of row r of a component's plane. *)
fun plane_row_off(poff: JpgPlaneOff, r: JpgRow, w2: JpgPlaneSide): JpgRowOff = let
    val (pf | o) = arith_mul_bounded{JPG_SIDE_MAX,JPG_PLANE_SIDE_MAX}(r, w2)
    prval () = arith_mul_nat_bound{JPG_SIDE_MAX,JPG_PLANE_SIDE_MAX}(pf)
in
    poff + o
end

fun resample_comp_line{np,nl:nat}{j:nat | j < JPG_SIDE_MAX}(
    planes: !BufN(np),
    lbuf: !BufN(nl),
    cp: JpgComp,
    j: int(j),
    w: JpgSide
): bool = let
    val hs = cp.hs
    val vs = cp.vs
    val w2 = cp.w2
    val poff = cp.plane_off
    val rr = calc_resample_rows(j, vs, cp.y)
    val noff = plane_row_off(poff, rr.near_y, w2)
    val foff = plane_row_off(poff, rr.far_y, w2)
in
    resample_row_bn(lbuf, planes, noff, foff, ceil_by_factor(w, hs), hs, vs)
end

fun render_scanline{np:nat}{no:nat}{w:int | 1 <= w; w <= JPG_SIDE_MAX}{j:nat | j < JPG_SIDE_MAX}(
    hdr: &JpgHeader,
    planes: !BufN(np),
    out_buf: !BufN(no),
    lb0: !BufN(w + 4),
    lb1: !BufN(w + 4),
    lb2: !BufN(w + 4),
    lb3: !BufN(w + 4),
    w: int(w),
    ncomp: JpgCount,
    color: JpegColorSpace,
    j: int(j)
): bool = let
    val ok0 = resample_comp_line(planes, lb0, hdr.c0, j, w)
    val ok1 =
        if ncomp >= 3 then
            resample_comp_line(planes, lb1, hdr.c1, j, w)
        else
            true
    val ok2 =
        if ncomp >= 3 then
            resample_comp_line(planes, lb2, hdr.c2, j, w)
        else
            true
    val ok3 =
        if ncomp = JPG_MAX_COMPONENTS then
            resample_comp_line(planes, lb3, hdr.c3, j, w)
        else
            true
    val (pf | jw) = arith_mul_bounded{JPG_SIDE_MAX,JPG_SIDE_MAX}(j, w)
    prval () = arith_mul_nat_bound{JPG_SIDE_MAX,JPG_SIDE_MAX}(pf)
in
    if ok0 andalso ok1 andalso ok2 andalso ok3 then
        jpeg_render_row_bn(out_buf, JPG_COLOR_CHANNELS * jw, lb0, lb1, lb2, lb3, w, color)
    else
        false
end

fun render_scanlines_loop
    {np:nat}
    {no:nat}
    {w:int | 1 <= w; w <= JPG_SIDE_MAX}
    {h,j:nat | j <= h; h <= JPG_SIDE_MAX}
    .<h-j>.
(
    hdr: &JpgHeader,
    planes: !BufN(np),
    out_buf: !BufN(no),
    lb0: !BufN(w + 4),
    lb1: !BufN(w + 4),
    lb2: !BufN(w + 4),
    lb3: !BufN(w + 4),
    w: int(w),
    h: int(h),
    ncomp: JpgCount,
    color: JpegColorSpace,
    j: int(j)
): bool =
    if j >= h then
        true
    else if render_scanline(hdr, planes, out_buf, lb0, lb1, lb2, lb3, w, ncomp, color, j) then
        render_scanlines_loop(hdr, planes, out_buf, lb0, lb1, lb2, lb3, w, h, ncomp, color, j + 1)
    else
        false

fun process_marker{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader,
    dqt: !BufN(1024),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    m: int
): bool =
    if ieq(m, JPG_MARK_DQT) then
        parse_dqt(src, nsrc, bst, dqt)
    else if ieq(m, JPG_MARK_DHT) then
        parse_dht(src, nsrc, bst, hf, hs, hl, fac)
    else if ieq(m, JPG_MARK_DRI) then
        parse_dri(src, nsrc, bst, hdr)
    else if ieq(m, JPG_MARK_APP0) orelse ieq(m, JPG_MARK_APP14) then
        parse_color_marker(src, nsrc, bst, hdr, m)
    else
        skip_marker_segment(src, nsrc, bst)

(* Every iteration reads a marker and a segment, so the cursor strictly
   advances; nsrc - p is the measure. *)
fun find_sof_loop{n:jpg_len}{c:nat}{p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    nsrc: int(n),
    p: int(p),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader,
    dqt: !BufN(1024),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab
): bool = let
    val m = get_marker(src, nsrc, bst)
in
    if ieq(m, JPG_MARK_SOF0) orelse ieq(m, JPG_MARK_SOF1) then
        parse_sof(src, nsrc, bst, hdr, 0)
    else if ieq(m, JPG_MARK_SOF2) then
        parse_sof(src, nsrc, bst, hdr, 1)
    else if ieq(m, JPG_MARK_EOI) orelse ieq(m, JPG_MARK_NONE) then
        false
    else let
        val ok = process_marker(src, nsrc, bst, hdr, dqt, hf, hs, hl, fac, m)
    in
        if not(ok) then
            false
        else let
            val np = bst.src_pos
        in
            if np <= p then
                false
            else
                find_sof_loop(src, nsrc, np, bst, hdr, dqt, hf, hs, hl, fac)
        end
    end
end

fun find_sof{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader,
    dqt: !BufN(1024),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab
): bool = find_sof_loop(src, nsrc, bst.src_pos, bst, hdr, dqt, hf, hs, hl, fac)

(* Entropy-coded junk after a scan: the cursor strictly advances towards
   nsrc. The stream position is written back on every exit. *)
fun skip_jpeg_junk_loop{n:jpg_len}{c:nat}{p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    nsrc: int(n),
    pos: int(p),
    bst: &JpgBits(n) >> _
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
            val rp = res.pos
        in
            if ine(res.mark, 0) andalso ine(res.mark, JPG_MARK_NONE) then let
                val () = bst.src_pos := rp
            in
                res.mark
            end else
                skip_jpeg_junk_loop(src, nsrc, rp, bst)
        end
    end

fun skip_jpeg_junk{n:jpg_len}{c:nat}(src: !BufN(c), nsrc: int(n), bst: &JpgBits(n) >> _): int =
    skip_jpeg_junk_loop(src, nsrc, bst.src_pos, bst)

fun decode_prog_single_loop
    {n:jpg_len}
    {c:nat}
    {nk:nat}
    {bw,bh,bx,by:nat | bx <= bw; by <= bh; bw <= JPG_MCU_MAX; bh <= JPG_MCU_MAX}
    .<bh-by,bw-bx>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    c_idx: JpgSel,
    w2: JpgPlaneSide,
    coff: JpgPlaneOff,
    bx: int(bx),
    by: int(by),
    bw: int(bw),
    bh: int(bh),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool =
    if by >= bh then
        true
    else if bx >= bw then
        decode_prog_single_loop(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            coeffs,
            c_idx,
            w2,
            coff,
            0,
            by + 1,
            bw,
            bh,
            bst,
            sst
        )
    else let
        val ok = decode_prog_block_at(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            coeffs,
            c_idx,
            w2,
            coff,
            bx,
            by,
            bst,
            sst
        )
    in
        if not(ok) then
            false
        else let
            val rst_ok = check_restart(src, nsrc, hdr, bst, sst, scan_has_more(bx, by, bw, bh))
        in
            if not(rst_ok) then
                false
            else
                decode_prog_single_loop(
                    src,
                    nsrc,
                    hdr,
                    hf,
                    hs,
                    hl,
                    fac,
                    coeffs,
                    c_idx,
                    w2,
                    coff,
                    bx + 1,
                    by,
                    bw,
                    bh,
                    bst,
                    sst
                )
        end
    end

fun reset_entropy_for_scan{n:nat}(hdr: &JpgHeader, bst: &JpgBits(n) >> _): void = let
    val () = bst.code_buf := 0u
    val () = bst.code_bits := 0
    val () = bst.nomore := 0
    val () = bst.marker := JPG_MARK_NONE
in
    jpg_preds_reset(hdr)
end

fun decode_prog_single_comp{n:jpg_len}{c:nat}{nk:nat}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool = let
    val c_idx = jpg_order(hdr, 0)
    val cp = jpg_comp(hdr, c_idx)
in
    decode_prog_single_loop(
        src,
        nsrc,
        hdr,
        hf,
        hs,
        hl,
        fac,
        coeffs,
        c_idx,
        cp.w2,
        cp.plane_off,
        0,
        0,
        side_blocks(cp.x),
        side_blocks(cp.y),
        bst,
        sst
    )
end

fun decode_one_prog_scan{n:jpg_len}{c:nat}{nk:nat}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    bst: &JpgBits(n) >> _
): bool = let
    val () = reset_entropy_for_scan{n}(hdr, bst)
    val ns = hdr.scan_n
    var sst: ScanState = scan_state_init(hdr.restart)
in
    if ns = 1 then
        decode_prog_single_comp(src, nsrc, hdr, hf, hs, hl, fac, coeffs, bst, sst)
    else
        decode_prog_scan_loop(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            coeffs,
            0,
            0,
            hdr.mcu_x,
            hdr.mcu_y,
            ns,
            bst,
            sst
        )
end

fun get_marker_after_scan{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
): int = let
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

fun prog_scan_step{n:jpg_len}{c:nat}{nk:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader,
    dqt: !BufN(1024),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    m: int,
    m_next: &int >> _
): bool =
    if ieq(m, JPG_MARK_SOS) then let
        val ok_sos = parse_sos(src, nsrc, bst, hdr)
    in
        if not(ok_sos) then
            false
        else let
            val ok = decode_one_prog_scan(src, nsrc, hdr, hf, hs, hl, fac, coeffs, bst)
            val () = m_next := get_marker_after_scan(src, nsrc, bst)
        in
            ok
        end
    end else let
        val ok = process_marker(src, nsrc, bst, hdr, dqt, hf, hs, hl, fac, m)
        val () = m_next := get_marker(src, nsrc, bst)
    in
        ok
    end

(* Every iteration consumes a marker segment or a scan, so the stream
   position strictly advances; nsrc - p is the measure. *)
fun prog_scans_loop{n:jpg_len}{c:nat}{nk:nat}{p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    nsrc: int(n),
    p: int(p),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader,
    dqt: !BufN(1024),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    m: int
): bool =
    if ieq(m, JPG_MARK_EOI) orelse ieq(m, JPG_MARK_NONE) then
        true
    else let
        var m_next: int = JPG_MARK_NONE
        val ok = prog_scan_step(src, nsrc, bst, hdr, dqt, hf, hs, hl, fac, coeffs, m, m_next)
        val np = bst.src_pos
    in
        if not(ok) then
            false
        else if np <= p then
            false
        else
            prog_scans_loop(src, nsrc, np, bst, hdr, dqt, hf, hs, hl, fac, coeffs, m_next)
    end

fun prog_scans{n:jpg_len}{c:nat}{nk:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader,
    dqt: !BufN(1024),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    m: int
): bool = prog_scans_loop(src, nsrc, bst.src_pos, bst, hdr, dqt, hf, hs, hl, fac, coeffs, m)

#include "data_image/private/img_jpg/jpeg_baseline.hats"

(* Four line buffers of width + 4 bytes (a resampled row of ceil(width / f)
   samples times f fits), then every row of the image. *)
fun render_rgba_output{np,no:nat}(
    hdr: &JpgHeader,
    planes: !BufN(np),
    out_buf: !BufN(no)
): bool = let
    val w = hdr.width
    val lb0 = bufn_make(w + JPG_MAX_SAMPLE_FACTOR)
    val lb1 = bufn_make(w + JPG_MAX_SAMPLE_FACTOR)
    val lb2 = bufn_make(w + JPG_MAX_SAMPLE_FACTOR)
    val lb3 = bufn_make(w + JPG_MAX_SAMPLE_FACTOR)
    val ok = render_scanlines_loop(
        hdr,
        planes,
        out_buf,
        lb0,
        lb1,
        lb2,
        lb3,
        w,
        hdr.height,
        hdr.ncomp,
        jpeg_color_space(hdr),
        0
    )
    val () = bufn_free(lb0)
    val () = bufn_free(lb1)
    val () = bufn_free(lb2)
    val () = bufn_free(lb3)
in
    ok
end

fun decode_image_pass{n:jpg_len}{c,np:nat}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    dqt: !BufN(1024),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    val_b: !BufN(256),
    blk_data: !BufN(256),
    planes: !BufN(np),
    bst: &JpgBits(n) >> _
): bool =
    if hdr.progressive <> 0 then let
        val [nk:int] coeffs = buf_index_open(buf_make(4 * hdr.plane_bytes))
        val m = get_marker(src, nsrc, bst)
        val ok0 = prog_scans(src, nsrc, bst, hdr, dqt, hf, hs, hl, fac, coeffs, m)
        val ok =
            if ok0 then
                finish_prog_all(hdr, coeffs, planes, dqt, val_b)
            else
                false
        val () = bufn_free(coeffs)
    in
        ok
    end else
        decode_baseline_all(src, nsrc, hdr, hf, hs, hl, fac, dqt, planes, val_b, blk_data, bst)

fun jpg_rejected(wout: &int >> _, hout: &int >> _): Buf = let
    val () = wout := 0
    and () = hout := 0
in
    buf_make(4)
end

(* The decoded planes as width * height RGBA pixels. *)
fun render_output{np:nat}(
    hdr: &JpgHeader,
    planes: !BufN(np),
    wout: &int >> _,
    hout: &int >> _
): Buf = let
    val w = hdr.width
    val h = hdr.height
    val (pf | wh) = arith_mul_bounded{JPG_SIDE_MAX,JPG_SIDE_MAX}(w, h)
    prval () = arith_mul_nat_bound{JPG_SIDE_MAX,JPG_SIDE_MAX}(pf)
    (* w >= 1: (w - 1) * h is a natural, so w * h >= h >= 1 *)
    prval () = mul_nat_nat_nat(mul_add_const{~1}(pf))
    val size_bytes = JPG_COLOR_CHANNELS * wh
    val out_buf = bufn_make(size_bytes)
    val rendered = render_rgba_output(hdr, planes, out_buf)
    val () = bufn_set_len(out_buf, size_bytes)
in
    if rendered then let
        val () = wout := w
        val () = hout := h
    in
        buf_index_close(out_buf)
    end else let
        val () = bufn_free(out_buf)
    in
        jpg_rejected(wout, hout)
    end
end

(* The image from the decoded planes; the planes are released. *)
fun render_and_release{np:nat}(
    hdr: &JpgHeader,
    planes: BufN(np),
    wout: &int >> _,
    hout: &int >> _
): Buf = let
    val res = render_output(hdr, planes, wout, hout)
    val () = bufn_free(planes)
in
    res
end

(* A scan failed: the planes are released and the image is rejected. *)
fun reject_and_release{np:nat}(planes: BufN(np), wout: &int >> _, hout: &int >> _): Buf = let
    val () = bufn_free(planes)
in
    jpg_rejected(wout, hout)
end

fun stbi_jpeg_decode_buffers{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    dqt: !BufN(1024),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    val_b: !BufN(256),
    blk_data: !BufN(256),
    bst: &JpgBits(n) >> _,
    wout: &int >> _,
    hout: &int >> _
): Buf =
    if find_sof(src, nsrc, bst, hdr, dqt, hf, hs, hl, fac) then let
        val [np:int] planes = buf_index_open(buf_make(hdr.plane_bytes))
        val ok =
            decode_image_pass(src, nsrc, hdr, dqt, hf, hs, hl, fac, val_b, blk_data, planes, bst)
    in
        if ok then
            render_and_release(hdr, planes, wout, hout)
        else
            reject_and_release(planes, wout, hout)
    end else
        jpg_rejected(wout, hout)

fun alloc_and_decode_jpg{n:jpg_len | n > 3}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    wout: &int >> _,
    hout: &int >> _
): Buf = let
    var bst: JpgBits(n) = bitstream_init{n,2}(2)
    var hdr: JpgHeader = jpg_header_init()
    val dqt = bufn_make(1024)
    (* The Huffman tables live on the stack for the whole image: about 58 KB. *)
    var hf: HuffFast
    var hs: HuffSyms
    var hl: HuffLims
    var fac: FastAcTab
    val () = huff_tables_init(hf, hs, hl, fac)
    val val_b = bufn_make(256)
    val blk_data = bufn_make(256)
    val res = stbi_jpeg_decode_buffers(
        src,
        nsrc,
        hdr,
        dqt,
        hf,
        hs,
        hl,
        fac,
        val_b,
        blk_data,
        bst,
        wout,
        hout
    )
    val () = bufn_free(dqt)
    val () = bufn_free(val_b)
    val () = bufn_free(blk_data)
in
    res
end

fun stbi_jpeg_decode_entry{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    wout: &int >> _,
    hout: &int >> _
): Buf =
    if nsrc > 3 then (
        if ieq(src_byte(src, 0), 255) andalso ieq(src_byte(src, 1), 216) then
            alloc_and_decode_jpg(src, nsrc, wout, hout)
        else
            jpg_rejected(wout, hout)
    ) else
        jpg_rejected(wout, hout)

#endif
