#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "search/ix_store.sats"

macdef BLOOM_HASH_FIRST_MULTIPLIER = 31
macdef BLOOM_HASH_SECOND_PREFIX_MULTIPLIER = 17
macdef BLOOM_HASH_SECOND_SUFFIX_MULTIPLIER = 37

fun iand(a: int, n: int): int = anth_iand(a, n)

#include "search/private/ix_words/ix_push32.hats"

implement ix_files_make() = IxFiles(bufn_make(IX_FILE_BYTES), 0)

implement ix_files_free(files) = let
    val+ ~IxFiles(b, n) = files
in
    bufn_free(b)
end

implement ix_files_clear(files) = let
    val+ ~IxFiles(b, n) = files
    val () = bufn_set_len(b, 0)
in
    files := IxFiles(b, 0)
end

implement ix_file_count(ixf) = let
    val+ IxFiles(b, n) = ixf
in
    n
end

implement ix_file_total(ixf) = ix_file_count(ixf)

implement ix_file_ix(ixf, fid) = let
    val n = ix_file_count(ixf)
    val [i:int] i = airlock_int(fid)
in
    if i >= 0 then
        (if i < n then Some_vt(i) else None_vt())
    else
        None_vt()
end

(* Field f of record i: word 8*i + f, proven below the capacity by 32*n <= c. *)
implement ix_file_get(ixf, fid, field) = let
    val+ IxFiles(b, n) = ixf
in
    bufn_get32(b, 8 * fid + field)
end

implement ix_file_set(ixf, fid, field, v) = let
    val+ IxFiles(b, n) = ixf
in
    bufn_set32(b, 8 * fid + field, v)
end

(* The table grows through bufn_reserve, whose result capacity is a static
   index, so the eight stores of the new record are proven. *)
fun file_put{c,n:nat | 32 * n + 32 <= c}(
    b: !BufN(c),
    n: int(n),
    poff: int,
    plen: int,
    sz: int,
    mt: int,
    st: int,
    dver: int,
    sfirst: int,
    scnt: int
): void = let
    val () = bufn_set32(b, 8 * n, poff)
    val () = bufn_set32(b, 8 * n + 1, plen)
    val () = bufn_set32(b, 8 * n + 2, sz)
    val () = bufn_set32(b, 8 * n + 3, mt)
    val () = bufn_set32(b, 8 * n + 4, st)
    val () = bufn_set32(b, 8 * n + 5, dver)
    val () = bufn_set32(b, 8 * n + 6, sfirst)
in
    bufn_set32(b, 8 * n + 7, scnt)
end

implement ix_file_add(ixf, poff, plen, sz, mt, st, dver, sfirst, scnt) = let
    val+ ~IxFiles(b0, n) = ixf
    var b = b0
    val () = bufn_reserve(b, 32 * n + 32)
    val () = file_put(b, n, poff, plen, sz, mt, st, dver, sfirst, scnt)
    val () = bufn_set_len(b, 32 * n + 32)
    val () = ixf := IxFiles(b, n + 1)
in
    n
end

(* A byte length is never negative, so the count is never negative; the logged
   fallback answers "no symbols" if it ever were. *)
implement ix_sym_count(ixs) = let
    val n = airlock_int(idiv(buf_len(ixs), IX_SYM_BYTES))
in
    if n >= 0 then
        n
    else let
        val () = println!("event=ix_store status=rejected reason=negative_symbol_count value=", n)
    in
        0
    end
end

implement ix_sym_add(ixs, fid, kind, st, en, line, toff, tlen, aux) = let
    val sid = ix_sym_count(ixs)
    val () = ix_push32(ixs, fid)
    val () = ix_push32(ixs, kind)
    val () = ix_push32(ixs, st)
    val () = ix_push32(ixs, en)
    val () = ix_push32(ixs, line)
    val () = ix_push32(ixs, toff)
    val () = ix_push32(ixs, tlen)
    val () = ix_push32(ixs, aux)
in
    sid
end

fun hash1_trigram(b0: int, b1: int, b2: int): int = let
    val h =
        iadd(imul(iadd(imul(b0, BLOOM_HASH_FIRST_MULTIPLIER), b1), BLOOM_HASH_FIRST_MULTIPLIER), b2)
    val m = imod(h, BLOOM_BITS_PER_FILE)
in
    if ilt(m, 0) then
        iadd(m, BLOOM_BITS_PER_FILE)
    else
        m
end

fun hash2_trigram(b0: int, b1: int, b2: int): int = let
    val h = iadd(
        imul(
            iadd(imul(b0, BLOOM_HASH_SECOND_PREFIX_MULTIPLIER), b1),
            BLOOM_HASH_SECOND_SUFFIX_MULTIPLIER
        ),
        b2
    )
    val m = imod(h, BLOOM_BITS_PER_FILE)
in
    if ilt(m, 0) then
        iadd(m, BLOOM_BITS_PER_FILE)
    else
        m
end

(* The mask of bit number bit within its byte: 1 shifted by bit mod 8. *)
fun byte_bit_mask{b:nat}(bit: int(b)): int = let
    val (_ | shift) = nmod2_g1int_int1<intknd>(bit, BYTE_BITS)
in
    g0uint2int_uint_int(g0uint_lsl(g0int2uint_int_uint(1), shift))
end

(* The filter of file fid is the 256 bytes at 256*fid; bit b < 2048 lives in its
   byte b / 8. Plain branches against the capacity prove the byte, so a file the
   filter holds no (logical) bytes for is a visible miss (false), not a stray access. *)
fun bloom_set_bit_in{c:nat}(ixb: !BufN(c), fid: int, bit_idx: int): bool = let
    val [f:int] f = airlock_int(fid)
    val [b:int] b = airlock_int(bit_idx)
in
    if f >= 0 then (
        if b >= 0 then (
            if b < 2048 then (
                if 256 * f + 256 <= bufn_len(ixb) then let
                    val off = 256 * f + b / 8
                    val cur = bufn_get(ixb, off)
                    val bit_val = byte_bit_mask(b)
                    val nxt = g0uint2int_uint_int(g0uint_lor(
                        g0int2uint_int_uint(cur),
                        g0int2uint_int_uint(bit_val)
                    ))
                in
                    bufn_set(ixb, off, nxt);
                    true
                end else
                    false
            ) else
                false
        ) else
            false
    ) else
        false
end

(* true when the bit is set, or when the filter has no byte for the file. *)
fun bloom_test_bit_in{c:nat}(ixb: !BufN(c), fid: int, bit_idx: int): bool = let
    val [f:int] f = airlock_int(fid)
    val [b:int] b = airlock_int(bit_idx)
in
    if f >= 0 then (
        if b >= 0 then (
            if b < 2048 then (
                if 256 * f + 256 <= bufn_len(ixb) then let
                    val cur = bufn_get(ixb, 256 * f + b / 8)
                    val bit_val = byte_bit_mask(b)
                in
                    iand(cur, bit_val) != 0
                end else
                    true
            ) else
                true
        ) else
            true
    ) else
        true
end

fun bloom_test_two{c:nat}(ixb: !BufN(c), fid: int, h1: int, h2: int): bool =
    bloom_test_bit_in(ixb, fid, h1) andalso bloom_test_bit_in(ixb, fid, h2)

fun bloom_set_two{c:nat}(ixb: !BufN(c), fid: int, h1: int, h2: int): bool =
    if bloom_set_bit_in(ixb, fid, h1) then
        bloom_set_bit_in(ixb, fid, h2)
    else
        false

implement ix_bloom_set_trigram(ixb, fid, b0, b1, b2) = let
    val h1 = hash1_trigram(b0, b1, b2)
    val h2 = hash2_trigram(b0, b1, b2)
    val () = buf_index_var(ixb)
    val stored = bloom_set_two(ixb, fid, h1, h2)
    val () = buf_unindex_var(ixb)
in
    stored
end

implement ix_bloom_test_trigram(ixb, fid, b0, b1, b2) = let
    val h1 = hash1_trigram(b0, b1, b2)
    val h2 = hash2_trigram(b0, b1, b2)
    val () = buf_index_var(ixb)
    val may = bloom_test_two(ixb, fid, h1, h2)
    val () = buf_unindex_var(ixb)
in
    may
end

(* left = target - cur bytes remain; each step appends one. *)
fun zero_pad_left{k:nat} .<k>. (left: int(k), b: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = buf_push(b, 0)
    in
        zero_pad_left(left - 1, b)
    end

implement ix_bloom_ensure(ixb, nfiles) = let
    val target = imul(nfiles, BLOOM_BYTES_PER_FILE)
    val cur = buf_len(ixb)
    val missing = airlock_int(isub(target, cur))
in
    if missing > 0 then
        zero_pad_left(missing, ixb)
    else
        ()
end
