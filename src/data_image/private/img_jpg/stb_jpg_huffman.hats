#ifndef ANTHRACITE_STB_JPG_HUFFMAN_HATS
#define ANTHRACITE_STB_JPG_HUFFMAN_HATS

macdef HUFF_TBL_WORDS = 1316
macdef HUFF_OFF_FAST = 0
macdef HUFF_OFF_CODE = 512
macdef HUFF_OFF_VALUES = 768
macdef HUFF_OFF_SIZE = 1024
macdef HUFF_OFF_MAXCODE = 1281
macdef HUFF_OFF_DELTA = 1299
macdef HUFF_BUF_WORDS = 5264 (* 4 tables * 1316 *)
macdef FAST_AC_BUF_WORDS = 2048 (* 4 tables * 512 *)

(* The bit reader over an input of n bytes: the stream position never passes the
   end of the input. *)
typedef JpgBits(n:int) = @{
    code_buf = int,
    code_bits = int,
    marker = int,
    nomore = int,
    src_pos = [p:nat | p <= n] int(p)
}

(* Four tables of 1316 words in one owner. Every table-relative index the
   decoder forms is below 1316 (a Huffman table with more than 256 codes is
   rejected before any size is stored); the clamp makes that a typed fact. *)
fun huff_e(e: int): [k:nat | k < 1316] int(k) = let
    val k = airlock_int(e)
in
    if k >= 0 then
        (if k < 1316 then k else 1315)
    else
        0
end

fun huff_word_get(hb: !BufN(21056), t: int, e: int): int = let
    val t3 = mask3(t)
    val ee = huff_e(e)
in
    bufn_get32(hb, 1316 * t3 + ee)
end

fun huff_word_set(hb: !BufN(21056), t: int, e: int, v: int): void = let
    val t3 = mask3(t)
    val ee = huff_e(e)
in
    bufn_set32(hb, 1316 * t3 + ee, v)
end

fun huff_fast_get(hb: !BufN(21056), t: int, c: int): int = huff_word_get(hb, t, mask9(c))

fun huff_fast_set(hb: !BufN(21056), t: int, c: int, v: int): void =
    huff_word_set(hb, t, mask9(c), v)

fun huff_code_get(hb: !BufN(21056), t: int, k: int): int =
    huff_word_get(hb, t, iadd(HUFF_OFF_CODE, mask8(k)))

fun huff_code_set(hb: !BufN(21056), t: int, k: int, v: int): void =
    huff_word_set(hb, t, iadd(HUFF_OFF_CODE, mask8(k)), v)

fun huff_val_get(hb: !BufN(21056), t: int, k: int): int =
    huff_word_get(hb, t, iadd(HUFF_OFF_VALUES, mask8(k)))

fun huff_val_set(hb: !BufN(21056), t: int, k: int, v: int): void =
    huff_word_set(hb, t, iadd(HUFF_OFF_VALUES, mask8(k)), v)

fun huff_size_get(hb: !BufN(21056), t: int, k: int): int =
    huff_word_get(hb, t, iadd(HUFF_OFF_SIZE, k))

fun huff_size_set(hb: !BufN(21056), t: int, k: int, v: int): void =
    huff_word_set(hb, t, iadd(HUFF_OFF_SIZE, k), v)

fun huff_maxcode_get(hb: !BufN(21056), t: int, j: int): int =
    huff_word_get(hb, t, iadd(HUFF_OFF_MAXCODE, j))

fun huff_maxcode_set(hb: !BufN(21056), t: int, j: int, v: int): void =
    huff_word_set(hb, t, iadd(HUFF_OFF_MAXCODE, j), v)

fun huff_delta_get(hb: !BufN(21056), t: int, j: int): int =
    huff_word_get(hb, t, iadd(HUFF_OFF_DELTA, j))

fun huff_delta_set(hb: !BufN(21056), t: int, j: int, v: int): void =
    huff_word_set(hb, t, iadd(HUFF_OFF_DELTA, j), v)

(* Fast AC tables: 4 tables of 512 words, both indices masked. *)
fun fast_ac_get(fab: !BufN(8192), t: int, c: int): int = let
    val t3 = mask3(t)
    val c9 = mask9(c)
in
    bufn_get32(fab, 512 * t3 + c9)
end

fun fast_ac_set(fab: !BufN(8192), t: int, c: int, v: int): void = let
    val t3 = mask3(t)
    val c9 = mask9(c)
in
    bufn_set32(fab, 512 * t3 + c9, v)
end

fun bitstream_init{n,p:nat | p <= n}(p0: int(p)): JpgBits(n) =
    @{code_buf = 0, code_bits = 0, marker = JPG_MARK_NONE, nomore = 0, src_pos = p0}

typedef MarkerRead(lo:int,n:int) = @{
    pos = [p:nat | lo <= p; p <= n] int(p),
    mark = int
}

(* Scan forward over 0xFF fill bytes: the cursor strictly increases towards
   nsrc, so nsrc - pos is the measure. *)
fun skip_ff_bytes{c:nat}{n:jpg_len}{p:nat | p <= n} .<n-p>. (
    src: !BufN(c),
    nsrc: int(n),
    pos: int(p)
): MarkerRead(p, n) =
    if pos >= nsrc then
        @{pos = pos, mark = JPG_MARK_NONE}
    else let
        val c = src_byte(src, pos)
    in
        if c = 255 then
            skip_ff_bytes(src, nsrc, pos + 1)
        else
            @{pos = pos + 1, mark = c}
    end

fun grow_buffer_escaped{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
): void = let
    val res = skip_ff_bytes(src, nsrc, bst.src_pos)
    val () = bst.src_pos := res.pos
in
    if ine(res.mark, 0) then let
        val () = bst.marker := res.mark
        and () = bst.nomore := 1
    in
        ()
    end else let
        val () = bst.code_buf := ior(bst.code_buf, ishl(255, isub(24, bst.code_bits)))
        val () = bst.code_bits := iadd(bst.code_bits, 8)
    in
        ()
    end
end

fun grow_buffer_byte{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
): void = let
    val pos = bst.src_pos
in
    if bst.nomore <> 0 then
        ()
    else if pos >= nsrc then
        bst.nomore := 1
    else let
        val b0 = src_byte(src, pos)
        val () = bst.src_pos := pos + 1
    in
        if ine(b0, 255) then let
            val () = bst.code_buf := ior(bst.code_buf, ishl(b0, isub(24, bst.code_bits)))
            val () = bst.code_bits := iadd(bst.code_bits, 8)
        in
            ()
        end else
            grow_buffer_escaped(src, nsrc, bst)
    end
end

(* Each byte read adds 8 bits or ends the stream, so from 0..24 held bits at
   most four reads fill the window. *)
fun grow_buffer_loop{n:jpg_len}{c:nat}{k:nat} .<k>. (
    k: int(k),
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _
): void =
    if k <= 0 then
        ()
    else if bst.code_bits <= 24 andalso bst.nomore = 0 then let
        val () = grow_buffer_byte(src, nsrc, bst)
    in
        grow_buffer_loop(k - 1, src, nsrc, bst)
    end else
        ()

fun grow_buffer{n:jpg_len}{c:nat}(src: !BufN(c), nsrc: int(n), bst: &JpgBits(n) >> _): void =
    grow_buffer_loop(4, src, nsrc, bst)

fun extend_receive{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    nb: int
): int = let
    val () =
        if bst.code_bits < nb then
            grow_buffer(src, nsrc, bst)
        else
            ()
in
    if bst.code_bits < nb then
        0
    else let
        val sgn = iand(ishr(bst.code_buf, 31), 1)
        val k = iand(ishr(bst.code_buf, isub(32, nb)), bmask(nb))
        val () = bst.code_buf := ishl(bst.code_buf, nb)
        val () = bst.code_bits := isub(bst.code_bits, nb)
    in
        if ieq(sgn, 1) then k else iadd(k, jbias(nb))
    end
end

fun get_bits{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    bst: &JpgBits(n) >> _,
    nb: int
): int = let
    val () =
        if bst.code_bits < nb then
            grow_buffer(src, nsrc, bst)
        else
            ()
in
    if bst.code_bits < nb then
        0
    else let
        val k = iand(ishr(bst.code_buf, isub(32, nb)), bmask(nb))
        val () = bst.code_buf := ishl(bst.code_buf, nb)
        val () = bst.code_bits := isub(bst.code_bits, nb)
    in
        k
    end
end

fun get_bit{n:jpg_len}{c:nat}(src: !BufN(c), nsrc: int(n), bst: &JpgBits(n) >> _): int = let
    val () =
        if bst.code_bits < 1 then
            grow_buffer(src, nsrc, bst)
        else
            ()
in
    if bst.code_bits < 1 then
        0
    else let
        val k = iand(ishr(bst.code_buf, 31), 1)
        val () = bst.code_buf := ishl(bst.code_buf, 1)
        val () = bst.code_bits := isub(bst.code_bits, 1)
    in
        k
    end
end

(* Code lengths 10..16 (the fast table covers shorter ones); 17 means none. *)
fun huff_slow_step{k:nat | k <= 17} .<17-k>. (hb: !BufN(21056), t: int, temp: int, k: int(k)): int =
    if k >= 17 then
        17
    else if ilt(temp, huff_maxcode_get(hb, t, k)) then
        k
    else
        huff_slow_step(hb, t, temp, k + 1)

fun huff_decode_slow{n:nat}(hb: !BufN(21056), t: int, bst: &JpgBits(n) >> _): int = let
    val temp = iand(ishr(bst.code_buf, 16), 65535)
    val k = huff_slow_step(hb, t, temp, 10)
in
    if ieq(k, 17) orelse igt(k, bst.code_bits) then
        ~1
    else let
        val c = iadd(iand(ishr(bst.code_buf, isub(32, k)), bmask(k)), huff_delta_get(hb, t, k))
    in
        if ilt(c, 0) orelse ige(c, 256) then
            ~1
        else let
            val () = bst.code_bits := isub(bst.code_bits, k)
            val () = bst.code_buf := ishl(bst.code_buf, k)
        in
            huff_val_get(hb, t, c)
        end
    end
end

fun huff_decode{n:jpg_len}{c:nat}(
    src: !BufN(c),
    nsrc: int(n),
    hb: !BufN(21056),
    t: int,
    bst: &JpgBits(n) >> _
): int = let
    val () =
        if bst.code_bits < 16 then
            grow_buffer(src, nsrc, bst)
        else
            ()
    val c = iand(ishr(bst.code_buf, 23), 511)
    val k = huff_fast_get(hb, t, c)
in
    if ilt(k, 255) then let
        val s = huff_size_get(hb, t, k)
    in
        if igt(s, bst.code_bits) then
            ~1
        else let
            val () = bst.code_buf := ishl(bst.code_buf, s)
            val () = bst.code_bits := isub(bst.code_bits, s)
        in
            huff_val_get(hb, t, k)
        end
    end else
        huff_decode_slow{n}(hb, t, bst)
end

fun fill_size_loop{c,k:nat | k + c <= 4080} .<c>. (
    hb: !BufN(21056),
    t: int,
    sz: int,
    count: int(c),
    k: int(k)
): int(k + c) =
    if count <= 0 then
        k
    else let
        val () = huff_size_set(hb, t, k, sz)
    in
        fill_size_loop(hb, t, sz, count - 1, k + 1)
    end

(* The 16 code counts are bytes, so at most 16 * 255 sizes are listed. *)
fun build_huff_sizes{c:nat}{s,i,k:nat | i <= 16; s + 16 <= JPG_READ_MAX; k <= 255 * i} .<16-i>. (
    hb: !BufN(21056),
    t: int,
    src: !BufN(c),
    soff: int(s),
    i: int(i),
    k: int(k)
): [r:nat | r <= 4080] int(r) =
    if i >= 16 then let
        val () = huff_size_set(hb, t, k, 0)
    in
        k
    end else let
        val cnt = src_byte(src, soff + i)
        val k2 = fill_size_loop(hb, t, i + 1, cnt, k)
    in
        build_huff_sizes(hb, t, src, soff, i + 1, k2)
    end

typedef CodeState = @{
    code = int,
    k = int
}

(* The size list ends in a 0 terminator (at most 256 entries), so the walk
   stops by index 256. *)
fun build_codes_inner{k:nat | k <= 256} .<256-k>. (
    hb: !BufN(21056),
    t: int,
    j: int,
    code: int,
    k: int(k)
): CodeState =
    if k >= 256 then
        @{code = code, k = k}
    else if ieq(huff_size_get(hb, t, k), j) then let
        val () = huff_code_set(hb, t, k, code)
    in
        build_codes_inner(hb, t, j, iadd(code, 1), k + 1)
    end else
        @{code = code, k = k}

fun build_codes_from(hb: !BufN(21056), t: int, j: int, code: int, k: int): CodeState = let
    val kk = nat_of(k)
in
    if kk <= 256 then
        build_codes_inner(hb, t, j, code, kk)
    else
        @{code = code, k = k}
end

fun build_huff_codes_loop{j:nat | j <= 17} .<17-j>. (
    hb: !BufN(21056),
    t: int,
    j: int(j),
    code: int,
    k: int
): void =
    if j >= 17 then
        huff_maxcode_set(hb, t, 17, 2147483647)
    else let
        val () = huff_delta_set(hb, t, j, isub(k, code))
        val res = build_codes_from(hb, t, j, code, k)
        val () = huff_maxcode_set(hb, t, j, ishl(res.code, isub(16, j)))
    in
        build_huff_codes_loop(hb, t, j + 1, ishl(res.code, 1), res.k)
    end

fun build_huff_codes(hb: !BufN(21056), t: int): void = build_huff_codes_loop(hb, t, 1, 0, 0)

(* The count entries from base on get sym; they are distinct, so the order
   of the writes (from the last one down) does not matter. *)
fun fill_fast_entries{n:nat} .<n>. (
    hb: !BufN(21056),
    t: int,
    sym: int,
    base: int,
    count: int(n)
): void =
    if count <= 0 then
        ()
    else let
        val () = huff_fast_set(hb, t, iadd(base, count - 1), sym)
    in
        fill_fast_entries(hb, t, sym, base, count - 1)
    end

fun init_fast_table{i:nat | i <= 512} .<512-i>. (hb: !BufN(21056), t: int, i: int(i)): void =
    if i >= 512 then
        ()
    else let
        val () = huff_fast_set(hb, t, i, 255)
    in
        init_fast_table(hb, t, i + 1)
    end

fun build_fast_one(hb: !BufN(21056), t: int, i: int): void = let
    val s = huff_size_get(hb, t, i)
in
    if ile(s, 9) andalso igt(s, 0) then let
        val c = ishl(huff_code_get(hb, t, i), isub(9, s))
        val m = ishl(1, isub(9, s))
    in
        fill_fast_entries(hb, t, i, c, nat_of(m))
    end else
        ()
end

fun build_fast_huff{n,i:nat | i <= n; n <= 256} .<n-i>. (
    hb: !BufN(21056),
    t: int,
    nsymbols: int(n),
    i: int(i)
): void =
    if i >= nsymbols then
        ()
    else let
        val () = build_fast_one(hb, t, i)
    in
        build_fast_huff(hb, t, nsymbols, i + 1)
    end

(* A table holds at most 256 codes; more is a corrupt DHT and the table is
   refused (-1) before any size beyond the table is stored. *)
fun build_huffman_table{c:nat}{s:nat | s + 16 <= JPG_READ_MAX}(
    hb: !BufN(21056),
    t: int,
    src: !BufN(c),
    soff: int(s)
): [k:int | ~1 <= k; k <= 256] int(k) = let
    val nsymbols = build_huff_sizes(hb, t, src, soff, 0, 0)
in
    if nsymbols > JPG_HUFF_SYMBOLS then
        ~1
    else let
        val () = build_huff_codes(hb, t)
        val () = init_fast_table(hb, t, 0)
        val () = build_fast_huff(hb, t, nsymbols, 0)
    in
        nsymbols
    end
end

fun pack_fast_ac_entry(i: int, run: int, magbits: int, len: int): int = let
    val k0 = ishr(iand(ishl(i, len), 511), isub(9, magbits))
    val m = ishl(1, isub(magbits, 1))
    val k1 =
        if ilt(k0, m) then
            iadd(k0, iadd(ishl(~1, magbits), 1))
        else
            k0
in
    if ige(k1, ~128) andalso ile(k1, 127) then
        iadd(imul(k1, 256), iadd(imul(run, 16), iadd(len, magbits)))
    else
        0
end

fun fast_ac_one(fab: !BufN(8192), hb: !BufN(21056), t: int, i: int): void = let
    val fast = huff_fast_get(hb, t, i)
    val () = fast_ac_set(fab, t, i, 0)
in
    if ilt(fast, 255) then let
        val rs = huff_val_get(hb, t, fast)
        val run = iand(ishr(rs, 4), 15)
        val magbits = iand(rs, 15)
        val len = huff_size_get(hb, t, fast)
    in
        if igt(magbits, 0) andalso ile(iadd(len, magbits), 9) then let
            val p = pack_fast_ac_entry(i, run, magbits, len)
        in
            if ine(p, 0) then
                fast_ac_set(fab, t, i, p)
            else
                ()
        end else
            ()
    end else
        ()
end

fun build_fast_ac_loop{i:nat | i <= 512} .<512-i>. (
    fab: !BufN(8192),
    hb: !BufN(21056),
    t: int,
    i: int(i)
): void =
    if i >= 512 then
        ()
    else let
        val () = fast_ac_one(fab, hb, t, i)
    in
        build_fast_ac_loop(fab, hb, t, i + 1)
    end

fun build_fast_ac(fab: !BufN(8192), hb: !BufN(21056), t: int): void =
    build_fast_ac_loop(fab, hb, t, 0)

#endif
