#ifndef ANTHRACITE_JPEG_BASELINE_HATS
#define ANTHRACITE_JPEG_BASELINE_HATS

(* A non-interleaved scan counts one 8x8 block per MCU, even when its
   component has sampling factors greater than one in the frame header.
   Rows are visited in order: the row counter leads the measure. *)
fun decode_baseline_single_loop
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
    {width,height,x,y:nat | x <= width; y <= height; width <= pw; height <= ph}
    .<height-y,width-x>.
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
    scratch: &JpgColBlock,
    block: &JpgDeqBlock,
    component: JpgSel,
    tq: JpgSel,
    w2: int(8 * pw),
    poff: int(po),
    x: int(x),
    y: int(y),
    width: int(width),
    height: int(height),
    bits: &JpgBits(n) >> _,
    scan: &ScanState >> _
):<1> bool =
    if y >= height then
        true
    else if x >= width then
        decode_baseline_single_loop{pw,ph,po}(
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
            scratch,
            block,
            component,
            tq,
            w2,
            poff,
            x,
            y,
            bits
        )
        val restart_ok: bool =
            if ok then
                check_restart(src, nsrc, hdr, bits, scan, scan_has_more(x, y, width, height))
            else
                false
    in
        if restart_ok then
            decode_baseline_single_loop{pw,ph,po}(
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

fun decode_baseline_single_comp{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}{np:nat | np == gb}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: &JpgQuantTab,
    planes: !BufN(np),
    scratch: &JpgColBlock,
    block: &JpgDeqBlock,
    bits: &JpgBits(n) >> _,
    scan: &ScanState >> _
):<1> bool = let
    val component = jpg_order(hdr, 0)
    val [h:int][v:int][pw:int][ph:int][po:int][x:int][y:int] cp = jpg_comp(hdr, component)
in
    decode_baseline_single_loop{pw,ph,po}(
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

fun decode_one_baseline_scan{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}{np:nat | np == gb}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: &JpgQuantTab,
    planes: !BufN(np),
    scratch: &JpgColBlock,
    block: &JpgDeqBlock,
    bits: &JpgBits(n) >> _
):<1> bool = let
    val () = reset_entropy_for_scan{gx,gy}{gb}{n}(hdr, bits)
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
fun mark_baseline_loop{gx,gy:jpg_mcu}{gb:jpg_pb}{k,i:nat | i <= k; k <= 4} .<k-i>. (
    hdr: &JpgHeader(gx, gy, gb),
    index: int(i),
    count: int(k)
):<!ntm,!wrt> void =
    if index >= count then
        ()
    else let
        val component_bit = shl_int(1, jpg_order(hdr, index))
        val () = hdr.decoded := ior(hdr.decoded, component_bit)
    in
        mark_baseline_loop(hdr, index + 1, count)
    end

fun baseline_scan_step{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}{np:nat | np == gb}(
    src: !BufN(c),
    nsrc: int(n),
    bits: &JpgBits(n) >> _,
    hdr: &JpgHeader(gx, gy, gb),
    dqt: &JpgQuantTab,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    planes: !BufN(np),
    scratch: &JpgColBlock,
    block: &JpgDeqBlock,
    marker: int,
    next_marker: &int >> _
):<1> bool =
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
fun baseline_scans_loop
    {gx,gy:jpg_mcu}
    {gb:jpg_pb}
    {n:jpg_len}
    {c:nat}
    {np:nat | np == gb}
    {p:nat | p <= n}
    .<n-p>.
(
    src: !BufN(c),
    nsrc: int(n),
    p: int(p),
    bits: &JpgBits(n) >> _,
    hdr: &JpgHeader(gx, gy, gb),
    dqt: &JpgQuantTab,
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    planes: !BufN(np),
    scratch: &JpgColBlock,
    block: &JpgDeqBlock,
    marker: int
):<1> bool =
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

fun decode_baseline_all{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}{np:nat | np == gb}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: &JpgQuantTab,
    planes: !BufN(np),
    scratch: &JpgColBlock,
    block: &JpgDeqBlock,
    bits: &JpgBits(n) >> _
):<1> bool = let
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
