#ifndef ANTHRACITE_JPEG_BASELINE_HATS
#define ANTHRACITE_JPEG_BASELINE_HATS

(* A non-interleaved scan counts one 8x8 block per MCU, even when its
   component has sampling factors greater than one in the frame header.
   Rows are visited in order: the row counter leads the measure. *)
fun decode_baseline_single_loop
    {n:jpg_len}
    {c:nat}
    {np:nat}
    {width,height,x,y:nat | x <= width; y <= height; width <= JPG_MCU_MAX; height <= JPG_MCU_MAX}
    .<height-y,width-x>.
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
    scratch: !BufN(256),
    block: !BufN(256),
    component: JpgSel,
    tq: JpgSel,
    w2: JpgPlaneSide,
    poff: JpgPlaneOff,
    x: int(x),
    y: int(y),
    width: int(width),
    height: int(height),
    bits: &JpgBits(n) >> _,
    scan: &ScanState >> _
): bool =
    if y >= height then
        true
    else if x >= width then
        decode_baseline_single_loop(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            dqt,
            planes,
            scratch,
            block,
            component,
            tq,
            w2,
            poff,
            0,
            y + 1,
            width,
            height,
            bits,
            scan
        )
    else let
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
            scratch,
            block,
            component,
            tq,
            w2,
            poff,
            JPG_BLOCK_SIDE_PIXELS * x,
            JPG_BLOCK_SIDE_PIXELS * y,
            bits
        )
        val restart_ok: bool =
            if ok then
                check_restart(src, nsrc, hdr, bits, scan, scan_has_more(x, y, width, height))
            else
                false
    in
        if restart_ok then
            decode_baseline_single_loop(
                src,
                nsrc,
                hdr,
                hf,
                hs,
                hl,
                fac,
                dqt,
                planes,
                scratch,
                block,
                component,
                tq,
                w2,
                poff,
                x + 1,
                y,
                width,
                height,
                bits,
                scan
            )
        else
            false
    end

fun decode_baseline_single_comp{n:jpg_len}{c:nat}{np:nat}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: !BufN(1024),
    planes: !BufN(np),
    scratch: !BufN(256),
    block: !BufN(256),
    bits: &JpgBits(n) >> _,
    scan: &ScanState >> _
): bool = let
    val component = jpg_order(hdr, 0)
    val cp = jpg_comp(hdr, component)
in
    decode_baseline_single_loop(
        src,
        nsrc,
        hdr,
        hf,
        hs,
        hl,
        fac,
        dqt,
        planes,
        scratch,
        block,
        component,
        cp.tq,
        cp.w2,
        cp.plane_off,
        0,
        0,
        side_blocks(cp.x),
        side_blocks(cp.y),
        bits,
        scan
    )
end

fun decode_one_baseline_scan{n:jpg_len}{c:nat}{np:nat}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: !BufN(1024),
    planes: !BufN(np),
    scratch: !BufN(256),
    block: !BufN(256),
    bits: &JpgBits(n) >> _
): bool = let
    val () = reset_entropy_for_scan{n}(hdr, bits)
    val count = hdr.scan_n
    var scan: ScanState = scan_state_init(hdr.restart)
in
    if count = 1 then
        decode_baseline_single_comp(
            src,
            nsrc,
            hdr,
            hf,
            hs,
            hl,
            fac,
            dqt,
            planes,
            scratch,
            block,
            bits,
            scan
        )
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
            scratch,
            block,
            0,
            0,
            hdr.mcu_x,
            hdr.mcu_y,
            count,
            bits,
            scan
        )
end

(* The components of a decoded baseline scan are marked in a bit set (bit c
   for component c). *)
fun mark_baseline_loop{k,i:nat | i <= k; k <= 4} .<k-i>. (
    hdr: &JpgHeader,
    index: int(i),
    count: int(k)
): void =
    if index >= count then
        ()
    else let
        val component_bit = ishl(1, jpg_order(hdr, index))
        val () = hdr.decoded := ior(hdr.decoded, component_bit)
    in
        mark_baseline_loop(hdr, index + 1, count)
    end

fun baseline_scan_step{n:jpg_len}{c:nat}{np:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bits: &JpgBits(n) >> _,
    hdr: &JpgHeader,
    dqt: !BufN(1024),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    planes: !BufN(np),
    scratch: !BufN(256),
    block: !BufN(256),
    marker: int,
    next_marker: &int >> _
): bool =
    if ieq(marker, JPG_MARK_SOS) then let
        val header_ok = parse_sos(src, nsrc, bits, hdr)
        val ok =
            if header_ok then
                decode_one_baseline_scan(
                    src,
                    nsrc,
                    hdr,
                    hf,
                    hs,
                    hl,
                    fac,
                    dqt,
                    planes,
                    scratch,
                    block,
                    bits
                )
            else
                false
        val () =
            if ok then
                mark_baseline_loop(hdr, 0, hdr.scan_n)
            else
                ()
        val () = next_marker := get_marker_after_scan(src, nsrc, bits)
    in
        ok
    end else let
        val ok = process_marker(src, nsrc, bits, hdr, dqt, hf, hs, hl, fac, marker)
        val () = next_marker := get_marker(src, nsrc, bits)
    in
        ok
    end

(* Every iteration consumes a marker segment or a scan, so the stream
   position strictly advances; nsrc - p is the measure. *)
fun baseline_scans_loop{n:jpg_len}{c:nat}{np:nat}{p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    nsrc: int(n),
    p: int(p),
    bits: &JpgBits(n) >> _,
    hdr: &JpgHeader,
    dqt: !BufN(1024),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    planes: !BufN(np),
    scratch: !BufN(256),
    block: !BufN(256),
    marker: int
): bool =
    if ieq(marker, JPG_MARK_EOI) then
        ieq(hdr.decoded, bmask(hdr.ncomp))
    else if ieq(marker, JPG_MARK_NONE) then
        false
    else let
        var next_marker: int = JPG_MARK_NONE
        val ok = baseline_scan_step(
            src,
            nsrc,
            bits,
            hdr,
            dqt,
            hf,
            hs,
            hl,
            fac,
            planes,
            scratch,
            block,
            marker,
            next_marker
        )
        val np2 = bits.src_pos
    in
        if not(ok) then
            false
        else if np2 <= p then
            false
        else
            baseline_scans_loop(
                src,
                nsrc,
                np2,
                bits,
                hdr,
                dqt,
                hf,
                hs,
                hl,
                fac,
                planes,
                scratch,
                block,
                next_marker
            )
    end

fun decode_baseline_all{n:jpg_len}{c:nat}{np:nat}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: !BufN(1024),
    planes: !BufN(np),
    scratch: !BufN(256),
    block: !BufN(256),
    bits: &JpgBits(n) >> _
): bool = let
    val marker = get_marker(src, nsrc, bits)
in
    baseline_scans_loop(
        src,
        nsrc,
        bits.src_pos,
        bits,
        hdr,
        dqt,
        hf,
        hs,
        hl,
        fac,
        planes,
        scratch,
        block,
        marker
    )
end

#endif
