#ifndef ANTHRACITE_STB_JPG_DECODE_HATS
#define ANTHRACITE_STB_JPG_DECODE_HATS

(* The 8x8 blocks that cover a side of a samples: ceil(a / 8). *)
fn side_blocks{a:int | 1 <= a; a <= JPG_SIDE_MAX}(
    a: int(a)
):<> [b:int | 1 <= b; b <= JPG_MCU_MAX; a <= 8 * b; 8 * b <= a + 7] int(b) = (a + 7) / 8

(* The first coefficient word of block (bx, by) of a plane (the coefficient
   buffer is laid out as the planes, one word per sample): po + 64 * (by * pw
   + bx). Its 64 words end inside the plane. *)
fn plane_block_word
    {pb,pw,ph,po:int |
        pb <= JPG_PLANES_MAX;
        1 <= pw;
        pw <= JPG_PLANE_BLOCKS;
        1 <= ph;
        ph <= JPG_PLANE_BLOCKS;
        0 <= po;
        po + 64 * pw * ph <= pb
    }
    {bx,by:nat | bx < pw; by < ph}
(po: int(po), pw: int(pw), bx: int(bx), by: int(by)):<> [d:nat | d + 64 <= pb] int(d) = let
    val (pf | rows) = arith_mul_bounded{JPG_PLANE_BLOCKS,JPG_PLANE_BLOCKS}(by, pw)
    prval () = mul_elim(pf)
    prval () = mul_nat_nat_nat(pf)
    prval () = mul_nat_nat_nat(mul_make{ph - by - 1,pw}())
in
    po + 64 * (bx + rows)
end

(* The first sample of block (bx, by) of a plane of stride w2 = 8 * pw: po +
   8 * by * w2 + 8 * bx. Its 8 rows of 8 samples end inside the plane. *)
fn plane_block_sample
    {pb,pw,ph,po:int |
        pb <= JPG_PLANES_MAX;
        1 <= pw;
        pw <= JPG_PLANE_BLOCKS;
        1 <= ph;
        ph <= JPG_PLANE_BLOCKS;
        0 <= po;
        po + 64 * pw * ph <= pb
    }
    {bx,by:nat | bx < pw; by < ph}
(
    po: int(po),
    w2: int(8 * pw),
    bx: int(bx),
    by: int(by)
):<> [o:nat | o + 7 * (8 * pw) + 8 <= pb] int(o) = let
    val (pf | row) = arith_mul_bounded{JPG_PLANE_SIDE_MAX,JPG_PLANE_SIDE_MAX}(8 * by, w2)
    prval () = mul_elim(pf)
    prval () = mul_nat_nat_nat(pf)
    prval () = mul_nat_nat_nat(mul_make{ph - by - 1,pw}())
in
    po + row + 8 * bx
end

(* One block of an MCU: its coefficients into blk_data, then its 8x8 samples
   into block (bx, by) of the component's plane (stride w2, at byte poff). *)
fun decode_mcu_subblock
    {pw,ph,po:int}
    {gx,gy:jpg_mcu}
    {gb:jpg_pb |
        1 <= pw;
        pw <= JPG_PLANE_BLOCKS;
        1 <= ph;
        ph <= JPG_PLANE_BLOCKS;
        0 <= po;
        po + 64 * pw * ph <= gb
    }
    {n:jpg_len}
    {c:nat}
    {np:nat | np == gb}
    {bx,by:nat | bx < pw; by < ph}
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: &JpgQuantTab,
    planes: !BufN(np),
    val_b: &JpgColBlock,
    blk_data: &JpgDeqBlock,
    c_idx: JpgSel,
    tq: JpgSel,
    w2: int(8 * pw),
    poff: int(po),
    bx: int(bx),
    by: int(by),
    bst: &JpgBits(n) >> _
):<1> bool = let
    val ok = decode_block_baseline(src, nsrc, hdr, hf, hs, hl, fac, dqt, c_idx, tq, blk_data, bst)
in
    if not(ok) then
        false
    else let
        val o = plane_block_sample{gb,pw,ph,po}(poff, w2, bx, by)
        val () = stbi_idct_block(planes, o, w2, blk_data, val_b)
    in
        true
    end
end

(* The block column (or row) of block x of MCU m in a component with factor f:
   m * f + x, inside the g * f blocks of the g MCUs. *)
fn mcu_block{g:int}{m,f,x:nat | m < g; g <= JPG_MCU_MAX; f <= 4; x < f}(
    m: int(m),
    f: int(f),
    x: int(x)
):<> [b:nat | b < g * f] int(b) = let
    val (pf | mf) = arith_mul_bounded{JPG_MCU_MAX - 1,4}(m, f)
    prval () = mul_elim(pf)
    prval () = mul_nat_nat_nat(pf)
    prval () = mul_nat_nat_nat(mul_make{g - m - 1,f}())
in
    mf + x
end

(* A component of an MCU is ch x cv blocks, visited row by row: the row
   counter is the leading measure and the column counter the second one. *)
fun decode_mcu_comp_y
    {pw,ph,po:int}
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:jpg_len}
    {c:nat}
    {np:nat | np == gb}
    {ch,cv,y,x:nat |
        y <= cv;
        x <= ch;
        ch <= 4;
        cv <= 4;
        pw == gx * ch;
        ph == gy * cv;
        1 <= pw;
        pw <= JPG_PLANE_BLOCKS;
        1 <= ph;
        ph <= JPG_PLANE_BLOCKS;
        0 <= po;
        po + 64 * pw * ph <= gb
    }
    {mx,my:nat | mx < gx; my < gy}
    .<cv-y,ch-x>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: &JpgQuantTab,
    planes: !BufN(np),
    val_b: &JpgColBlock,
    blk_data: &JpgDeqBlock,
    c_idx: JpgSel,
    tq: JpgSel,
    w2: int(8 * pw),
    poff: int(po),
    mx: int(mx),
    my: int(my),
    ch: int(ch),
    cv: int(cv),
    y: int(y),
    x: int(x),
    bst: &JpgBits(n) >> _
):<1> bool =
    if y >= cv then
        true
    else if x >= ch then
        decode_mcu_comp_y{pw,ph,po}(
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
        val bx = mcu_block{gx}(mx, ch, x)
        val by = mcu_block{gy}(my, cv, y)
        val ok = decode_mcu_subblock{pw,ph,po}(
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
            bx,
            by,
            bst
        )
    in
        if not(ok) then
            false
        else
            decode_mcu_comp_y{pw,ph,po}(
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

fun decode_mcu_comp
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:jpg_len}
    {c:nat}
    {np:nat | np == gb}
    {mx,my:nat | mx < gx; my < gy}
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: &JpgQuantTab,
    planes: !BufN(np),
    val_b: &JpgColBlock,
    blk_data: &JpgDeqBlock,
    c_idx: JpgSel,
    mx: int(mx),
    my: int(my),
    bst: &JpgBits(n) >> _
):<1> bool = let
    val [h:int][v:int][pw:int][ph:int][po:int][x:int][y:int] cp = jpg_comp(hdr, c_idx)
in
    decode_mcu_comp_y{pw,ph,po}(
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
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:jpg_len}
    {c:nat}
    {np:nat | np == gb}
    {mx,my:nat | mx < gx; my < gy}
    {ns,k:nat | k <= ns; ns <= 4}
    .<ns-k>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: &JpgQuantTab,
    planes: !BufN(np),
    val_b: &JpgColBlock,
    blk_data: &JpgDeqBlock,
    mx: int(mx),
    my: int(my),
    ns: int(ns),
    k: int(k),
    bst: &JpgBits(n) >> _
):<1> bool =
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
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:jpg_len}
    {c:nat}
    {np:nat | np == gb}
    {mcu_x,mcu_y,mx,my:nat | mx <= mcu_x; my <= mcu_y; mcu_x == gx; mcu_y == gy}
    .<mcu_y-my,mcu_x-mx>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: &JpgQuantTab,
    planes: !BufN(np),
    val_b: &JpgColBlock,
    blk_data: &JpgDeqBlock,
    mx: int(mx),
    my: int(my),
    mcu_x: int(mcu_x),
    mcu_y: int(mcu_y),
    ns: JpgCount,
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
):<1> bool =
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

fun decode_prog_block_in
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nd),
    c_idx: JpgSel,
    dbase: int(db),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
):<1> bool =
    if hdr.spec_start = 0 then
        decode_block_prog_dc(src, nsrc, hdr, hf, hs, hl, c_idx, coeffs, dbase, bst)
    else
        decode_block_prog_ac(src, nsrc, hdr, hf, hs, hl, fac, c_idx, coeffs, dbase, bst, sst)

(* Block (bx, by) of a component whose plane is pw blocks wide at word coff
   of the coefficient buffer (one word per plane byte). *)
fun decode_prog_block_at
    {pw,ph,po:int}
    {gx,gy:jpg_mcu}
    {gb:jpg_pb |
        1 <= pw;
        pw <= JPG_PLANE_BLOCKS;
        1 <= ph;
        ph <= JPG_PLANE_BLOCKS;
        0 <= po;
        po + 64 * pw * ph <= gb
    }
    {n:jpg_len}
    {c:nat}
    {nk:nat | nk == 4 * gb; nk <= SZ_MAX}
    {bx,by:nat | bx < pw; by < ph}
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    c_idx: JpgSel,
    pw: int(pw),
    coff: int(po),
    bx: int(bx),
    by: int(by),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
):<1> bool = let
    val dbase = plane_block_word{gb,pw,ph,po}(coff, pw, bx, by)
in
    decode_prog_block_in(src, nsrc, hdr, hf, hs, hl, fac, coeffs, c_idx, dbase, bst, sst)
end

fun decode_prog_mcu_comp
    {pw,ph,po:int}
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:jpg_len}
    {c:nat}
    {nk:nat | nk == 4 * gb; nk <= SZ_MAX}
    {ch,cv,y,x:nat |
        y <= cv;
        x <= ch;
        ch <= 4;
        cv <= 4;
        pw == gx * ch;
        ph == gy * cv;
        1 <= pw;
        pw <= JPG_PLANE_BLOCKS;
        1 <= ph;
        ph <= JPG_PLANE_BLOCKS;
        0 <= po;
        po + 64 * pw * ph <= gb
    }
    {mx,my:nat | mx < gx; my < gy}
    .<cv-y,ch-x>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    c_idx: JpgSel,
    pw: int(pw),
    coff: int(po),
    mx: int(mx),
    my: int(my),
    ch: int(ch),
    cv: int(cv),
    y: int(y),
    x: int(x),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
):<1> bool =
    if y >= cv then
        true
    else if x >= ch then
        decode_prog_mcu_comp{pw,ph,po}(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            coeffs,
            c_idx,
            pw,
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
        val bx = mcu_block{gx}(mx, ch, x)
        val by = mcu_block{gy}(my, cv, y)
        val ok = decode_prog_block_at{pw,ph,po}(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            coeffs,
            c_idx,
            pw,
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
            decode_prog_mcu_comp{pw,ph,po}(
                src,
                nsrc,
                hdr,
                hf,
                hs,
                hl,
                fac,
                coeffs,
                c_idx,
                pw,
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

fun decode_prog_mcu_one
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:jpg_len}
    {c:nat}
    {nk:nat | nk == 4 * gb; nk <= SZ_MAX}
    {mx,my:nat | mx < gx; my < gy}
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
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
):<1> bool = let
    val [h:int][v:int][pw:int][ph:int][po:int][x:int][y:int] cp = jpg_comp(hdr, c_idx)
in
    decode_prog_mcu_comp{pw,ph,po}(
        src,
        nsrc,
        hdr,
        hf,
        hs,
        hl,
        fac,
        coeffs,
        c_idx,
        cp.bw,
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
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:jpg_len}
    {c:nat}
    {nk:nat | nk == 4 * gb; nk <= SZ_MAX}
    {mx,my:nat | mx < gx; my < gy}
    {ns,k:nat | k <= ns; ns <= 4}
    .<ns-k>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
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
):<1> bool =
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
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:jpg_len}
    {c:nat}
    {nk:nat | nk == 4 * gb; nk <= SZ_MAX}
    {mcu_x,mcu_y,mx,my:nat | mx <= mcu_x; my <= mcu_y; mcu_x == gx; mcu_y == gy}
    .<mcu_y-my,mcu_x-mx>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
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
):<1> bool =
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

(* The end of a progressive image: block (bx, by) of a component (its plane
   pw blocks wide, stride w2 = 8 * pw) dequantized and transformed into its
   plane. *)
fun finish_prog_comp_block
    {pw,ph,po:int}
    {gb:jpg_pb |
        4 * gb <= SZ_MAX;
        1 <= pw;
        pw <= JPG_PLANE_BLOCKS;
        1 <= ph;
        ph <= JPG_PLANE_BLOCKS;
        0 <= po;
        po + 64 * pw * ph <= gb
    }
    {bx,by:nat | bx < pw; by < ph}
(
    coeffs: !BufN(4 * gb),
    planes: !BufN(gb),
    dqt: &JpgQuantTab,
    val_b: &JpgColBlock,
    blk_data: &JpgDeqBlock,
    pw: int(pw),
    w2: int(8 * pw),
    poff: int(po),
    tq: JpgSel,
    bx: int(bx),
    by: int(by)
):<!ntm,!wrt> bool = let
    val sbase = plane_block_word{gb,pw,ph,po}(poff, pw, bx, by)
    val dbase = plane_block_sample{gb,pw,ph,po}(poff, w2, bx, by)
in
    if dequantize_bn(coeffs, sbase, dqt, tq, blk_data) then let
        val () = stbi_idct_block(planes, dbase, w2, blk_data, val_b)
    in
        true
    end else
        false
end

fun finish_prog_blocks_loop
    {pw,ph,po:int}
    {gb:jpg_pb |
        4 * gb <= SZ_MAX;
        1 <= pw;
        pw <= JPG_PLANE_BLOCKS;
        1 <= ph;
        ph <= JPG_PLANE_BLOCKS;
        0 <= po;
        po + 64 * pw * ph <= gb
    }
    {cw,ch,bx,by:nat | bx <= cw; by <= ch; cw <= pw; ch <= ph}
    .<ch-by,cw-bx>.
(
    coeffs: !BufN(4 * gb),
    planes: !BufN(gb),
    dqt: &JpgQuantTab,
    val_b: &JpgColBlock,
    blk_data: &JpgDeqBlock,
    pw: int(pw),
    w2: int(8 * pw),
    poff: int(po),
    tq: JpgSel,
    cw: int(cw),
    ch: int(ch),
    bx: int(bx),
    by: int(by)
):<!ntm,!wrt> bool =
    if by >= ch then
        true
    else if bx >= cw then
        finish_prog_blocks_loop{pw,ph,po}(
            coeffs,
            planes,
            dqt,
            val_b,
            blk_data,
            pw,
            w2,
            poff,
            tq,
            cw,
            ch,
            0,
            by + 1
        )
    else if finish_prog_comp_block{pw,ph,po}(
        coeffs,
        planes,
        dqt,
        val_b,
        blk_data,
        pw,
        w2,
        poff,
        tq,
        bx,
        by
    )
    then
        finish_prog_blocks_loop{pw,ph,po}(
            coeffs,
            planes,
            dqt,
            val_b,
            blk_data,
            pw,
            w2,
            poff,
            tq,
            cw,
            ch,
            bx + 1,
            by
        )
    else
        false

fun finish_prog_comp{gx,gy:jpg_mcu}{gb:jpg_pb | 4 * gb <= SZ_MAX}{i:nat | i < 4}(
    hdr: &JpgHeader(gx, gy, gb),
    coeffs: !BufN(4 * gb),
    planes: !BufN(gb),
    dqt: &JpgQuantTab,
    val_b: &JpgColBlock,
    blk_data: &JpgDeqBlock,
    i: int(i)
):<!ntm,!wrt> bool = let
    val [h:int][v:int][pw:int][ph:int][po:int][x:int][y:int] cp = jpg_comp(hdr, i)
in
    finish_prog_blocks_loop{pw,ph,po}(
        coeffs,
        planes,
        dqt,
        val_b,
        blk_data,
        cp.bw,
        cp.w2,
        cp.plane_off,
        cp.tq,
        side_blocks(cp.x),
        side_blocks(cp.y),
        0,
        0
    )
end

fun finish_prog_comps_loop
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {np:nat | np == gb}
    {nk:nat | nk == 4 * gb; nk <= SZ_MAX}
    {k,i:nat | i <= k; k <= 4}
    .<k-i>.
(
    hdr: &JpgHeader(gx, gy, gb),
    coeffs: !BufN(nk),
    planes: !BufN(np),
    dqt: &JpgQuantTab,
    val_b: &JpgColBlock,
    blk_data: &JpgDeqBlock,
    ncomp: int(k),
    i: int(i)
):<!ntm,!wrt> bool =
    if i >= ncomp then
        true
    else if finish_prog_comp(hdr, coeffs, planes, dqt, val_b, blk_data, i) then
        finish_prog_comps_loop(hdr, coeffs, planes, dqt, val_b, blk_data, ncomp, i + 1)
    else
        false

fun finish_prog_all
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {np:nat | np == gb}
    {nk:nat | nk == 4 * gb; nk <= SZ_MAX}
(
    hdr: &JpgHeader(gx, gy, gb),
    coeffs: !BufN(nk),
    planes: !BufN(np),
    dqt: &JpgQuantTab,
    val_b: &JpgColBlock,
    blk_data: &JpgDeqBlock
):<!ntm,!wrt> bool = finish_prog_comps_loop(hdr, coeffs, planes, dqt, val_b, blk_data, hdr.ncomp, 0)

typedef JpgRow = [r:nat | r < JPG_SIDE_MAX] int(r)

typedef ResampleRows = @{
    near_y = JpgRow,
    far_y = JpgRow
}

(* The row above r, or r itself at the top. *)
fn row_above(r: JpgRow):<> JpgRow = if r > 0 then r - 1 else 0

(* The row below r, or r itself at the bottom of a plane of cy rows. *)
fn row_below(r: JpgRow, cy: JpgSide):<> JpgRow = if r + 1 < cy then r + 1 else r

fn calc_resample_rows_v2{j:nat | j < JPG_SIDE_MAX}(j: int(j), cy: JpgSide):<> ResampleRows = let
    val yn = j / 2
in
    if j % 2 = 0 then
        @{near_y = yn, far_y = row_above(yn)}
    else
        @{near_y = yn, far_y = row_below(yn, cy)}
end

fn calc_resample_rows{j:nat | j < JPG_SIDE_MAX}(
    j: int(j),
    vs: JpgFactor,
    cy: JpgSide
):<> ResampleRows =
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
fn plane_row_off(poff: JpgPlaneOff, r: JpgRow, w2: JpgPlaneSide):<> JpgRowOff = let
    val (pf | o) = arith_mul_bounded{JPG_SIDE_MAX,JPG_PLANE_SIDE_MAX}(r, w2)
    prval () = arith_mul_nat_bound{JPG_SIDE_MAX,JPG_PLANE_SIDE_MAX}(pf)
in
    poff + o
end

fun resample_comp_line{gx,gy:jpg_mcu}{gb:jpg_pb}{np,nl:nat}{j:nat | j < JPG_SIDE_MAX}(
    planes: !BufN(np),
    lbuf: !BufN(nl),
    cp: JpgComp(gx, gy, gb),
    j: int(j),
    w: JpgSide
):<1> bool = let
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

(* Row j of the image into the output at byte o (the row fits the output). *)
fun render_scanline
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {np:nat | np == gb}
    {no:nat | no <= SZ_MAX}
    {w:int | 1 <= w; w <= JPG_SIDE_MAX}
    {j:nat | j < JPG_SIDE_MAX}
    {o:nat | o + 4 * w <= no}
(
    hdr: &JpgHeader(gx, gy, gb),
    planes: !BufN(np),
    out_buf: !BufN(no),
    o: int(o),
    lb0: !BufN(w + 4),
    lb1: !BufN(w + 4),
    lb2: !BufN(w + 4),
    lb3: !BufN(w + 4),
    w: int(w),
    ncomp: JpgCount,
    color: JpegColorSpace,
    j: int(j)
):<1> bool = let
    val ok0 = resample_comp_line{gx,gy}{gb}(planes, lb0, hdr.c0, j, w)
    val ok1 =
        if ncomp >= 3 then
            resample_comp_line{gx,gy}{gb}(planes, lb1, hdr.c1, j, w)
        else
            true
    val ok2 =
        if ncomp >= 3 then
            resample_comp_line{gx,gy}{gb}(planes, lb2, hdr.c2, j, w)
        else
            true
    val ok3 =
        if ncomp = JPG_MAX_COMPONENTS then
            resample_comp_line{gx,gy}{gb}(planes, lb3, hdr.c3, j, w)
        else
            true
in
    if ok0 andalso ok1 andalso ok2 andalso ok3 then let
        val () = jpeg_render_row_bn(out_buf, o, lb0, lb1, lb2, lb3, w, color)
    in
        true
    end else
        false
end

(* Rows j.. of the image; the output from byte o holds the rest: (h - j) * w
   pixels of 4 bytes. *)
fun render_scanlines_loop
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {np:nat | np == gb}
    {no:nat | no <= SZ_MAX}
    {w:int | 1 <= w; w <= JPG_SIDE_MAX}
    {h,j:nat | j <= h; h <= JPG_SIDE_MAX}
    {o,rw:nat | o + 4 * rw <= no}
    .<h-j>.
(
    pfr: MUL(h - j, w, rw) | hdr: &JpgHeader(gx, gy, gb),
    planes: !BufN(np),
    out_buf: !BufN(no),
    o: int(o),
    lb0: !BufN(w + 4),
    lb1: !BufN(w + 4),
    lb2: !BufN(w + 4),
    lb3: !BufN(w + 4),
    w: int(w),
    h: int(h),
    ncomp: JpgCount,
    color: JpegColorSpace,
    j: int(j)
):<1> bool =
    if j >= h then
        true
    else let
        (* (h - j - 1) * w = rw - w is a natural: the row fits, and the rest
           after it *)
        prval pfn = mul_add_const{~1}(pfr)
        prval () = mul_nat_nat_nat(pfn)
    in
        if render_scanline(hdr, planes, out_buf, o, lb0, lb1, lb2, lb3, w, ncomp, color, j) then
            render_scanlines_loop(
                pfn | hdr,
                planes,
                out_buf,
                o + 4 * w,
                lb0,
                lb1,
                lb2,
                lb3,
                w,
                h,
                ncomp,
                color,
                j + 1
            )
        else
            false
    end

fun process_marker{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader(gx, gy, gb),
    dqt: &JpgQuantTab,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    m: JpgByte
):<1> bool =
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
fun find_sof_loop{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}{p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    nsrc: int(n),
    p: int(p),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader(gx, gy, gb) >> JpgHeader(gx2, gy2, gb2),
    dqt: &JpgQuantTab,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab
):<1> #[gx2,gy2,gb2:int |
    1 <= gx2;
    gx2 <= JPG_MCU_MAX;
    1 <= gy2;
    gy2 <= JPG_MCU_MAX;
    64 <= gb2;
    gb2 <= JPG_PLANES_MAX
] bool = let
    val m = get_marker(src, nsrc, bst)
in
    if ieq(m, JPG_MARK_SOF0) orelse ieq(m, JPG_MARK_SOF1) then
        parse_sof(src, nsrc, bst, hdr, JpgSequential())
    else if ieq(m, JPG_MARK_SOF2) then
        parse_sof(src, nsrc, bst, hdr, JpgProgressive())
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

fun find_sof{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader(gx, gy, gb) >> JpgHeader(gx2, gy2, gb2),
    dqt: &JpgQuantTab,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab
):<1> #[gx2,gy2,gb2:int |
    1 <= gx2;
    gx2 <= JPG_MCU_MAX;
    1 <= gy2;
    gy2 <= JPG_MCU_MAX;
    64 <= gb2;
    gb2 <= JPG_PLANES_MAX
] bool = find_sof_loop(src, nsrc, bst.src_pos, bst, hdr, dqt, hf, hs, hl, fac)

(* Entropy-coded junk after a scan: the cursor strictly advances towards
   nsrc. The stream position is written back on every exit. *)
fun skip_jpeg_junk_loop{n:jpg_len}{c:nat}{p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    nsrc: int(n),
    pos: int(p),
    bst: &JpgBits(n) >> _
):<1> JpgByte =
    if pos >= nsrc then let
        val () = bst.src_pos := pos
    in
        JPG_MARK_NONE
    end else let
        val x = byte_or_zero(src, pos)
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

fun skip_jpeg_junk{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
):<1> JpgByte = skip_jpeg_junk_loop(src, nsrc, bst.src_pos, bst)

fun decode_prog_single_loop
    {pw,ph,po:int}
    {gx,gy:jpg_mcu}
    {gb:jpg_pb |
        1 <= pw;
        pw <= JPG_PLANE_BLOCKS;
        1 <= ph;
        ph <= JPG_PLANE_BLOCKS;
        0 <= po;
        po + 64 * pw * ph <= gb
    }
    {n:jpg_len}
    {c:nat}
    {nk:nat | nk == 4 * gb; nk <= SZ_MAX}
    {bw,bh,bx,by:nat | bx <= bw; by <= bh; bw <= pw; bh <= ph}
    .<bh-by,bw-bx>.
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    c_idx: JpgSel,
    pw: int(pw),
    coff: int(po),
    bx: int(bx),
    by: int(by),
    bw: int(bw),
    bh: int(bh),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
):<1> bool =
    if by >= bh then
        true
    else if bx >= bw then
        decode_prog_single_loop{pw,ph,po}(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            coeffs,
            c_idx,
            pw,
            coff,
            0,
            by + 1,
            bw,
            bh,
            bst,
            sst
        )
    else let
        val ok = decode_prog_block_at{pw,ph,po}(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            coeffs,
            c_idx,
            pw,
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
                decode_prog_single_loop{pw,ph,po}(
                    src,
                    nsrc,
                    hdr,
                    hf,
                    hs,
                    hl,
                    fac,
                    coeffs,
                    c_idx,
                    pw,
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

fun reset_entropy_for_scan{gx,gy:jpg_mcu}{gb:jpg_pb}{n:nat}(
    hdr: &JpgHeader(gx, gy, gb),
    bst: &JpgBits(n) >> _
):<!ntm,!wrt> void = let
    val () = bits_clear{n}(bst)
    val () = bst.data := JpgDataFlows()
    val () = bst.marker := JPG_MARK_NONE
in
    jpg_preds_reset(hdr)
end

fun decode_prog_single_comp
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:jpg_len}
    {c:nat}
    {nk:nat | nk == 4 * gb; nk <= SZ_MAX}
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
):<1> bool = let
    val c_idx = jpg_order(hdr, 0)
    val [h:int][v:int][pw:int][ph:int][po:int][x:int][y:int] cp = jpg_comp(hdr, c_idx)
in
    decode_prog_single_loop{pw,ph,po}(
        src,
        nsrc,
        hdr,
        hf,
        hs,
        hl,
        fac,
        coeffs,
        c_idx,
        cp.bw,
        cp.plane_off,
        0,
        0,
        side_blocks(cp.x),
        side_blocks(cp.y),
        bst,
        sst
    )
end

fun decode_one_prog_scan
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:jpg_len}
    {c:nat}
    {nk:nat | nk == 4 * gb; nk <= SZ_MAX}
(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    bst: &JpgBits(n) >> _
):<1> bool = let
    val () = reset_entropy_for_scan{gx,gy}{gb}{n}(hdr, bst)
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
):<1> JpgByte = let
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

fun prog_scan_step{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}{nk:nat | nk == 4 * gb; nk <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader(gx, gy, gb),
    dqt: &JpgQuantTab,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    m: JpgByte,
    m_next: &JpgByte >> _
):<1> bool =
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
fun prog_scans_loop
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:jpg_len}
    {c:nat}
    {nk:nat | nk == 4 * gb; nk <= SZ_MAX}
    {p:nat | p <= n}
    .<n-p>.
(
    src: !BufN(c),
    nsrc: int(n),
    p: int(p),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader(gx, gy, gb),
    dqt: &JpgQuantTab,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    m: JpgByte
):<1> bool =
    if ieq(m, JPG_MARK_EOI) orelse ieq(m, JPG_MARK_NONE) then
        true
    else let
        var m_next: JpgByte = JPG_MARK_NONE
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

fun prog_scans{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}{nk:nat | nk == 4 * gb; nk <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    hdr: &JpgHeader(gx, gy, gb),
    dqt: &JpgQuantTab,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    coeffs: !BufN(nk),
    m: JpgByte
):<1> bool = prog_scans_loop(src, nsrc, bst.src_pos, bst, hdr, dqt, hf, hs, hl, fac, coeffs, m)

#include "data_image/private/img_jpg/jpeg_baseline.hats"

(* Four line buffers of width + 4 bytes (a resampled row of ceil(width / f)
   samples times f fits), then every row of the image: the output holds w * h
   pixels of 4 bytes. *)
fun render_rgba_output
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {np:nat | np == gb}
    {w,h:int | 1 <= w; w <= JPG_SIDE_MAX; 1 <= h; h <= JPG_SIDE_MAX}
    {wh:nat | 4 * wh <= SZ_MAX}
(
    pf: MUL(h, w, wh) | hdr: &JpgHeader(gx, gy, gb),
    planes: !BufN(np),
    out_buf: !BufN(4 * wh),
    w: int(w),
    h: int(h)
):<1> bool = let
    val lb0 = bufn_make(w + JPG_MAX_SAMPLE_FACTOR)
    val lb1 = bufn_make(w + JPG_MAX_SAMPLE_FACTOR)
    val lb2 = bufn_make(w + JPG_MAX_SAMPLE_FACTOR)
    val lb3 = bufn_make(w + JPG_MAX_SAMPLE_FACTOR)
    val ok = render_scanlines_loop(
        pf | hdr,
        planes,
        out_buf,
        0,
        lb0,
        lb1,
        lb2,
        lb3,
        w,
        h,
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

fun decode_image_pass{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}{np:nat | np == gb}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    dqt: &JpgQuantTab,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    val_b: &JpgColBlock,
    blk_data: &JpgDeqBlock,
    planes: !BufN(np),
    bst: &JpgBits(n) >> _
):<1> bool =
    case+ hdr.coding of
    | JpgSequential() =>
        decode_baseline_all(src, nsrc, hdr, hf, hs, hl, fac, dqt, planes, val_b, blk_data, bst)
    | JpgProgressive() => let
            val nk = 4 * hdr.plane_bytes
        in
            if nk <= SZ_MAX_VALUE then let
                val coeffs = bufn_make(nk)
                val m = get_marker(src, nsrc, bst)
                val ok0 = prog_scans(src, nsrc, bst, hdr, dqt, hf, hs, hl, fac, coeffs, m)
                val ok =
                    if ok0 then
                        finish_prog_all(hdr, coeffs, planes, dqt, val_b, blk_data)
                    else
                        false
                val () = bufn_free(coeffs)
            in
                ok
            end else
                (* A coefficient buffer past SZ_MAX (a progressive four-component image near the
                   side limit) is not allocated: the image is rejected (it used to end the
                   process). *)
                false
        end

fun jpg_rejected():<1> Decoded = DecodedRejected(buf_make(4))

(* The decoded planes as width * height RGBA pixels. *)
fun render_output{gx,gy:jpg_mcu}{gb:jpg_pb}{np:nat | np == gb}(
    hdr: &JpgHeader(gx, gy, gb),
    planes: !BufN(np)
):<1> Decoded = let
    val w = hdr.width
    val h = hdr.height
    val (pf | wh) = arith_mul_bounded{JPG_SIDE_MAX,JPG_SIDE_MAX}(w, h)
    prval () = arith_mul_nat_bound{JPG_SIDE_MAX,JPG_SIDE_MAX}(pf)
    (* w >= 1: (w - 1) * h is a natural, so w * h >= h >= 1 *)
    prval () = mul_nat_nat_nat(mul_add_const{~1}(pf))
    val size_bytes = JPG_COLOR_CHANNELS * wh
    val out_buf = bufn_make(size_bytes)
    val rendered = render_rgba_output(mul_commute(pf) | hdr, planes, out_buf, w, h)
    val () = bufn_set_len(out_buf, size_bytes)
in
    if rendered then
        DecodedPixels(w, h, buf_index_close(out_buf))
    else let
        val () = bufn_free(out_buf)
    in
        jpg_rejected()
    end
end

(* The image from the decoded planes; the planes are released. *)
fun render_and_release{gx,gy:jpg_mcu}{gb:jpg_pb}{np:nat | np == gb}(
    hdr: &JpgHeader(gx, gy, gb),
    planes: BufN(np)
):<1> Decoded = let
    val res = render_output(hdr, planes)
    val () = bufn_free(planes)
in
    res
end

(* A scan failed: the planes are released and the image is rejected. *)
fun reject_and_release{np:nat}(planes: BufN(np)):<1> Decoded = let
    val () = bufn_free(planes)
in
    jpg_rejected()
end

fun stbi_jpeg_decode_buffers{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb) >> JpgHeader(gx2, gy2, gb2),
    dqt: &JpgQuantTab,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    val_b: &JpgColBlock,
    blk_data: &JpgDeqBlock,
    bst: &JpgBits(n) >> _
):<1> #[gx2,gy2,gb2:int |
    1 <= gx2;
    gx2 <= JPG_MCU_MAX;
    1 <= gy2;
    gy2 <= JPG_MCU_MAX;
    64 <= gb2;
    gb2 <= JPG_PLANES_MAX
] Decoded =
    if find_sof(src, nsrc, bst, hdr, dqt, hf, hs, hl, fac) then let
        val planes = bufn_make(hdr.plane_bytes)
        val ok =
            decode_image_pass(src, nsrc, hdr, dqt, hf, hs, hl, fac, val_b, blk_data, planes, bst)
    in
        if ok then
            render_and_release(hdr, planes)
        else
            reject_and_release(planes)
    end else
        jpg_rejected()

fun alloc_and_decode_jpg{n:jpg_len | n > 3}{c:nat}(src: !BufN(c), nsrc: int(n)):<1> Decoded = let
    var bst: JpgBits(n) = bitstream_init{n,2}(2)
    var hdr: JpgHeaderAny = jpg_header_init()
    (* The quantization and Huffman tables live on the stack for the whole
       image: about 59 KB. *)
    var dqt: JpgQuantTab
    val () = quant_tab_init(dqt)
    var hf: HuffFast
    var hs: HuffSyms
    var hl: HuffLims
    var fac: FastAcTab
    val () = huff_tables_init(hf, hs, hl, fac)
    (* The column words and the dequantized block of the IDCT: 512 bytes. *)
    var val_b: JpgColBlock
    val () = col_block_init(val_b)
    var blk_data: JpgDeqBlock
    val () = deq_block_zero(blk_data)
    val res = stbi_jpeg_decode_buffers(src, nsrc, hdr, dqt, hf, hs, hl, fac, val_b, blk_data, bst)
in
    res
end

fun stbi_jpeg_decode_entry{n:jpg_len}{c:nat}(src: !BufN(c), nsrc: int(n)):<1> Decoded =
    if nsrc <= 3 then
        jpg_rejected()
    else if ieq(byte_or_zero(src, 0), 255) andalso ieq(byte_or_zero(src, 1), 216) then
        alloc_and_decode_jpg(src, nsrc)
    else
        jpg_rejected()

#endif
