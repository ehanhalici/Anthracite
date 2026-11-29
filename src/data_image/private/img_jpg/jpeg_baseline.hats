#ifndef ANTHRACITE_JPEG_BASELINE_HATS
#define ANTHRACITE_JPEG_BASELINE_HATS

(* A non-interleaved scan counts one 8x8 block per MCU, even when its
   component has sampling factors greater than one in the frame header.
   Rows are visited in order: the row counter leads the measure. *)
fun decode_baseline_single_loop
    {c:nat}
    {np:nat}
    {width,height,x,y:nat | x <= width; y <= height}
    .<height-y,width-x>.
(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    dqt: !BufN(1024),
    planes: !BufN(np),
    scratch: !BufN(256),
    block: !BufN(256),
    component: int,
    x: int(x),
    y: int(y),
    width: int(width),
    height: int(height),
    bits: &JpgBits >> _,
    scan: &ScanState >> _
): bool =
    if y >= height then
        true
    else if x >= width then
        decode_baseline_single_loop(
            src,
            nsrc,
            meta,
            hdc,
            hac,
            fab,
            dqt,
            planes,
            scratch,
            block,
            component,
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
            meta,
            hdc,
            hac,
            fab,
            dqt,
            planes,
            scratch,
            block,
            component,
            imul(x, JPG_BLOCK_SIDE_PIXELS),
            imul(y, JPG_BLOCK_SIDE_PIXELS),
            bits
        )
        val restart_ok: bool =
            if ok then
                check_restart(src, nsrc, meta, bits, scan, scan_has_more(x, y, width, height))
            else
                false
    in
        if restart_ok then
            decode_baseline_single_loop(
                src,
                nsrc,
                meta,
                hdc,
                hac,
                fab,
                dqt,
                planes,
                scratch,
                block,
                component,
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

fun decode_baseline_single_comp{c:nat}{np:nat}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    dqt: !BufN(1024),
    planes: !BufN(np),
    scratch: !BufN(256),
    block: !BufN(256),
    bits: &JpgBits >> _,
    scan: &ScanState >> _
): bool = let
    val component = order_get(meta, 0)
    val width = nat_of(idiv(
        iadd(comp_get(meta, component, COMP_X), JPG_BLOCK_SIDE_PIXELS - 1),
        JPG_BLOCK_SIDE_PIXELS
    ))
    val height = nat_of(idiv(
        iadd(comp_get(meta, component, COMP_Y), JPG_BLOCK_SIDE_PIXELS - 1),
        JPG_BLOCK_SIDE_PIXELS
    ))
in
    decode_baseline_single_loop(
        src,
        nsrc,
        meta,
        hdc,
        hac,
        fab,
        dqt,
        planes,
        scratch,
        block,
        component,
        0,
        0,
        width,
        height,
        bits,
        scan
    )
end

fun decode_one_baseline_scan{c:nat}{np:nat}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    dqt: !BufN(1024),
    planes: !BufN(np),
    scratch: !BufN(256),
    block: !BufN(256),
    bits: &JpgBits >> _
): bool = let
    val () = reset_entropy_for_scan(meta, bits)
    val count = bufn_get32(meta, META_SCAN_N)
    var scan: ScanState = scan_state_init(bufn_get32(meta, META_RESTART_INTERVAL))
in
    if ieq(count, 1) then
        decode_baseline_single_comp(
            src,
            nsrc,
            meta,
            hdc,
            hac,
            fab,
            dqt,
            planes,
            scratch,
            block,
            bits,
            scan
        )
    else let
        val width = nat_of(bufn_get32(meta, META_MCU_X))
        val height = nat_of(bufn_get32(meta, META_MCU_Y))
    in
        decode_baseline_scan_loop(
            src,
            nsrc,
            meta,
            hdc,
            hac,
            fab,
            dqt,
            planes,
            scratch,
            block,
            0,
            0,
            width,
            height,
            count,
            bits,
            scan
        )
    end
end

fun mark_baseline_loop{n,i:nat | i <= n} .<n-i>. (
    meta: !BufN(512),
    index: int(i),
    count: int(n)
): void =
    if index >= count then
        ()
    else let
        val component_bit = ishl(1, order_get(meta, index))
        val decoded = bufn_get32(meta, META_DECODED_COMPONENTS)
        val () = bufn_set32(meta, META_DECODED_COMPONENTS, ior(decoded, component_bit))
    in
        mark_baseline_loop(meta, index + 1, count)
    end

fun mark_baseline_components(meta: !BufN(512), count: int): void =
    mark_baseline_loop(meta, 0, nat_of(count))

fun baseline_scan_step{c:nat}{np:nat}(
    src: !BufN(c),
    nsrc: int,
    bits: &JpgBits >> _,
    meta: !BufN(512),
    dqt: !BufN(1024),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    planes: !BufN(np),
    scratch: !BufN(256),
    block: !BufN(256),
    marker: int,
    next_marker: &int >> _
): bool =
    if ieq(marker, JPG_MARK_SOS) then let
        val header_ok = parse_sos(src, nsrc, bits, meta)
        val ok =
            if header_ok then
                decode_one_baseline_scan(
                    src,
                    nsrc,
                    meta,
                    hdc,
                    hac,
                    fab,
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
                mark_baseline_components(meta, bufn_get32(meta, META_SCAN_N))
            else
                ()
        val () = next_marker := get_marker_after_scan(src, nsrc, bits)
    in
        ok
    end else let
        val ok = process_marker(src, nsrc, bits, meta, dqt, hdc, hac, fab, marker)
        val () = next_marker := get_marker(src, nsrc, bits)
    in
        ok
    end

(* Every iteration consumes a marker segment or a scan, so the stream
   position strictly advances; nsrc - p is the measure. *)
fun baseline_scans_loop{c:nat}{np:nat}{n,p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    nsrc: int(n),
    p: int(p),
    bits: &JpgBits >> _,
    meta: !BufN(512),
    dqt: !BufN(1024),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    planes: !BufN(np),
    scratch: !BufN(256),
    block: !BufN(256),
    marker: int
): bool =
    if ieq(marker, JPG_MARK_EOI) then
        ieq(bufn_get32(meta, META_DECODED_COMPONENTS), bmask(bufn_get32(meta, META_NCOMP)))
    else if ieq(marker, JPG_MARK_NONE) then
        false
    else let
        var next_marker: int = JPG_MARK_NONE
        val ok = baseline_scan_step(
            src,
            nsrc,
            bits,
            meta,
            dqt,
            hdc,
            hac,
            fab,
            planes,
            scratch,
            block,
            marker,
            next_marker
        )
        val np2 = airlock_int(bits.src_pos)
    in
        if not(ok) then
            false
        else if np2 <= p then
            false
        else if np2 > nsrc then
            false
        else
            baseline_scans_loop(
                src,
                nsrc,
                np2,
                bits,
                meta,
                dqt,
                hdc,
                hac,
                fab,
                planes,
                scratch,
                block,
                next_marker
            )
    end

fun decode_baseline_all{c:nat}{np:nat}(
    src: !BufN(c),
    nsrc: int,
    meta: !BufN(512),
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    dqt: !BufN(1024),
    planes: !BufN(np),
    scratch: !BufN(256),
    block: !BufN(256),
    bits: &JpgBits >> _
): bool = let
    val marker = get_marker(src, nsrc, bits)
    val n = nat_of(nsrc)
    val p = nat_of(bits.src_pos)
in
    if p <= n then
        baseline_scans_loop(
            src,
            n,
            p,
            bits,
            meta,
            dqt,
            hdc,
            hac,
            fab,
            planes,
            scratch,
            block,
            marker
        )
    else
        false
end

#endif
