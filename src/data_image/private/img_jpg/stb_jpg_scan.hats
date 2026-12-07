#ifndef ANTHRACITE_STB_JPG_SCAN_HATS
#define ANTHRACITE_STB_JPG_SCAN_HATS

typedef ScanState = @{
    todo = int,
    eob_run = int
}

typedef ScanRes = @{
    ok = bool,
    k = int
}

typedef AdvanceRes = @{
    k = int,
    done = bool
}

fun scan_state_init(ri: int): ScanState =
    @{todo = (if igt(ri, 0) then ri else 2147483647), eob_run = 0}

fun is_restart_marker(m: int): bool = ige(m, JPG_MARK_RST0) andalso ile(m, JPG_MARK_RST7)

fun scan_reset{n:nat}(hdr: &JpgHeader, bst: &JpgBits(n) >> _, sst: &ScanState >> _): void = let
    val ri = hdr.restart
    val () = jpg_preds_reset(hdr)
    val () = bst.code_buf := 0
    val () = bst.code_bits := 0
    val () = bst.nomore := 0
    val () = bst.marker := JPG_MARK_NONE
    val ri_val = if ri > 0 then ri else 2147483647
    val () = sst.todo := ri_val
    val () = sst.eob_run := 0
in
    ()
end

(* Restart markers separate MCUs, never follow the final MCU of a scan. *)
fun scan_has_more{x,y:nat | x <= JPG_SIDE_MAX; y <= JPG_SIDE_MAX}(
    x: int(x),
    y: int(y),
    width: int,
    height: int
): bool = x + 1 < width orelse y + 1 < height

fun check_restart{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _,
    has_more: bool
): bool = let
    val next_todo = isub(sst.todo, 1)
    val () = sst.todo := next_todo
in
    if not(has_more) orelse igt(next_todo, 0) then
        true
    else let
        val () =
            if bst.code_bits < 24 then
                grow_buffer(src, nsrc, bst)
            else
                ()
    in
        if is_restart_marker(bst.marker) then let
            val () = scan_reset{n}(hdr, bst, sst)
        in
            true
        end else
            false
    end
end

fun decode_block_ac_fast{n:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    fab: !BufN(8192),
    dqt: !BufN(1024),
    ha: int,
    tq: int,
    c: int,
    data: !BufN(nd),
    dbase: int(db),
    k: int,
    bst: &JpgBits(n) >> _
): ScanRes = let
    val r = fast_ac_get(fab, ha, c)
    val run = iand(ishr(r, 4), 15)
    val s = iand(r, 15)
in
    if igt(s, bst.code_bits) then
        @{ok = false, k = k}
    else let
        val () = bst.code_buf := ishl(bst.code_buf, s)
        val () = bst.code_bits := isub(bst.code_bits, s)
        val k1 = iadd(k, run)
        val zig = dezigzag(k1)
        val dq = dequant_get(dqt, tq, zig)
        val cf = ashr(r, 8)
    in
        (* cf is in -128..127 by construction; the product is bounded for the IDCT *)
        if deq_in_range(cf, dq) then let
            val () = bufn_set32(data, dbase + zig, imul(cf, dq))
        in
            @{ok = true, k = iadd(k1, 1)}
        end else
            @{ok = false, k = k}
    end
end

fun decode_block_ac_val{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    dqt: !BufN(1024),
    tq: int,
    data: !BufN(nd),
    dbase: int(db),
    k1: int,
    s: int,
    bst: &JpgBits(n) >> _
): ScanRes = let
    val zig = dezigzag(k1)
    val diff = extend_receive(src, nsrc, bst, s)
    val dq = dequant_get(dqt, tq, zig)
in
    (* |diff| <= 2^15 - 1 (at most 15 bits); the dequantized value must stay
     within JPG_DEQ_MAX so the IDCT cannot overflow *)
    if deq_in_range(diff, dq) then let
        val () = bufn_set32(data, dbase + zig, imul(diff, dq))
    in
        @{ok = true, k = iadd(k1, 1)}
    end else
        @{ok = false, k = k1}
end

fun decode_block_ac_slow{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hac: !BufN(21056),
    dqt: !BufN(1024),
    ha: int,
    tq: int,
    data: !BufN(nd),
    dbase: int(db),
    k: int,
    bst: &JpgBits(n) >> _
): ScanRes = let
    val rs = huff_decode(src, nsrc, hac, ha, bst)
in
    if ilt(rs, 0) then
        @{ok = false, k = k}
    else let
        val s = iand(rs, 15)
        val run = iand(ishr(rs, 4), 15)
    in
        if ieq(s, 0) then (
            if ine(rs, 240) then
                @{ok = true, k = 64}
            else
                @{ok = true, k = iadd(k, 16)}
        ) else
            decode_block_ac_val(src, nsrc, dqt, tq, data, dbase, iadd(k, run), s, bst)
    end
end

fun decode_block_ac_step{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hac: !BufN(21056),
    fab: !BufN(8192),
    dqt: !BufN(1024),
    ha: int,
    tq: int,
    data: !BufN(nd),
    dbase: int(db),
    k: int,
    bst: &JpgBits(n) >> _
): ScanRes = let
    val () =
        if bst.code_bits < 16 then
            grow_buffer(src, nsrc, bst)
        else
            ()
    val c = iand(ishr(bst.code_buf, 23), 511)
    val r = fast_ac_get(fab, ha, c)
in
    if ine(r, 0) then
        decode_block_ac_fast{n}(fab, dqt, ha, tq, c, data, dbase, k, bst)
    else
        decode_block_ac_slow(src, nsrc, hac, dqt, ha, tq, data, dbase, k, bst)
end

(* The coefficient index only moves forward (every step adds at least one),
   so 64 - k is the measure. *)
fun decode_block_ac_loop
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {k:nat | k <= 64}
    .<64-k>.
(
    src: !BufN(c),
    nsrc: int(n),
    hac: !BufN(21056),
    fab: !BufN(8192),
    dqt: !BufN(1024),
    ha: int,
    tq: int,
    data: !BufN(nd),
    dbase: int(db),
    k: int(k),
    bst: &JpgBits(n) >> _
): bool =
    if k >= 64 then
        true
    else let
        val res = decode_block_ac_step(src, nsrc, hac, fab, dqt, ha, tq, data, dbase, k, bst)
    in
        if not(res.ok) then
            false
        else let
            val k2 = airlock_int(res.k)
        in
            if k2 <= k then
                false
            else if k2 >= 64 then
                true
            else
                decode_block_ac_loop(src, nsrc, hac, fab, dqt, ha, tq, data, dbase, k2, bst)
        end
    end

fun decode_block_baseline{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hdc: !BufN(21056),
    hac: !BufN(21056),
    fab: !BufN(8192),
    dqt: !BufN(1024),
    c_idx: JpgSel,
    tq: JpgSel,
    data: !BufN(nd),
    dbase: int(db),
    bst: &JpgBits(n) >> _
): bool = let
    val hd = jpg_hd(hdr, c_idx)
    val ha = jpg_ha(hdr, c_idx)
    val t = huff_decode(src, nsrc, hdc, hd, bst)
in
    if ilt(t, 0) orelse igt(t, 15) then
        false
    else let
        val diff =
            if igt(t, 0) then
                extend_receive(src, nsrc, bst, t)
            else
                0
        (* the predictor is kept within +-JPG_COEF_MAX, diff within +-32767, so the
       sum is below 65534 in magnitude and cannot overflow *)
        val dc = iadd(jpg_pred(hdr, c_idx), diff)
        val dq0 = dequant_get(dqt, tq, 0)
    in
        if coef_in_range(dc) andalso deq_in_range(dc, dq0) then let
            val () = jpg_pred_set(hdr, c_idx, dc)
            val () = zero_block(data, dbase)
            val () = bufn_set32(data, dbase, imul(dc, dq0))
        in
            decode_block_ac_loop(src, nsrc, hac, fab, dqt, ha, tq, data, dbase, 1, bst)
        end else
            false
    end
end

fun decode_prog_dc_first{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hdc: !BufN(21056),
    c_idx: JpgSel,
    data: !BufN(nd),
    dbase: int(db),
    sl: int,
    bst: &JpgBits(n) >> _
): bool = let
    val () = zero_block(data, dbase)
    val hd = jpg_hd(hdr, c_idx)
    val t = huff_decode(src, nsrc, hdc, hd, bst)
in
    if ilt(t, 0) orelse igt(t, 15) then
        false
    else let
        val diff =
            if igt(t, 0) then
                extend_receive(src, nsrc, bst, t)
            else
                0
        (* predictor and diff are within +-32767: the sum cannot overflow. sl <= 13,
       so a guarded dc shifted left stays below 2^28 and never wraps. *)
        val dc = iadd(jpg_pred(hdr, c_idx), diff)
    in
        if coef_in_range(dc) then let
            val sh = ishl(dc, sl)
        in
            if coef_in_range(sh) then let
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
    sl: int,
    bst: &JpgBits(n) >> _
): bool = let
    val b = get_bit(src, nsrc, bst)
    val cur = bufn_get32(data, dbase)
    (* A stored DC beyond JPG_COEF_MAX is left alone (never grown further, so no
     overflow however many refinement scans repeat); the dequantization at the
     end of the image then rejects it. *)
    val () =
        if ieq(b, 1) andalso coef_in_range(cur) then
            bufn_set32(data, dbase, iadd(cur, ishl(1, sl)))
        else
            ()
in
    true
end

fun decode_block_prog_dc{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hdc: !BufN(21056),
    c_idx: JpgSel,
    data: !BufN(nd),
    dbase: int(db),
    bst: &JpgBits(n) >> _
): bool = let
    val sh = hdr.succ_high
    val sl = hdr.succ_low
in
    if sh = 0 then
        decode_prog_dc_first(src, nsrc, hdr, hdc, c_idx, data, dbase, sl, bst)
    else
        decode_prog_dc_refine(src, nsrc, data, dbase, sl, bst)
end

fun prog_ac_first_fast{n:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    fab: !BufN(8192),
    ha: int,
    sl: int,
    c: int,
    data: !BufN(nd),
    dbase: int(db),
    k: int,
    bst: &JpgBits(n) >> _
): ScanRes = let
    val r = fast_ac_get(fab, ha, c)
    val run = iand(ishr(r, 4), 15)
    val s = iand(r, 15)
in
    if igt(s, bst.code_bits) then
        @{ok = false, k = k}
    else let
        val () = bst.code_buf := ishl(bst.code_buf, s)
        val () = bst.code_bits := isub(bst.code_bits, s)
        val k1 = iadd(k, run)
        val zig = dezigzag(k1)
        (* ashr(r, 8) is in -128..127 and sl <= 13: the shift cannot wrap *)
        val v = ishl(ashr(r, 8), sl)
    in
        if coef_in_range(v) then let
            val () = bufn_set32(data, dbase + zig, v)
        in
            @{ok = true, k = iadd(k1, 1)}
        end else
            @{ok = false, k = k}
    end
end

fun prog_ac_first_eob{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    run: int,
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): ScanRes = let
    val eob0 = ishl(1, run)
    val eob =
        if igt(run, 0) then
            iadd(eob0, get_bits(src, nsrc, bst, run))
        else
            eob0
    val () = sst.eob_run := isub(eob, 1)
in
    @{ok = true, k = 64}
end

fun prog_ac_first_val{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    sl: int,
    data: !BufN(nd),
    dbase: int(db),
    k1: int,
    s: int,
    bst: &JpgBits(n) >> _
): ScanRes = let
    val zig = dezigzag(k1)
    val diff = extend_receive(src, nsrc, bst, s)
    (* |diff| <= 32767 and sl <= 13: the shift stays below 2^28 *)
    val v = ishl(diff, sl)
in
    if coef_in_range(v) then let
        val () = bufn_set32(data, dbase + zig, v)
    in
        @{ok = true, k = iadd(k1, 1)}
    end else
        @{ok = false, k = k1}
end

fun prog_ac_first_slow{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hac: !BufN(21056),
    ha: int,
    sl: int,
    data: !BufN(nd),
    dbase: int(db),
    k: int,
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): ScanRes = let
    val rs = huff_decode(src, nsrc, hac, ha, bst)
in
    if ilt(rs, 0) then
        @{ok = false, k = k}
    else let
        val s = iand(rs, 15)
        val run = iand(ishr(rs, 4), 15)
    in
        if ieq(s, 0) then (
            if ilt(run, 15) then
                prog_ac_first_eob(src, nsrc, run, bst, sst)
            else
                @{ok = true, k = iadd(k, 16)}
        ) else
            prog_ac_first_val(src, nsrc, sl, data, dbase, iadd(k, run), s, bst)
    end
end

fun prog_ac_first_step{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hac: !BufN(21056),
    fab: !BufN(8192),
    ha: int,
    sl: int,
    data: !BufN(nd),
    dbase: int(db),
    k: int,
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): ScanRes = let
    val () =
        if bst.code_bits < 16 then
            grow_buffer(src, nsrc, bst)
        else
            ()
    val c = iand(ishr(bst.code_buf, 23), 511)
    val r = fast_ac_get(fab, ha, c)
in
    if ine(r, 0) then
        prog_ac_first_fast{n}(fab, ha, sl, c, data, dbase, k, bst)
    else
        prog_ac_first_slow(src, nsrc, hac, ha, sl, data, dbase, k, bst, sst)
end

fun prog_ac_first_loop
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {k:nat | k <= 64}
    .<64-k>.
(
    src: !BufN(c),
    nsrc: int(n),
    hac: !BufN(21056),
    fab: !BufN(8192),
    ha: int,
    sl: int,
    se: int,
    data: !BufN(nd),
    dbase: int(db),
    k: int(k),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool =
    if igt(k, se) then
        true
    else if k >= 64 then
        true
    else let
        val res = prog_ac_first_step(src, nsrc, hac, fab, ha, sl, data, dbase, k, bst, sst)
    in
        if not(res.ok) then
            false
        else let
            val k2 = airlock_int(res.k)
        in
            if k2 <= k then
                false
            else if k2 >= 64 then
                true
            else
                prog_ac_first_loop(src, nsrc, hac, fab, ha, sl, se, data, dbase, k2, bst, sst)
        end
    end

fun refine_coeff{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}{z:nat | z < 64}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    data: !BufN(nd),
    dbase: int(db),
    zig: int(z),
    bit: int
): void = let
    val p = bufn_get32(data, dbase + zig)
in
    if ine(p, 0) then let
        val b = get_bit(src, nsrc, bst)
    in
        (* Sticky bound: a coefficient already outside JPG_COEF_MAX is not grown any
       further (repeated refinement scans could otherwise walk it to INT_MAX);
       the end-of-image dequantization rejects it. bit <= 2^13. *)
        if ieq(b, 1) andalso ieq(iand(p, bit), 0) andalso coef_in_range(p) then let
            val next_p = if igt(p, 0) then iadd(p, bit) else isub(p, bit)
            val () = bufn_set32(data, dbase + zig, next_p)
        in
            ()
        end else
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
    bit: int,
    k: int(k),
    se: int
): void =
    if igt(k, se) then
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
    bit: int,
    k: int,
    se: int
): void = let
    val kk = nat_of(k)
in
    if kk <= 64 then
        refine_eob_loop(src, nsrc, bst, data, dbase, bit, kk, se)
    else
        ()
end

fun refine_advance_loop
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
    bit: int,
    s: int,
    r: int,
    k: int(k),
    se: int
): AdvanceRes =
    if igt(k, se) then
        @{k = k, done = true}
    else if k >= 64 then
        @{k = k, done = true}
    else let
        val zig = dezigzag(k)
        val p = bufn_get32(data, dbase + zig)
    in
        if ine(p, 0) then let
            val () = refine_coeff(src, nsrc, bst, data, dbase, zig, bit)
        in
            refine_advance_loop(src, nsrc, bst, data, dbase, bit, s, r, k + 1, se)
        end else if ieq(r, 0) then let
            val () = bufn_set32(data, dbase + zig, s)
        in
            @{k = k + 1, done = false}
        end else
            refine_advance_loop(src, nsrc, bst, data, dbase, bit, s, isub(r, 1), k + 1, se)
    end

fun refine_advance_run{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    data: !BufN(nd),
    dbase: int(db),
    bit: int,
    s: int,
    r: int,
    k: int,
    se: int
): AdvanceRes = let
    val kk = nat_of(k)
in
    if kk <= 64 then
        refine_advance_loop(src, nsrc, bst, data, dbase, bit, s, r, kk, se)
    else
        @{k = k, done = true}
end

typedef RefineStepRes = @{
    k = int,
    ok = bool,
    done = bool
}

fun prog_ac_refine_zero{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _,
    data: !BufN(nd),
    dbase: int(db),
    bit: int,
    se: int,
    k: int,
    r0: int
): RefineStepRes =
    if ilt(r0, 15) then let
        val eob0 = isub(ishl(1, r0), 1)
        val eob =
            if igt(r0, 0) then
                iadd(eob0, get_bits(src, nsrc, bst, r0))
            else
                eob0
        val () = sst.eob_run := eob
        val adv = refine_advance_run(src, nsrc, bst, data, dbase, bit, 0, 64, k, se)
    in
        @{k = adv.k, ok = true, done = true}
    end else let
        val adv = refine_advance_run(src, nsrc, bst, data, dbase, bit, 0, 15, k, se)
    in
        @{k = adv.k, ok = true, done = adv.done}
    end

fun prog_ac_refine_step{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _,
    data: !BufN(nd),
    dbase: int(db),
    bit: int,
    se: int,
    k: int,
    rs: int
): RefineStepRes = let
    val s0 = iand(rs, 15)
    val r0 = iand(ishr(rs, 4), 15)
in
    if ieq(s0, 0) then
        prog_ac_refine_zero(src, nsrc, bst, sst, data, dbase, bit, se, k, r0)
    else if ine(s0, 1) then
        @{k = k, ok = false, done = true}
    else let
        val b = get_bit(src, nsrc, bst)
        val s = if ieq(b, 1) then bit else isub(0, bit)
        val adv = refine_advance_run(src, nsrc, bst, data, dbase, bit, s, r0, k, se)
    in
        @{k = adv.k, ok = true, done = adv.done}
    end
end

fun prog_ac_refine_loop
    {n:jpg_len}
    {c:nat}
    {nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}
    {k:nat | k <= 64}
    .<64-k>.
(
    src: !BufN(c),
    nsrc: int(n),
    hac: !BufN(21056),
    ha: int,
    bit: int,
    se: int,
    data: !BufN(nd),
    dbase: int(db),
    k: int(k),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool =
    if igt(k, se) then
        true
    else if k >= 64 then
        true
    else let
        val rs = huff_decode(src, nsrc, hac, ha, bst)
    in
        if ilt(rs, 0) then
            false
        else let
            val res = prog_ac_refine_step(src, nsrc, bst, sst, data, dbase, bit, se, k, rs)
        in
            if not(res.ok) then
                false
            else if res.done then
                true
            else let
                val k2 = airlock_int(res.k)
            in
                if k2 <= k then
                    false
                else if k2 >= 64 then
                    true
                else
                    prog_ac_refine_loop(src, nsrc, hac, ha, bit, se, data, dbase, k2, bst, sst)
            end
        end
    end

fun decode_prog_ac_first{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hac: !BufN(21056),
    fab: !BufN(8192),
    ha: int,
    sl: int,
    se: int,
    ss: int,
    data: !BufN(nd),
    dbase: int(db),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool =
    if igt(sst.eob_run, 0) then let
        val () = sst.eob_run := isub(sst.eob_run, 1)
    in
        true
    end else let
        val kk = nat_of(ss)
    in
        if kk <= 64 then
            prog_ac_first_loop(src, nsrc, hac, fab, ha, sl, se, data, dbase, kk, bst, sst)
        else
            true
    end

fun decode_prog_ac_refine_run{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hac: !BufN(21056),
    ha: int,
    bit: int,
    se: int,
    ss: int,
    data: !BufN(nd),
    dbase: int(db),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool = let
    val kk = nat_of(ss)
in
    if kk <= 64 then
        prog_ac_refine_loop(src, nsrc, hac, ha, bit, se, data, dbase, kk, bst, sst)
    else
        true
end

fun decode_prog_ac_refine{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hac: !BufN(21056),
    ha: int,
    sl: int,
    se: int,
    ss: int,
    data: !BufN(nd),
    dbase: int(db),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool = let
    val bit = ishl(1, sl)
in
    if igt(sst.eob_run, 0) then let
        val () = sst.eob_run := isub(sst.eob_run, 1)
        val () = refine_block_eob(src, nsrc, bst, data, dbase, bit, ss, se)
    in
        true
    end else
        decode_prog_ac_refine_run(src, nsrc, hac, ha, bit, se, ss, data, dbase, bst, sst)
end

fun decode_block_prog_ac{n:jpg_len}{c:nat}{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    src: !BufN(c),
    nsrc: int(n),
    hdr: &JpgHeader,
    hac: !BufN(21056),
    fab: !BufN(8192),
    c_idx: JpgSel,
    data: !BufN(nd),
    dbase: int(db),
    bst: &JpgBits(n) >> _,
    sst: &ScanState >> _
): bool = let
    val ss = hdr.spec_start
    val se = hdr.spec_end
    val sh = hdr.succ_high
    val sl = hdr.succ_low
    val ha = jpg_ha(hdr, c_idx)
in
    if sh = 0 then
        decode_prog_ac_first(src, nsrc, hac, fab, ha, sl, se, ss, data, dbase, bst, sst)
    else
        decode_prog_ac_refine(src, nsrc, hac, ha, sl, se, ss, data, dbase, bst, sst)
end

#endif
