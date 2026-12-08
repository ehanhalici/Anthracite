#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "search/ix_store.sats"

macdef BLOOM_HASH_FIRST_MULTIPLIER = 31
macdef BLOOM_HASH_SECOND_PREFIX_MULTIPLIER = 17
macdef BLOOM_HASH_SECOND_SUFFIX_MULTIPLIER = 37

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
fun file_put{c,n:nat | 32 * n + 32 <= c; c <= SZ_MAX}(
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

(* A byte length is a size, so the count is a natural number below SZ_MAX / 32. *)
implement ix_sym_count(ixs) = buf_len(ixs) / IX_SYM_BYTES

implement ix_sym_add(ixs, fid, kind, st, en, line, toff, tlen, aux) = let
    val () = ix_push32(ixs, fid)
    val () = ix_push32(ixs, kind)
    val () = ix_push32(ixs, st)
    val () = ix_push32(ixs, en)
    val () = ix_push32(ixs, line)
    val () = ix_push32(ixs, toff)
    val () = ix_push32(ixs, tlen)
in
    ix_push32(ixs, aux)
end

(* The two filter bits of a trigram: polynomial hashes of its three bytes, below
   BLOOM_BITS_PER_FILE. Bytes are below 256, so each sum is a natural number far below the int
   range and its remainder needs no sign repair. *)
fun hash1_trigram(b0: TrigramByte, b1: TrigramByte, b2: TrigramByte): natLt(2048) =
    ((b0 * BLOOM_HASH_FIRST_MULTIPLIER + b1) * BLOOM_HASH_FIRST_MULTIPLIER
        + b2) % BLOOM_BITS_PER_FILE

fun hash2_trigram(b0: TrigramByte, b1: TrigramByte, b2: TrigramByte): natLt(2048) =
    ((b0 * BLOOM_HASH_SECOND_PREFIX_MULTIPLIER + b1) * BLOOM_HASH_SECOND_SUFFIX_MULTIPLIER
        + b2) % BLOOM_BITS_PER_FILE

(* The mask of bit number bit within its byte: 1 shifted by bit mod 8. *)
fun byte_bit_mask{b:nat}(bit: int(b)): uint = g0uint_lsl(g0int2uint_int_uint(1), bit % BYTE_BITS)

(* The filter of file f is the 256 bytes at 256 * f; bit b < 2048 lives in its byte b / 8.
   The filter holds them when f < len / 256 (256 * f + 256 <= len): that one comparison
   against the filter's length proves every byte of the file's filter. A file the filter holds
   no (logical) bytes for is a visible miss, not a stray access. *)
fun bloom_put_bit{c,f:nat | 256 * f + 256 <= c; c <= SZ_MAX}{b:nat | b < 2048}(
    ixb: !BufN(c),
    f: int(f),
    b: int(b)
): void = let
    val off = 256 * f + b / BYTE_BITS
    val cur = bufn_get(ixb, off)
    val nxt = g0uint2int_uint_int(g0uint_lor(g0int2uint_int_uint(cur), byte_bit_mask(b)))
in
    bufn_set(ixb, off, nxt)
end

fun bloom_has_bit{c,f:nat | 256 * f + 256 <= c; c <= SZ_MAX}{b:nat | b < 2048}(
    ixb: !BufN(c),
    f: int(f),
    b: int(b)
): bool = let
    val cur = bufn_get(ixb, 256 * f + b / BYTE_BITS)
in
    g0uint_land(g0int2uint_int_uint(cur), byte_bit_mask(b)) != g0int2uint_int_uint(0)
end

(* true when both bits were stored; false when the filter has no bytes for the file. *)
fun bloom_set_two{c,f:nat | c <= SZ_MAX}(
    ixb: !BufN(c),
    f: int(f),
    h1: natLt(2048),
    h2: natLt(2048)
): bool =
    if f < bufn_len(ixb) / BLOOM_BYTES_PER_FILE then (
        bloom_put_bit(ixb, f, h1);
        bloom_put_bit(ixb, f, h2);
        true
    ) else
        false

(* true when both bits are set, or when the filter has no bytes for the file. *)
fun bloom_test_two{c,f:nat | c <= SZ_MAX}(
    ixb: !BufN(c),
    f: int(f),
    h1: natLt(2048),
    h2: natLt(2048)
): bool =
    if f < bufn_len(ixb) / BLOOM_BYTES_PER_FILE then
        bloom_has_bit(ixb, f, h1) andalso bloom_has_bit(ixb, f, h2)
    else
        true

implement ix_bloom_set_bytes(ixb, fid, b0, b1, b2) = let
    val h1 = hash1_trigram(b0, b1, b2)
    val h2 = hash2_trigram(b0, b1, b2)
    val () = buf_index_var(ixb)
    val stored = bloom_set_two(ixb, fid, h1, h2)
    val () = buf_unindex_var(ixb)
in
    stored
end

implement ix_bloom_test_bytes(ixb, fid, b0, b1, b2) = let
    val h1 = hash1_trigram(b0, b1, b2)
    val h2 = hash2_trigram(b0, b1, b2)
    val () = buf_index_var(ixb)
    val may = bloom_test_two(ixb, fid, h1, h2)
    val () = buf_unindex_var(ixb)
in
    may
end

(* The gate of the plain-int faces: a component of a trigram read as a byte, or the typed
   sentinel ~1 when it is none (outside 0..255). *)
fn trigram_byte(x: int): [r:int | ~1 <= r; r < 256] int(r) = let
    val [v:int] v = airlock_int(x)
in
    if v >= 0 then (if v < 256 then v else ~1) else ~1
end

implement ix_bloom_set_trigram(ixb, fid, b0, b1, b2) = let
    val c0 = trigram_byte(b0)
    val c1 = trigram_byte(b1)
    val c2 = trigram_byte(b2)
in
    if fid >= 0 then (
        if c0 >= 0 then (
            if c1 >= 0 then (
                if c2 >= 0 then
                    ix_bloom_set_bytes(ixb, fid, c0, c1, c2)
                else
                    false
            ) else
                false
        ) else
            false
    ) else
        false
end

implement ix_bloom_test_trigram(ixb, fid, b0, b1, b2) = let
    val c0 = trigram_byte(b0)
    val c1 = trigram_byte(b1)
    val c2 = trigram_byte(b2)
in
    if fid >= 0 then (
        if c0 >= 0 then (
            if c1 >= 0 then (
                if c2 >= 0 then
                    ix_bloom_test_bytes(ixb, fid, c0, c1, c2)
                else
                    true
            ) else
                true
        ) else
            true
    ) else
        true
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

(* The filter grows with zero bytes to 256 bytes per file (at most SZ_MAX by the bound on nfiles). *)
implement ix_bloom_ensure(ixb, nfiles) = let
    val target = BLOOM_BYTES_PER_FILE * nfiles
    val missing = target - buf_len(ixb)
in
    if missing > 0 then
        zero_pad_left(missing, ixb)
    else
        ()
end
