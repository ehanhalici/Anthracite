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

(* Overflow bound (BUG-047), now in the types: every coefficient reaching this
   transform is a JpgDeq, |d| <= JPG_DEQ_MAX = 2048 (dequantize_bn / the
   baseline decoders reject anything larger). Each of the eight outputs of the
   one-dimensional transform is an integer combination of its eight inputs
   with absolute coefficient sum at most 30610 (IdctWord), and so is every
   intermediate. The column pass, inputs |d| <= 2048 and bias 512, gives words
   of at most 30610 * 2048 + 512 that shift down to |v| <= 61220 (JpgCol); the
   row pass, inputs |v| <= 61220 and bias 2^24 + 2^16, gives words of at most
   30610 * 61220 + 16842752 = 1890786952 < 2^31 - 1. *)
stadef IDCT_COL_MAX = 61220

typedef JpgCol = [v:int | ~IDCT_COL_MAX <= v; v <= IDCT_COL_MAX] int(v)

(* The column pass output: 64 words, row r at 8 * r. *)
typedef JpgColBlock = @[JpgCol][64]

fun col_block_init(cols: &JpgColBlock? >> JpgColBlock):<!ntm,!wrt> void =
    array_initize_elt<JpgCol>(cols, i2sz(64), 0)

typedef IdctIn(b:int) = [s:int | ~b <= s; s <= b] int(s)

typedef IdctWord(b:int,bias:int) = [w:int | ~30610 * b + bias <= w; w <= 30610 * b + bias] int(w)

(* The eight words of one transform, before the shift: out k and out 7 - k
   are the even part plus and minus the odd part. *)
typedef IdctOut(b:int,bias:int) = @{
    w0 = IdctWord(b, bias),
    w1 = IdctWord(b, bias),
    w2 = IdctWord(b, bias),
    w3 = IdctWord(b, bias),
    w4 = IdctWord(b, bias),
    w5 = IdctWord(b, bias),
    w6 = IdctWord(b, bias),
    w7 = IdctWord(b, bias)
}

(* stb's one-dimensional IDCT of eight inputs of at most b, the bias added to
   every output. *)
fn idct_1d{b:nat | b <= IDCT_COL_MAX}{bias:nat | bias <= 16842752}(
    s0: IdctIn(b),
    s1: IdctIn(b),
    s2: IdctIn(b),
    s3: IdctIn(b),
    s4: IdctIn(b),
    s5: IdctIn(b),
    s6: IdctIn(b),
    s7: IdctIn(b),
    bias: int(bias)
):<> IdctOut(b, bias) = let
    (* even part *)
    val e1 = (s2 + s6) * IDCT_CONST_0_541
    val e2 = e1 + s6 * IDCT_CONST_N1_847
    val e3 = e1 + s2 * IDCT_CONST_0_765
    val e0 = (s0 + s4) * 4096
    val f1 = (s0 - s4) * 4096
    val x0 = e0 + e3 + bias
    val x1 = f1 + e2 + bias
    val x2 = f1 - e2 + bias
    val x3 = e0 - e3 + bias
    (* odd part *)
    val p3 = s7 + s3
    val p4 = s5 + s1
    val p1 = s7 + s1
    val p2 = s5 + s3
    val p5 = (p3 + p4) * IDCT_CONST_1_175
    val o1 = p5 + p1 * IDCT_CONST_N0_899
    val o2 = p5 + p2 * IDCT_CONST_N2_562
    val o3 = p3 * IDCT_CONST_N1_961
    val o4 = p4 * IDCT_CONST_N0_390
    val t0 = s7 * IDCT_CONST_0_298 + o1 + o3
    val t1 = s5 * IDCT_CONST_2_053 + o2 + o4
    val t2 = s3 * IDCT_CONST_3_072 + o2 + o3
    val t3 = s1 * IDCT_CONST_1_501 + o1 + o4
in
    @{
        w0 = x0 + t3,
        w1 = x1 + t2,
        w2 = x2 + t1,
        w3 = x3 + t0,
        w4 = x3 - t0,
        w5 = x2 - t1,
        w6 = x1 - t2,
        w7 = x0 - t3
    }
end

(* A column word shifted down by 10 bits (stb's arithmetic shift, a floor
   division): the word is raised by a multiple of 1024 that makes it a natural
   number, divided, and lowered by the same multiple over 1024. *)
fn idct_col_shift(w: IdctWord(2048, 512)):<> JpgCol = (w + 1024 * 61221) / 1024 - 61221

(* A row word shifted down by 17 bits and clamped to a sample: a negative word
   shifts to a negative value, which clamps to 0. *)
fn idct_row_sample(w: IdctWord(IDCT_COL_MAX, 16842752)):<> [v:nat | v < 256] int(v) =
    if w < 0 then
        0
    else let
        val v = w / 131072
    in
        if v > 255 then 255 else v
    end

(* Column c of the coefficient block into column c of the column words. *)
fun idct_col_save{c:nat | c < 8}(
    cols: &JpgColBlock,
    c: int(c),
    o: IdctOut(2048, 512)
):<!ntm,!wrt> void = let
    val () = cols.[c] := idct_col_shift(o.w0)
    val () = cols.[c + 8] := idct_col_shift(o.w1)
    val () = cols.[c + 16] := idct_col_shift(o.w2)
    val () = cols.[c + 24] := idct_col_shift(o.w3)
    val () = cols.[c + 32] := idct_col_shift(o.w4)
    val () = cols.[c + 40] := idct_col_shift(o.w5)
    val () = cols.[c + 48] := idct_col_shift(o.w6)
in
    cols.[c + 56] := idct_col_shift(o.w7)
end

(* A column whose AC coefficients are all zero: every word is d0 * 4 (what
   the full transform gives, 4096 * d0 + 512 shifted down by 10). *)
fun idct_col_shortcut{c:nat | c < 8}(
    cols: &JpgColBlock,
    c: int(c),
    d0: JpgDeq
):<!ntm,!wrt> void = let
    val term = d0 * 4
    val () = cols.[c] := term
    val () = cols.[c + 8] := term
    val () = cols.[c + 16] := term
    val () = cols.[c + 24] := term
    val () = cols.[c + 32] := term
    val () = cols.[c + 40] := term
    val () = cols.[c + 48] := term
in
    cols.[c + 56] := term
end

fun idct_col{c:nat | c < 8}(cols: &JpgColBlock, blk: &JpgDeqBlock, c: int(c)):<!ntm,!wrt> void = let
    val d0 = blk.[c]
    val d1 = blk.[c + 8]
    val d2 = blk.[c + 16]
    val d3 = blk.[c + 24]
    val d4 = blk.[c + 32]
    val d5 = blk.[c + 40]
    val d6 = blk.[c + 48]
    val d7 = blk.[c + 56]
in
    if d1 = 0
        andalso d2 = 0
        andalso d3 = 0
        andalso d4 = 0
        andalso d5 = 0
        andalso d6 = 0
        andalso d7 = 0
    then
        idct_col_shortcut(cols, c, d0)
    else
        idct_col_save(cols, c, idct_1d{2048}(d0, d1, d2, d3, d4, d5, d6, d7, IDCT_COL_BIAS))
end

fun idct_cols{c:nat | c <= 8} .<8-c>. (
    cols: &JpgColBlock,
    blk: &JpgDeqBlock,
    c: int(c)
):<!ntm,!wrt> void =
    if c >= 8 then
        ()
    else let
        val () = idct_col(cols, blk, c)
    in
        idct_cols(cols, blk, c + 1)
    end

fun idct_row_save{nd:nat | nd <= SZ_MAX}{b:nat | b + 8 <= nd}(
    dst: !BufN(nd),
    b: int(b),
    o: IdctOut(IDCT_COL_MAX, 16842752)
):<!ntm,!wrt> void = let
    val () = bufn_set(dst, b, idct_row_sample(o.w0))
    val () = bufn_set(dst, b + 1, idct_row_sample(o.w1))
    val () = bufn_set(dst, b + 2, idct_row_sample(o.w2))
    val () = bufn_set(dst, b + 3, idct_row_sample(o.w3))
    val () = bufn_set(dst, b + 4, idct_row_sample(o.w4))
    val () = bufn_set(dst, b + 5, idct_row_sample(o.w5))
    val () = bufn_set(dst, b + 6, idct_row_sample(o.w6))
in
    bufn_set(dst, b + 7, idct_row_sample(o.w7))
end

fun idct_row{nd:nat | nd <= SZ_MAX}{b:nat | b + 8 <= nd}{r:nat | r < 8}(
    dst: !BufN(nd),
    b: int(b),
    cols: &JpgColBlock,
    r: int(r)
):<!ntm,!wrt> void = let
    val i = 8 * r
    val v0 = cols.[i]
    val v1 = cols.[i + 1]
    val v2 = cols.[i + 2]
    val v3 = cols.[i + 3]
    val v4 = cols.[i + 4]
    val v5 = cols.[i + 5]
    val v6 = cols.[i + 6]
    val v7 = cols.[i + 7]
in
    idct_row_save(dst, b, idct_1d{IDCT_COL_MAX}(v0, v1, v2, v3, v4, v5, v6, v7, IDCT_ROW_BIAS))
end

(* Rows r..7 of the block: row r starts at db, the rows after it one stride
   apart, the last one ending inside dst. *)
fun idct_rows
    {nd:nat | nd <= SZ_MAX}
    {s:nat | s <= JPG_PLANE_SIDE_MAX}
    {r:nat | r <= 8}
    {d:nat | d + (7 - r) * s + 8 <= nd}
    .<8-r>.
(dst: !BufN(nd), db: int(d), out_stride: int(s), cols: &JpgColBlock, r: int(r)):<!ntm,!wrt> void =
    if r >= 8 then
        ()
    else let
        prval () = mul_nat_nat_nat(mul_make{7 - r,s}())
        val () = idct_row(dst, db, cols, r)
    in
        idct_rows(dst, db + out_stride, out_stride, cols, r + 1)
    end

(* The 64 dequantized coefficients of blk into the 8x8 samples at out_off,
   out_stride apart (their fit proven by the caller); cols holds the column
   pass. *)
fun stbi_idct_block{np:nat | np <= SZ_MAX}{o,s:nat | o + 7 * s + 8 <= np; s <= JPG_PLANE_SIDE_MAX}(
    dst: !BufN(np),
    out_off: int(o),
    out_stride: int(s),
    blk: &JpgDeqBlock,
    cols: &JpgColBlock
):<!ntm,!wrt> void = let
    val () = idct_cols(cols, blk, 0)
in
    idct_rows(dst, out_off, out_stride, cols, 0)
end

#endif
