#ifndef ANTHRACITE_STB_JPG_TABLES_HATS
#define ANTHRACITE_STB_JPG_TABLES_HATS

fun dezigzag_0_15(k: int): [z:nat | z < 64] int(z) =
    if ieq(k, 0) then
        0
    else if ieq(k, 1) then
        1
    else if ieq(k, 2) then
        8
    else if ieq(k, 3) then
        16
    else if ieq(k, 4) then
        9
    else if ieq(k, 5) then
        2
    else if ieq(k, 6) then
        3
    else if ieq(k, 7) then
        10
    else if ieq(k, 8) then
        17
    else if ieq(k, 9) then
        24
    else if ieq(k, 10) then
        32
    else if ieq(k, 11) then
        25
    else if ieq(k, 12) then
        18
    else if ieq(k, 13) then
        11
    else if ieq(k, 14) then
        4
    else
        5

fun dezigzag_16_31(k: int): [z:nat | z < 64] int(z) =
    if ieq(k, 16) then
        12
    else if ieq(k, 17) then
        19
    else if ieq(k, 18) then
        26
    else if ieq(k, 19) then
        33
    else if ieq(k, 20) then
        40
    else if ieq(k, 21) then
        48
    else if ieq(k, 22) then
        41
    else if ieq(k, 23) then
        34
    else if ieq(k, 24) then
        27
    else if ieq(k, 25) then
        20
    else if ieq(k, 26) then
        13
    else if ieq(k, 27) then
        6
    else if ieq(k, 28) then
        7
    else if ieq(k, 29) then
        14
    else if ieq(k, 30) then
        21
    else
        28

fun dezigzag_32_47(k: int): [z:nat | z < 64] int(z) =
    if ieq(k, 32) then
        35
    else if ieq(k, 33) then
        42
    else if ieq(k, 34) then
        49
    else if ieq(k, 35) then
        56
    else if ieq(k, 36) then
        57
    else if ieq(k, 37) then
        50
    else if ieq(k, 38) then
        43
    else if ieq(k, 39) then
        36
    else if ieq(k, 40) then
        29
    else if ieq(k, 41) then
        22
    else if ieq(k, 42) then
        15
    else if ieq(k, 43) then
        23
    else if ieq(k, 44) then
        30
    else if ieq(k, 45) then
        37
    else if ieq(k, 46) then
        44
    else
        51

fun dezigzag_48_63(k: int): [z:nat | z < 64] int(z) =
    if ieq(k, 48) then
        58
    else if ieq(k, 49) then
        59
    else if ieq(k, 50) then
        52
    else if ieq(k, 51) then
        45
    else if ieq(k, 52) then
        38
    else if ieq(k, 53) then
        31
    else if ieq(k, 54) then
        39
    else if ieq(k, 55) then
        46
    else if ieq(k, 56) then
        53
    else if ieq(k, 57) then
        60
    else if ieq(k, 58) then
        61
    else if ieq(k, 59) then
        54
    else if ieq(k, 60) then
        47
    else if ieq(k, 61) then
        55
    else if ieq(k, 62) then
        62
    else
        63

fun dezigzag(k: int): [z:nat | z < 64] int(z) =
    if ilt(k, 0) then
        0
    else if ilt(k, 16) then
        dezigzag_0_15(k)
    else if ilt(k, 32) then
        dezigzag_16_31(k)
    else if ilt(k, 48) then
        dezigzag_32_47(k)
    else if ilt(k, 64) then
        dezigzag_48_63(k)
    else
        63

fun dequant_get(dqt: !BufN(1024), tbl: int, idx: int): int = let
    val t = mask3(tbl)
    val i = mask6(idx)
in
    bufn_get32(dqt, 64 * t + i)
end

fun dequant_set(dqt: !BufN(1024), tbl: int, idx: int, v: int): void = let
    val t = mask3(tbl)
    val i = mask6(idx)
in
    bufn_set32(dqt, 64 * t + i, v)
end

(* True when |c| <= JPG_COEF_MAX: the value can be a 16-bit JPEG coefficient. *)
fun coef_in_range(c: int): bool = ile(c, JPG_COEF_MAX) andalso ige(c, isub(0, JPG_COEF_MAX))

(* True when |c * dq| <= JPG_DEQ_MAX, decided without forming the product
   (c * dq can exceed int for c up to 2^31 and dq up to 65535): for dq > 0,
   |c * dq| <= M iff |c| <= floor(M / dq). dq = 0 gives product 0. *)
fun deq_in_range(c: int, dq: int): bool =
    if ile(dq, 0) then
        ieq(dq, 0)
    else let
        val lim = idiv(JPG_DEQ_MAX, dq)
    in
        ile(c, lim) andalso ige(c, isub(0, lim))
    end

(* A coefficient block is 64 words at word db; the caller proves
   4*db + 256 <= nd once per block, then the loop counters are proven. *)
fun zero_block_loop{nd,db:nat | 4 * db + 256 <= nd}{i:nat | i <= 64} .<64-i>. (
    data: !BufN(nd),
    db: int(db),
    i: int(i)
): void =
    if i >= 64 then
        ()
    else let
        val () = bufn_set32(data, db + i, 0)
    in
        zero_block_loop(data, db, i + 1)
    end

fun zero_block{nd,db:nat | 4 * db + 256 <= nd}(data: !BufN(nd), db: int(db)): void =
    zero_block_loop(data, db, 0)

(* The quantization table owner is 4 tables of 64 words; tbl is masked to 0..3. *)
fun dequantize_loop
    {nd,nq,db,tb:nat | 4 * db + 256 <= nd; tb <= 3; 1024 <= nq}
    {i:nat | i <= 64}
    .<64-i>.
(data: !BufN(nd), db: int(db), dqt: !BufN(nq), tb: int(tb), i: int(i)): bool =
    if i >= 64 then
        true
    else let
        val dq = bufn_get32(dqt, 64 * tb + i)
        val w = bufn_get32(data, db + i)
    in
        if deq_in_range(w, dq) then let
            val () = bufn_set32(data, db + i, imul(w, dq))
        in
            dequantize_loop(data, db, dqt, tb, i + 1)
        end else
            false
    end

(* One check per block: the 64 words at word dbase of data; false when the
   block does not fit, which rejects the image. *)
fun dequantize_bn{nd:nat}(data: !BufN(nd), dbase: int, dqt: !BufN(1024), tbl: int): bool = let
    val db = airlock_int(dbase)
    val tb = mask3(tbl)
in
    if db >= 0 then (
        if 4 * db + 256 <= bufn_capacity(data) then
            dequantize_loop(data, db, dqt, tb, 0)
        else
            false
    ) else
        false
end

#endif
