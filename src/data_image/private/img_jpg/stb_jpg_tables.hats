#ifndef ANTHRACITE_STB_JPG_TABLES_HATS
#define ANTHRACITE_STB_JPG_TABLES_HATS

(* The place in its 8x8 block, row by row, of entry k of the zigzag order; a k past the
   block (a run of a corrupt stream walks there) is its last place. *)
fun dezigzag(k: JpgByte):<1> [z:nat | z < 64] int(z) =
    case+ k of
    | 0 => 0
    | 1 => 1
    | 2 => 8
    | 3 => 16
    | 4 => 9
    | 5 => 2
    | 6 => 3
    | 7 => 10
    | 8 => 17
    | 9 => 24
    | 10 => 32
    | 11 => 25
    | 12 => 18
    | 13 => 11
    | 14 => 4
    | 15 => 5
    | 16 => 12
    | 17 => 19
    | 18 => 26
    | 19 => 33
    | 20 => 40
    | 21 => 48
    | 22 => 41
    | 23 => 34
    | 24 => 27
    | 25 => 20
    | 26 => 13
    | 27 => 6
    | 28 => 7
    | 29 => 14
    | 30 => 21
    | 31 => 28
    | 32 => 35
    | 33 => 42
    | 34 => 49
    | 35 => 56
    | 36 => 57
    | 37 => 50
    | 38 => 43
    | 39 => 36
    | 40 => 29
    | 41 => 22
    | 42 => 15
    | 43 => 23
    | 44 => 30
    | 45 => 37
    | 46 => 44
    | 47 => 51
    | 48 => 58
    | 49 => 59
    | 50 => 52
    | 51 => 45
    | 52 => 38
    | 53 => 31
    | 54 => 39
    | 55 => 46
    | 56 => 53
    | 57 => 60
    | 58 => 61
    | 59 => 54
    | 60 => 47
    | 61 => 55
    | 62 => 62
    | 63 => 63
    | _ => if ilt(k, 0) then 0 else 63

(* The quantization tables: four tables of 64 entries (table t at 64 * t),
   each entry one or two bytes of a DQT segment; a table no DQT defined reads
   as zeros. *)
typedef JpgQuantTab = @[JpgWord16][256]

fun quant_tab_init(dqt: &JpgQuantTab? >> JpgQuantTab):<!ntm,!wrt> void =
    array_initize_elt<JpgWord16>(dqt, i2sz(256), 0)

fn dequant_get{i:nat | i < 64}(dqt: &JpgQuantTab, tbl: JpgSel, idx: int(i)):<> JpgWord16 =
    dqt.[64 * tbl + idx]

fun dequant_set{i:nat | i < 64}(
    dqt: &JpgQuantTab,
    tbl: JpgSel,
    idx: int(i),
    v: JpgWord16
):<!ntm,!wrt> void = dqt.[64 * tbl + idx] := v

(* True when |c| <= JPG_COEF_MAX: the value can be a 16-bit JPEG coefficient
   (tied to the value). *)
stadef JPG_COEF_BOUND = 32767

fn coef_fits{c:int}(c: int(c)):<> bool(~JPG_COEF_BOUND <= c && c <= JPG_COEF_BOUND) =
    if c <= JPG_COEF_MAX then
        c >= ~JPG_COEF_MAX
    else
        false

(* The product c * dq of a coefficient and its quantizer when |c * dq| <= JPG_DEQ_MAX = 2048
   (the product itself is the proof it fits: fits is false and v is 0 otherwise). Decided
   without forming the product for a large c (c * dq can exceed int for c up to 2^31 and dq
   up to 65535): dq > 0 puts the bound at |c| <= q with q = 2048 / dq, and q * dq <= 2048
   (the division fact) is what lets the product be formed typed. dq < 0 is rejected,
   dq = 0 gives product 0. *)
typedef DeqScaled = [b:bool][p:int | ~b || (~2048 <= p && p <= 2048)] @{
    fits = bool(b),
    v = int(p)
}

fn deq_scale{c,dq:int}(c: int(c), dq: int(dq)):<> DeqScaled =
    if dq <= 0 then
        @{fits = (dq = 0), v = 0}
    else let
        val lim = arith_ndiv(2048, dq)
        prval [q:int,r:int] pdm = divmod_istot{2048,dq}()
        prval () = divmod_mul_elim(pdm)
        prval pq = divmod_elim(pdm)
        prval pm = mul_make{q,dq}()
        prval () = mul_isfun(pm, pq)
    in
        if c > lim then
            @{fits = false, v = 0}
        else if c >= ~lim then let
            val (pf | p) = arith_mul_bounded{q,dq}(c, dq)
        in
            @{fits = true, v = p}
        end else
            @{fits = false, v = 0}
    end

(* A coefficient block is 64 words at word db; the caller proves
   4*db + 256 <= nd once per block, then the loop counters are proven. *)
fun zero_block_loop{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}{i:nat | i <= 64} .<64-i>. (
    data: !BufN(nd),
    db: int(db),
    i: int(i)
):<!wrt> void =
    if i >= 64 then
        ()
    else let
        val () = bufn_set32(data, db + i, 0)
    in
        zero_block_loop(data, db, i + 1)
    end

fun zero_block{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    data: !BufN(nd),
    db: int(db)
):<!ntm,!wrt> void = zero_block_loop(data, db, 0)

(* A dequantized coefficient, the input of the IDCT (JPG_DEQ_MAX), and the 64
   of one block in natural order. *)
typedef JpgDeq = [v:int | ~2048 <= v; v <= 2048] int(v)

typedef JpgDeqBlock = @[JpgDeq][64]

fun deq_block_zero(blk: &JpgDeqBlock? >> JpgDeqBlock):<!ntm,!wrt> void =
    array_initize_elt<JpgDeq>(blk, i2sz(64), 0)

fun dequantize_loop{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}{i:nat | i <= 64} .<64-i>. (
    data: !BufN(nd),
    db: int(db),
    dqt: &JpgQuantTab,
    tb: JpgSel,
    blk: &JpgDeqBlock,
    i: int(i)
):<!ntm,!wrt> bool =
    if i >= 64 then
        true
    else let
        val s = deq_scale(bufn_get32(data, db + i), dequant_get(dqt, tb, i))
    in
        if s.fits then let
            val () = blk.[i] := s.v
        in
            dequantize_loop(data, db, dqt, tb, blk, i + 1)
        end else
            false
    end

(* The 64 words of the block at word db of data (its fit is checked once by
   the caller) dequantized into blk; false when a dequantized value leaves
   JPG_DEQ_MAX, which rejects the image. *)
fun dequantize_bn{nd,db:nat | 4 * db + 256 <= nd; nd <= SZ_MAX}(
    data: !BufN(nd),
    db: int(db),
    dqt: &JpgQuantTab,
    tbl: JpgSel,
    blk: &JpgDeqBlock
):<!ntm,!wrt> bool = dequantize_loop(data, db, dqt, tbl, blk, 0)

#endif
