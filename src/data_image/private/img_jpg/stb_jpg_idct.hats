#ifndef ANTHRACITE_STB_JPG_IDCT_HATS
#define ANTHRACITE_STB_JPG_IDCT_HATS

macdef IDCT_CONST_0_541 = 2217
macdef IDCT_CONST_N1_847 = ~7567
macdef IDCT_CONST_0_765 = 3135
macdef IDCT_CONST_1_175 = 4816
macdef IDCT_CONST_0_298 = 1223
macdef IDCT_CONST_2_053 = 8410
macdef IDCT_CONST_3_072 = 12586
macdef IDCT_CONST_1_501 = 6149
macdef IDCT_CONST_N0_899 = ~3685
macdef IDCT_CONST_N2_562 = ~10497
macdef IDCT_CONST_N1_961 = ~8034
macdef IDCT_CONST_N0_390 = ~1597
macdef IDCT_COL_BIAS = 512
macdef IDCT_ROW_BIAS = 16842752

(* Overflow bound (BUG-047): every coefficient reaching this transform has
   |d| <= JPG_DEQ_MAX = 2048 (dequantize_bn / the baseline decoders reject
   anything larger). Each butterfly output is an integer combination of the
   eight inputs with absolute coefficient sum at most 30610, so a column-pass
   word is below 30610*2048 + bias = 6.3e7, shifts down to |v| <= 61300, and a
   row-pass word is below 30610*61300 + 2^24 = 1.89e9 < 2^31 - 1. Every
   intermediate product (p5, o1..o4, t0..t3) is bounded by the same sum. *)

typedef IdctEven = @{
    x0 = int,
    x1 = int,
    x2 = int,
    x3 = int,
    t2 = int,
    t3 = int
}

typedef IdctOdd = @{
    t0 = int,
    t1 = int,
    t2 = int,
    t3 = int
}

fun idct_calc_even(s0: int, s2: int, s4: int, s6: int, bias: int): IdctEven = let
    val p1 = imul(iadd(s2, s6), IDCT_CONST_0_541)
    val t2 = iadd(p1, imul(s6, IDCT_CONST_N1_847))
    val t3 = iadd(p1, imul(s2, IDCT_CONST_0_765))
    val t0 = imul(iadd(s0, s4), 4096)
    val t1 = imul(isub(s0, s4), 4096)
in
    @{
        x0 = iadd(iadd(t0, t3), bias),
        x1 = iadd(iadd(t1, t2), bias),
        x2 = iadd(isub(t1, t2), bias),
        x3 = iadd(isub(t0, t3), bias),
        t2 = t2,
        t3 = t3
    }
end

fun idct_calc_odd(s1: int, s3: int, s5: int, s7: int): IdctOdd = let
    val p3 = iadd(s7, s3)
    and p4 = iadd(s5, s1)
    val p1 = iadd(s7, s1)
    and p2 = iadd(s5, s3)
    val p5 = imul(iadd(p3, p4), IDCT_CONST_1_175)
    val o1 = iadd(p5, imul(p1, IDCT_CONST_N0_899))
    val o2 = iadd(p5, imul(p2, IDCT_CONST_N2_562))
    val o3 = imul(p3, IDCT_CONST_N1_961)
    val o4 = imul(p4, IDCT_CONST_N0_390)
in
    @{
        t0 = iadd(iadd(imul(s7, IDCT_CONST_0_298), o1), o3),
        t1 = iadd(iadd(imul(s5, IDCT_CONST_2_053), o2), o4),
        t2 = iadd(iadd(imul(s3, IDCT_CONST_3_072), o2), o3),
        t3 = iadd(iadd(imul(s1, IDCT_CONST_1_501), o1), o4)
    }
end

(* Everything below works on local BufN views (buf_index_var). The value buffer
   is 64 words and the coefficient block is 64 words at word sbase: the capacity
   of each is checked once per block in idct_block_bn, which gives the loop
   counters (c, r < 8) proven word indices. The destination plane is checked
   once per 8-byte row. *)
fun idct_col_save{nv:nat | nv >= 256}{c:nat | c < 8}(
    val_buf: !BufN(nv),
    c: int(c),
    ev: IdctEven,
    od: IdctOdd
): void = let
    val () = bufn_set32(val_buf, c, ashr(iadd(ev.x0, od.t3), 10))
    val () = bufn_set32(val_buf, c + 56, ashr(isub(ev.x0, od.t3), 10))
    val () = bufn_set32(val_buf, c + 8, ashr(iadd(ev.x1, od.t2), 10))
    val () = bufn_set32(val_buf, c + 48, ashr(isub(ev.x1, od.t2), 10))
    val () = bufn_set32(val_buf, c + 16, ashr(iadd(ev.x2, od.t1), 10))
    val () = bufn_set32(val_buf, c + 40, ashr(isub(ev.x2, od.t1), 10))
    val () = bufn_set32(val_buf, c + 24, ashr(iadd(ev.x3, od.t0), 10))
    val () = bufn_set32(val_buf, c + 32, ashr(isub(ev.x3, od.t0), 10))
in
end

fun idct_col_shortcut{nv:nat | nv >= 256}{c:nat | c < 8}(
    val_buf: !BufN(nv),
    c: int(c),
    d0: int
): void = let
    val term = imul(d0, 4)
    val () = bufn_set32(val_buf, c, term)
    val () = bufn_set32(val_buf, c + 8, term)
    val () = bufn_set32(val_buf, c + 16, term)
    val () = bufn_set32(val_buf, c + 24, term)
    val () = bufn_set32(val_buf, c + 32, term)
    val () = bufn_set32(val_buf, c + 40, term)
    val () = bufn_set32(val_buf, c + 48, term)
    val () = bufn_set32(val_buf, c + 56, term)
in
end

fun idct_col_full{nv:nat | nv >= 256}{c:nat | c < 8}(
    val_buf: !BufN(nv),
    c: int(c),
    d0: int,
    d1: int,
    d2: int,
    d3: int,
    d4: int,
    d5: int,
    d6: int,
    d7: int
): void = let
    val ev = idct_calc_even(d0, d2, d4, d6, IDCT_COL_BIAS)
    val od = idct_calc_odd(d1, d3, d5, d7)
in
    idct_col_save(val_buf, c, ev, od)
end

fun idct_col{nv,nd,sb:nat | nv >= 256; 4 * sb + 256 <= nd}{c:nat | c < 8}(
    val_buf: !BufN(nv),
    data: !BufN(nd),
    sb: int(sb),
    c: int(c)
): void = let
    val d0 = bufn_get32(data, sb + c)
    val d1 = bufn_get32(data, sb + c + 8)
    val d2 = bufn_get32(data, sb + c + 16)
    val d3 = bufn_get32(data, sb + c + 24)
    val d4 = bufn_get32(data, sb + c + 32)
    val d5 = bufn_get32(data, sb + c + 40)
    val d6 = bufn_get32(data, sb + c + 48)
    val d7 = bufn_get32(data, sb + c + 56)
in
    if ieq(d1, 0)
        andalso ieq(d2, 0)
        andalso ieq(d3, 0)
        andalso ieq(d4, 0)
        andalso ieq(d5, 0)
        andalso ieq(d6, 0)
        andalso ieq(d7, 0)
    then
        idct_col_shortcut(val_buf, c, d0)
    else
        idct_col_full(val_buf, c, d0, d1, d2, d3, d4, d5, d6, d7)
end

fun idct_cols{nv,nd,sb:nat | nv >= 256; 4 * sb + 256 <= nd}{c:nat | c <= 8} .<8-c>. (
    val_buf: !BufN(nv),
    data: !BufN(nd),
    sb: int(sb),
    c: int(c)
): void =
    if c >= 8 then
        ()
    else let
        val () = idct_col(val_buf, data, sb, c)
    in
        idct_cols(val_buf, data, sb, c + 1)
    end

fun idct_row_save{nd:nat}{b:nat | b + 8 <= nd}(
    dst: !BufN(nd),
    b: int(b),
    ev: IdctEven,
    od: IdctOdd
): void = let
    val () = bufn_set(dst, b, clamp255(ashr(iadd(ev.x0, od.t3), 17)))
    val () = bufn_set(dst, b + 7, clamp255(ashr(isub(ev.x0, od.t3), 17)))
    val () = bufn_set(dst, b + 1, clamp255(ashr(iadd(ev.x1, od.t2), 17)))
    val () = bufn_set(dst, b + 6, clamp255(ashr(isub(ev.x1, od.t2), 17)))
    val () = bufn_set(dst, b + 2, clamp255(ashr(iadd(ev.x2, od.t1), 17)))
    val () = bufn_set(dst, b + 5, clamp255(ashr(isub(ev.x2, od.t1), 17)))
    val () = bufn_set(dst, b + 3, clamp255(ashr(iadd(ev.x3, od.t0), 17)))
    val () = bufn_set(dst, b + 4, clamp255(ashr(isub(ev.x3, od.t0), 17)))
in
end

fun idct_row{nd,nv:nat | nv >= 256}{b:nat | b + 8 <= nd}{r:nat | r < 8}(
    dst: !BufN(nd),
    b: int(b),
    val_buf: !BufN(nv),
    r: int(r)
): void = let
    val v0 = bufn_get32(val_buf, 8 * r)
    val v1 = bufn_get32(val_buf, 8 * r + 1)
    val v2 = bufn_get32(val_buf, 8 * r + 2)
    val v3 = bufn_get32(val_buf, 8 * r + 3)
    val v4 = bufn_get32(val_buf, 8 * r + 4)
    val v5 = bufn_get32(val_buf, 8 * r + 5)
    val v6 = bufn_get32(val_buf, 8 * r + 6)
    val v7 = bufn_get32(val_buf, 8 * r + 7)
    val ev = idct_calc_even(v0, v2, v4, v6, IDCT_ROW_BIAS)
    val od = idct_calc_odd(v1, v3, v5, v7)
in
    idct_row_save(dst, b, ev, od)
end

(* One check per destination row: the 8 bytes at out_off + r * out_stride.
   False when a row does not fit its plane. *)
fun idct_rows{nd,nv:nat | nv >= 256}{r:nat | r <= 8} .<8-r>. (
    dst: !BufN(nd),
    out_off: int,
    out_stride: int,
    val_buf: !BufN(nv),
    r: int(r)
): bool =
    if r >= 8 then
        true
    else let
        val db = airlock_int(iadd(out_off, imul(r, out_stride)))
    in
        if db >= 0 then (
            if db + 8 <= bufn_capacity(dst) then let
                val () = idct_row(dst, db, val_buf, r)
            in
                idct_rows(dst, out_off, out_stride, val_buf, r + 1)
            end else
                false
        ) else
            false
    end

(* One check per block: the value buffer holds 64 words and the coefficient
   block is the 64 words at word sbase. False rejects the image. *)
fun stbi_idct_block{np,nd,nv:nat}(
    dst: !BufN(np),
    out_off: int,
    out_stride: int,
    data: !BufN(nd),
    sbase: int,
    val_buf: !BufN(nv)
): bool = let
    val sb = airlock_int(sbase)
in
    if bufn_capacity(val_buf) >= 256 then (
        if sb >= 0 then (
            if 4 * sb + 256 <= bufn_capacity(data) then let
                val () = idct_cols(val_buf, data, sb, 0)
            in
                idct_rows(dst, out_off, out_stride, val_buf, 0)
            end else
                false
        ) else
            false
    ) else
        false
end

#endif
