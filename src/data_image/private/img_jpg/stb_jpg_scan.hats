#ifndef ANTHRACITE_STB_JPG_SCAN_HATS
#define ANTHRACITE_STB_JPG_SCAN_HATS

(* todo counts the MCUs left before the next restart marker (the largest int
   when the scan has no restart interval). *)
typedef ScanState = @{
    todo = [t:nat | t <= I32_MAX] int(t),
    eob_run = [e:nat | e <= 32767] int(e)
}

(* The coefficient index of a block after one step from k: past k (at most
   79: a run of 15 from 63, plus one), or ~1 when the block is corrupt. *)
typedef ScanNext(k:int) = [r:int | r == ~1 || (k < r && r <= 79)] int(r)

(* A refinement walk from k: the index after the coefficient it placed (past
   k, at most 64), or ~1 when it ran off the band. *)
typedef RefineNext(k:int) = [r:int | r == ~1 || (k < r && r <= 64)] int(r)

fun scan_state_init(ri: JpgWord16): ScanState =
    @{todo = (if ri > 0 then ri else 2147483647), eob_run = 0}

fun is_restart_marker(m: int): bool = ige(m, JPG_MARK_RST0) andalso ile(m, JPG_MARK_RST7)

fun scan_reset{gx,gy:jpg_mcu}{gb:jpg_pb}{n:nat}(
    hdr: &JpgHeader(gx, gy, gb),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): void = let
    val ri = hdr.restart
    val () = jpg_preds_reset(hdr)
    val () = bits_clear{n}(bst)
    val () = bst.nomore := 0
    val () = bst.marker := JPG_MARK_NONE
    val ri_val = if ri > 0 then ri else 2147483647
    val () = sst.todo := ri_val
    val () = sst.eob_run := 0
in
    ()
end

(* Whether MCUs follow the current one in the scan: restart markers separate
   MCUs, never follow the final MCU of a scan. *)
datatype ScanRest =
    | ScanEnds
    | ScanGoesOn

fun scan_has_more{x,y:nat | x <= JPG_SIDE_MAX; y <= JPG_SIDE_MAX}(
    x: int(x),
    y: int(y),
    width: int,
    height: int
): ScanRest =
    if x + 1 < width then
        ScanGoesOn()
    else if y + 1 < height then
        ScanGoesOn()
    else
        ScanEnds()

(* One MCU done: while MCUs are left before the next restart the count goes
   down; at the restart (unless the scan has ended) the marker must follow. *)
fun check_restart{gx,gy:jpg_mcu}{gb:jpg_pb}{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader(gx, gy, gb),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _,
    rest: ScanRest
): bool = let
    val todo = sst.todo
in
    if todo > 1 then let
        val () = sst.todo := todo - 1
    in
        true
    end else let
        val () = sst.todo := 0
    in
        case+ rest of
        | ScanEnds() => true
        | ScanGoesOn() => let
                val () = bits_restart_fill(src, nsrc, bst)
            in
                if is_restart_marker(bst.marker) then let
                    val () = scan_reset{gx,gy}{gb}{n}(hdr, bst, sst)
                in
                    true
                end else
                    false
            end
    end
end

(* The lookahead index of the window, filled to at least 16 bits first. *)
fun scan_peek9{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
): [k:nat | k < 512] int(k) = let
    val () = bits_need(src, nsrc, bst, 16)
in
    huff_peek9(bst.win)
end

(* A short AC code with its value, from the fast AC table: consumed as one. *)
fun fast_ac_take{n:nat}(e: FastAc, bst: &JpgBits(n) >> _): bool = let
    val s = e.s
    val (pfg, pfm | w) = bst.win
in
    if s > w.k then
        false
    else let
        val (pfp | p) = jpg_pow2(s)
        val (pfg2, pfm2 | r) = win_take(pfg, pfm, pfp | w.k, w.l, w.g, p)
        val () = bst.win := win_make(pfg2, pfm2 | w.k - s, r.1, r.2)
    in
        true
    end
end

(* The coefficient of nb <= 15 bits that follows a code. *)
fun receive_diff{n:jpg_len}{c:nat}{nb:int | 1 <= nb; nb <= 15}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    nb: int(nb)
): JpgDiff = let
    val (pfp | x) = extend_receive(src, nsrc, bst, nb)
    prval () = exp2_is_mono(pfp, jpg_exp2_15())
in
    x
end

fun decode_block_ac_fast{n:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}{k:nat | k < 64}(
    e: FastAc,
    dqt: &JpgQuantTab,
    tq: JpgSel,
    data: !BufN(nd),
    dbase: int(db),
    k: int(k),
    bst: &JpgBits(n) >> _
): ScanNext(k) =
    if not(fast_ac_take{n}(e, bst)) then
        ~1
    else let
        val k1 = k + e.run
        val zig = dezigzag(k1)
        (* cf is in -128..127 by construction; the product is bounded for the IDCT *)
        val s = deq_scale(e.cf, dequant_get(dqt, tq, zig))
    in
        if s.fits then let
            val () = bufn_set32(data, dbase + zig, s.v)
        in
            k1 + 1
        end else
            ~1
    end

fun decode_block_ac_val
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {k1:nat | k1 <= 78}
    {s:int | 1 <= s; s <= 15}
(
    src: !BufN(c),
    nsrc: int(n),
    dqt: &JpgQuantTab,
    tq: JpgSel,
    data: !BufN(nd),
    dbase: int(db),
    k1: int(k1),
    s: int(s),
    bst: &JpgBits(n) >> _
): ScanNext(k1) = let
    val zig = dezigzag(k1)
    val diff = receive_diff(src, nsrc, bst, s)
    (* the dequantized value must stay within JPG_DEQ_MAX so the IDCT cannot
     overflow *)
    val sc = deq_scale(diff, dequant_get(dqt, tq, zig))
in
    if sc.fits then let
        val () = bufn_set32(data, dbase + zig, sc.v)
    in
        k1 + 1
    end else
        ~1
end

fun decode_block_ac_slow
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {t:nat | t < 8}
    {k:nat | k < 64}
(
    src: !BufN(c),
    nsrc: int(n),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    dqt: &JpgQuantTab,
    slot: int(t),
    tq: JpgSel,
    data: !BufN(nd),
    dbase: int(db),
    k: int(k),
    bst: &JpgBits(n) >> _
): ScanNext(k) = let
    val rs = huff_decode(src, nsrc, hf, hs, hl, slot, bst)
in
    if rs < 0 then
        ~1
    else let
        val s = rs % 16
        val run = rs / 16
    in
        if s = 0 then
            (if rs <> 240 then 64 else k + 16)
        else
            decode_block_ac_val(src, nsrc, dqt, tq, data, dbase, k + run, s, bst)
    end
end

fun decode_block_ac_step
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {a:nat | a < 4}
    {k:nat | k < 64}
(
    src: !BufN(c),
    nsrc: int(n),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: &JpgQuantTab,
    ha: int(a),
    tq: JpgSel,
    data: !BufN(nd),
    dbase: int(db),
    k: int(k),
    bst: &JpgBits(n) >> _
): ScanNext(k) = let
    val e = fac.[512 * ha + scan_peek9(src,nsrc,bst)]
in
    if e.s <> 0 then
        decode_block_ac_fast{n}(e, dqt, tq, data, dbase, k, bst)
    else
        decode_block_ac_slow(src, nsrc, hf, hs, hl, dqt, 4 + ha, tq, data, dbase, k, bst)
end

(* The coefficient index only moves forward (every step adds at least one),
   so 64 - k is the measure. *)
fun decode_block_ac_loop
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {a:nat | a < 4}
    {k:nat | k < 64}
    .<64-k>.
(
    src: !BufN(c),
    nsrc: int(n),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    dqt: &JpgQuantTab,
    ha: int(a),
    tq: JpgSel,
    data: !BufN(nd),
    dbase: int(db),
    k: int(k),
    bst: &JpgBits(n) >> _
): bool = let
    val k2 = decode_block_ac_step(src, nsrc, hf, hs, hl, fac, dqt, ha, tq, data, dbase, k, bst)
in
    if k2 < 0 then
        false
    else if k2 >= 64 then
        true
    else
        decode_block_ac_loop(src, nsrc, hf, hs, hl, fac, dqt, ha, tq, data, dbase, k2, bst)
end

fun decode_block_baseline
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
    dqt: &JpgQuantTab,
    c_idx: JpgSel,
    tq: JpgSel,
    data: !BufN(nd),
    dbase: int(db),
    bst: &JpgBits(n) >> _
): bool = let
    val hd = jpg_hd(hdr, c_idx)
    val ha = jpg_ha(hdr, c_idx)
    val t = huff_decode(src, nsrc, hf, hs, hl, hd, bst)
in
    if t < 0 then
        false
    else if t > 15 then
        false
    else let
        val diff = (
            if t > 0 then
                receive_diff(src, nsrc, bst, t)
            else
                0
        ): JpgDiff
        (* the predictor is kept within +-JPG_COEF_MAX, diff within +-32767 *)
        val dc = jpg_pred(hdr, c_idx) + diff
    in
        if coef_fits(dc) then let
            val sc = deq_scale(dc, dequant_get(dqt, tq, 0))
        in
            if sc.fits then let
                val () = jpg_pred_set(hdr, c_idx, dc)
                val () = zero_block(data, dbase)
                val () = bufn_set32(data, dbase, sc.v)
            in
                decode_block_ac_loop(src, nsrc, hf, hs, hl, fac, dqt, ha, tq, data, dbase, 1, bst)
            end else
                false
        end else
            false
    end
end

fun decode_prog_dc_first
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
    c_idx: JpgSel,
    data: !BufN(nd),
    dbase: int(db),
    bit: JpgSuccBit,
    bst: &JpgBits(n) >> _
): bool = let
    val () = zero_block(data, dbase)
    val hd = jpg_hd(hdr, c_idx)
    val t = huff_decode(src, nsrc, hf, hs, hl, hd, bst)
in
    if t < 0 then
        false
    else if t > 15 then
        false
    else let
        val diff = (
            if t > 0 then
                receive_diff(src, nsrc, bst, t)
            else
                0
        ): JpgDiff
        (* predictor and diff are within +-32767; a guarded dc times 2^succ_low
       stays below 2^30 *)
        val dc = jpg_pred(hdr, c_idx) + diff
    in
        if coef_fits(dc) then let
            val (_ | sh) = arith_mul_bounded{32767,32768}(dc, bit)
        in
            if coef_fits(sh) then let
                val () = jpg_pred_set(hdr, c_idx, dc)
                val () = bufn_set32(data, dbase, sh)
            in
                true
            end else
                false
        end else
            false
    end
end

fun decode_prog_dc_refine{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    data: !BufN(nd),
    dbase: int(db),
    bit: JpgSuccBit,
    bst: &JpgBits(n) >> _
): bool = let
    val b = get_bit(src, nsrc, bst)
    val cur = bufn_get32(data, dbase)
    (* A stored DC beyond JPG_COEF_MAX is left alone (never grown further, so no
     overflow however many refinement scans repeat); the dequantization at the
     end of the image then rejects it. *)
    val () =
        if b = 1 then (
            if coef_fits(cur) then
                bufn_set32(data, dbase, cur + bit)
            else
                ()
        ) else
            ()
in
    true
end

fun decode_block_prog_dc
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
    c_idx: JpgSel,
    data: !BufN(nd),
    dbase: int(db),
    bst: &JpgBits(n) >> _
): bool = let
    val sh = hdr.succ_high
in
    if sh = 0 then
        decode_prog_dc_first(src, nsrc, hdr, hf, hs, hl, c_idx, data, dbase, hdr.succ_bit, bst)
    else
        decode_prog_dc_refine(src, nsrc, data, dbase, hdr.succ_bit, bst)
end

fun prog_ac_first_fast{n:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}{k:nat | k < 64}(
    e: FastAc,
    bit: JpgSuccBit,
    data: !BufN(nd),
    dbase: int(db),
    k: int(k),
    bst: &JpgBits(n) >> _
): ScanNext(k) =
    if not(fast_ac_take{n}(e, bst)) then
        ~1
    else let
        val k1 = k + e.run
        val zig = dezigzag(k1)
        (* the coefficient is in -128..127, times 2^succ_low *)
        val (_ | v) = arith_mul_bounded{128,32768}(e.cf, bit)
    in
        if coef_fits(v) then let
            val () = bufn_set32(data, dbase + zig, v)
        in
            k1 + 1
        end else
            ~1
    end

(* An end-of-band run of 2^run + (run more bits) blocks, this one included. *)
(* 2^run plus the run bits that follow, minus one: below 2^15. *)
fun eob_run_read{n:jpg_len}{c:nat}{r:nat | r < 15}(
    src: !BufN(c),
    nsrc: int(n),
    run: int(r),
    bst: &JpgBits(n) >> _
): [e:nat | e <= 32767] int(e) = let
    val (pfp | p) = jpg_pow2(run)
    prval () = exp2_ispos(pfp)
    prval () = exp2_is_mono(pfp, jpg_exp2_14())
in
    if run > 0 then let
        val (pfq | b) = get_bits(src, nsrc, bst, run)
        prval () = exp2_isfun(pfq, pfp)
    in
        p + b - 1
    end else
        p - 1
end

fun prog_ac_first_eob{n:jpg_len}{c:nat}{r:nat | r < 15}(
    src: !BufN(c),
    nsrc: int(n),
    run: int(r),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): void = sst.eob_run := eob_run_read(src, nsrc, run, bst)

fun prog_ac_first_val
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {k1:nat | k1 <= 78}
    {s:int | 1 <= s; s <= 15}
(
    src: !BufN(c),
    nsrc: int(n),
    bit: JpgSuccBit,
    data: !BufN(nd),
    dbase: int(db),
    k1: int(k1),
    s: int(s),
    bst: &JpgBits(n) >> _
): ScanNext(k1) = let
    val zig = dezigzag(k1)
    val diff = receive_diff(src, nsrc, bst, s)
    (* |diff| <= 32767 times 2^succ_low: below 2^30 *)
    val (_ | v) = arith_mul_bounded{32767,32768}(diff, bit)
in
    if coef_fits(v) then let
        val () = bufn_set32(data, dbase + zig, v)
    in
        k1 + 1
    end else
        ~1
end

fun prog_ac_first_slow
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {t:nat | t < 8}
    {k:nat | k < 64}
(
    src: !BufN(c),
    nsrc: int(n),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    slot: int(t),
    bit: JpgSuccBit,
    data: !BufN(nd),
    dbase: int(db),
    k: int(k),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): ScanNext(k) = let
    val rs = huff_decode(src, nsrc, hf, hs, hl, slot, bst)
in
    if rs < 0 then
        ~1
    else let
        val s = rs % 16
        val run = rs / 16
    in
        if s = 0 then (
            if run < 15 then let
                val () = prog_ac_first_eob(src, nsrc, run, bst, sst)
            in
                64
            end else
                k + 16
        ) else
            prog_ac_first_val(src, nsrc, bit, data, dbase, k + run, s, bst)
    end
end

fun prog_ac_first_step
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {a:nat | a < 4}
    {k:nat | k < 64}
(
    src: !BufN(c),
    nsrc: int(n),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    ha: int(a),
    bit: JpgSuccBit,
    data: !BufN(nd),
    dbase: int(db),
    k: int(k),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): ScanNext(k) = let
    val e = fac.[512 * ha + scan_peek9(src,nsrc,bst)]
in
    if e.s <> 0 then
        prog_ac_first_fast{n}(e, bit, data, dbase, k, bst)
    else
        prog_ac_first_slow(src, nsrc, hf, hs, hl, 4 + ha, bit, data, dbase, k, bst, sst)
end

fun prog_ac_first_loop
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {a:nat | a < 4}
    {k:nat | k < 64}
    .<64-k>.
(
    src: !BufN(c),
    nsrc: int(n),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    ha: int(a),
    bit: JpgSuccBit,
    se: JpgByte,
    data: !BufN(nd),
    dbase: int(db),
    k: int(k),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool =
    if k > se then
        true
    else let
        val k2 = prog_ac_first_step(src, nsrc, hf, hs, hl, fac, ha, bit, data, dbase, k, bst, sst)
    in
        if k2 < 0 then
            false
        else if k2 >= 64 then
            true
        else
            prog_ac_first_loop(src, nsrc, hf, hs, hl, fac, ha, bit, se, data, dbase, k2, bst, sst)
    end

fun refine_coeff{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}{z:nat | z < 64}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    data: !BufN(nd),
    dbase: int(db),
    zig: int(z),
    bit: JpgSuccBit
): void = let
    val p = bufn_get32(data, dbase + zig)
in
    if p <> 0 then let
        val b = get_bit(src, nsrc, bst)
    in
        (* Sticky bound: a coefficient already outside JPG_COEF_MAX is not grown any
       further (repeated refinement scans could otherwise walk it to INT_MAX);
       the end-of-image dequantization rejects it. bit <= 2^13. *)
        if b = 1 andalso ieq(iand(p, bit), 0) then (
            if coef_fits(p) then (
                if p > 0 then
                    bufn_set32(data, dbase + zig, p + bit)
                else
                    bufn_set32(data, dbase + zig, p - bit)
            ) else
                ()
        ) else
            ()
    end else
        ()
end

fun refine_eob_loop
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {k:nat | k <= 64}
    .<64-k>.
(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    data: !BufN(nd),
    dbase: int(db),
    bit: JpgSuccBit,
    k: int(k),
    se: JpgByte
): void =
    if k > se then
        ()
    else if k >= 64 then
        ()
    else let
        val () = refine_coeff(src, nsrc, bst, data, dbase, dezigzag(k), bit)
    in
        refine_eob_loop(src, nsrc, bst, data, dbase, bit, k + 1, se)
    end

fun refine_block_eob{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    data: !BufN(nd),
    dbase: int(db),
    bit: JpgSuccBit,
    k: JpgByte,
    se: JpgByte
): void =
    if k <= 64 then
        refine_eob_loop(src, nsrc, bst, data, dbase, bit, k, se)
    else
        ()

(* Walks from k to the zero coefficient after r more zeros (refining the
   nonzero ones on the way) and stores s there; ~1 when the band ends first. *)
fun refine_advance_loop
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {k0,k:nat | k0 <= k; k <= 64}
    {r:nat | r <= 64}
    .<64-k>.
(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    data: !BufN(nd),
    dbase: int(db),
    bit: JpgSuccBit,
    s: int,
    r: int(r),
    k: int(k),
    se: JpgByte
): RefineNext(k0) =
    if k > se then
        ~1
    else if k >= 64 then
        ~1
    else let
        val zig = dezigzag(k)
        val p = bufn_get32(data, dbase + zig)
    in
        if p <> 0 then let
            val () = refine_coeff(src, nsrc, bst, data, dbase, zig, bit)
        in
            refine_advance_loop{n}{c}{nd,db}{k0,k + 1}(
                src,
                nsrc,
                bst,
                data,
                dbase,
                bit,
                s,
                r,
                k + 1,
                se
            )
        end else if r = 0 then let
            val () = bufn_set32(data, dbase + zig, s)
        in
            k + 1
        end else
            refine_advance_loop{n}{c}{nd,db}{k0,k + 1}(
                src,
                nsrc,
                bst,
                data,
                dbase,
                bit,
                s,
                r - 1,
                k + 1,
                se
            )
    end

(* The zeros a refinement code of size 0 skips: an end-of-band run (r0 < 15,
   its length read into eob_run) walks off the band, so 64; r0 = 15 is a run
   of 16 zeros, so 15 to pass before the next zero. *)
fun refine_zero_run{n:jpg_len}{c:nat}{r0:nat | r0 < 16}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _,
    r0: int(r0)
): [r:nat | r <= 64] int(r) =
    if r0 < 15 then let
        val () = sst.eob_run := eob_run_read(src, nsrc, r0, bst)
    in
        64
    end else
        15

(* A refinement code of size 0 from k < 64: the next index, 64 when the block
   is done (with r = 64 the walk runs off the band: there are not 64 zeros
   left to pass). *)
fun prog_ac_refine_zero
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {k:nat | k < 64}
    {r0:nat | r0 < 16}
(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _,
    data: !BufN(nd),
    dbase: int(db),
    bit: JpgSuccBit,
    se: JpgByte,
    k: int(k),
    r0: int(r0)
): RefineNext(k) = let
    val r = refine_zero_run(src, nsrc, bst, sst, r0)
    val adv = refine_advance_loop{n}{c}{nd,db}{k,k}(src, nsrc, bst, data, dbase, bit, 0, r, k, se)
in
    if adv < 0 then 64 else adv
end

fun prog_ac_refine_step
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {k:nat | k < 64}
(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _,
    data: !BufN(nd),
    dbase: int(db),
    bit: JpgSuccBit,
    se: JpgByte,
    k: int(k),
    rs: JpgByte
): RefineNext(k) = let
    val s0 = rs % 16
    val r0 = rs / 16
in
    if s0 = 0 then
        prog_ac_refine_zero(src, nsrc, bst, sst, data, dbase, bit, se, k, r0)
    else if s0 <> 1 then
        ~1
    else let
        val b = get_bit(src, nsrc, bst)
        val s = (if b = 1 then bit else ~bit): int
        val adv =
            refine_advance_loop{n}{c}{nd,db}{k,k}(src, nsrc, bst, data, dbase, bit, s, r0, k, se)
    in
        if adv < 0 then 64 else adv
    end
end

fun prog_ac_refine_loop
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {t:nat | t < 8}
    {k:nat | k < 64}
    .<64-k>.
(
    src: !BufN(c),
    nsrc: int(n),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    slot: int(t),
    bit: JpgSuccBit,
    se: JpgByte,
    data: !BufN(nd),
    dbase: int(db),
    k: int(k),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool =
    if k > se then
        true
    else let
        val rs = huff_decode(src, nsrc, hf, hs, hl, slot, bst)
    in
        if rs < 0 then
            false
        else let
            val k2 = prog_ac_refine_step(src, nsrc, bst, sst, data, dbase, bit, se, k, rs)
        in
            if k2 < 0 then
                false
            else if k2 >= 64 then
                true
            else
                prog_ac_refine_loop(src, nsrc, hf, hs, hl, slot, bit, se, data, dbase, k2, bst, sst)
        end
    end

fun decode_prog_ac_first
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {a:nat | a < 4}
(
    src: !BufN(c),
    nsrc: int(n),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    fac: &FastAcTab,
    ha: int(a),
    bit: JpgSuccBit,
    se: JpgByte,
    ss: JpgByte,
    data: !BufN(nd),
    dbase: int(db),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool = let
    val eob = sst.eob_run
in
    if eob > 0 then let
        val () = sst.eob_run := eob - 1
    in
        true
    end else if ss < 64 then
        prog_ac_first_loop(src, nsrc, hf, hs, hl, fac, ha, bit, se, data, dbase, ss, bst, sst)
    else
        true
end

fun decode_prog_ac_refine_run
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {t:nat | t < 8}
(
    src: !BufN(c),
    nsrc: int(n),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    slot: int(t),
    bit: JpgSuccBit,
    se: JpgByte,
    ss: JpgByte,
    data: !BufN(nd),
    dbase: int(db),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool =
    if ss < 64 then
        prog_ac_refine_loop(src, nsrc, hf, hs, hl, slot, bit, se, data, dbase, ss, bst, sst)
    else
        true

fun decode_prog_ac_refine
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {t:nat | t < 8}
(
    src: !BufN(c),
    nsrc: int(n),
    hf: &HuffFast,
    hs: &HuffSyms,
    hl: &HuffLims,
    slot: int(t),
    bit: JpgSuccBit,
    se: JpgByte,
    ss: JpgByte,
    data: !BufN(nd),
    dbase: int(db),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool = let
    val eob = sst.eob_run
in
    if eob > 0 then let
        val () = sst.eob_run := eob - 1
        val () = refine_block_eob(src, nsrc, bst, data, dbase, bit, ss, se)
    in
        true
    end else
        decode_prog_ac_refine_run(src, nsrc, hf, hs, hl, slot, bit, se, ss, data, dbase, bst, sst)
end

fun decode_block_prog_ac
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
    c_idx: JpgSel,
    data: !BufN(nd),
    dbase: int(db),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool = let
    val ss = hdr.spec_start
    val se = hdr.spec_end
    val sh = hdr.succ_high
    val ha = jpg_ha(hdr, c_idx)
in
    if sh = 0 then
        decode_prog_ac_first(
            src,
            nsrc,
            hf,
            hs,
            hl,
            fac,
            ha,
            hdr.succ_bit,
            se,
            ss,
            data,
            dbase,
            bst,
            sst
        )
    else
        decode_prog_ac_refine(
            src,
            nsrc,
            hf,
            hs,
            hl,
            4 + ha,
            hdr.succ_bit,
            se,
            ss,
            data,
            dbase,
            bst,
            sst
        )
end

#endif
