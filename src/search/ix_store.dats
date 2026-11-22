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
macdef BYTE_BIT_INDEX_MASK = BYTE_BITS - 1

fun iand(a: int, n: int): int = anth_iand(a, n)

#include "search/private/ix_words/ix_push32.hats"

implement ix_file_count(ixf) = idiv(buf_len(ixf), IX_FILE_BYTES)
(* File and symbol records share one stride; the tables are borrowed as plain
   Buf values here, so a record word stays one checked access. *)
fun record_get(table: !Buf, record: int, field: int): int = buf_get32(table, iadd(imul(record, IX_FILE_STRIDE), field))
fun record_set(table: !Buf, record: int, field: int, v: int): void = buf_set32(table, iadd(imul(record, IX_FILE_STRIDE), field), v)
implement ix_file_get(ixf, fid, field) = record_get(ixf, fid, field)
implement ix_file_set(ixf, fid, field, v) = record_set(ixf, fid, field, v)

implement ix_file_add(ixf, poff, plen, sz, mt, st, dver, sfirst, scnt) = let
  val fid = ix_file_count(ixf)
  val () = ix_push32(ixf, poff)
  val () = ix_push32(ixf, plen)
  val () = ix_push32(ixf, sz)
  val () = ix_push32(ixf, mt)
  val () = ix_push32(ixf, st)
  val () = ix_push32(ixf, dver)
  val () = ix_push32(ixf, sfirst)
  val () = ix_push32(ixf, scnt)
in
  fid
end

implement ix_sym_count(ixs) = idiv(buf_len(ixs), IX_SYM_BYTES)
implement ix_sym_get(ixs, sid, field) = record_get(ixs, sid, field)
implement ix_sym_set(ixs, sid, field, v) = record_set(ixs, sid, field, v)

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
  val h = iadd(imul(iadd(imul(b0, BLOOM_HASH_FIRST_MULTIPLIER), b1), BLOOM_HASH_FIRST_MULTIPLIER), b2)
  val m = imod(h, BLOOM_BITS_PER_FILE)
in
  if ilt(m, 0) then iadd(m, BLOOM_BITS_PER_FILE) else m
end

fun hash2_trigram(b0: int, b1: int, b2: int): int = let
  val h = iadd(imul(iadd(imul(b0, BLOOM_HASH_SECOND_PREFIX_MULTIPLIER), b1), BLOOM_HASH_SECOND_SUFFIX_MULTIPLIER), b2)
  val m = imod(h, BLOOM_BITS_PER_FILE)
in
  if ilt(m, 0) then iadd(m, BLOOM_BITS_PER_FILE) else m
end

fun byte_bit_mask(bit: int): int =
  g0uint2int_uint_int(g0uint_lsl(g0int2uint_int_uint(1), airlock_nat(iand(bit, BYTE_BIT_INDEX_MASK))))

fun bloom_set_bit(ixb: !Buf, fid: int, bit_idx: int): void = let
  val byte_off = iadd(imul(fid, BLOOM_BYTES_PER_FILE), idiv(bit_idx, BYTE_BITS))
  val bit_val = byte_bit_mask(iand(bit_idx, BYTE_BIT_INDEX_MASK))
  val cur = buf_get(ixb, byte_off)
  val nxt = g0uint2int_uint_int(g0uint_lor(g0int2uint_int_uint(cur), g0int2uint_int_uint(bit_val)))
in
  buf_set(ixb, byte_off, nxt)
end

fun bloom_test_bit(ixb: !Buf, fid: int, bit_idx: int): bool = let
  val byte_off = iadd(imul(fid, BLOOM_BYTES_PER_FILE), idiv(bit_idx, BYTE_BITS))
  val bit_val = byte_bit_mask(iand(bit_idx, BYTE_BIT_INDEX_MASK))
  val cur = buf_get(ixb, byte_off)
in
  iand(cur, bit_val) != 0
end

implement ix_bloom_set_trigram(ixb, fid, b0, b1, b2) = let
  val h1 = hash1_trigram(b0, b1, b2)
  val h2 = hash2_trigram(b0, b1, b2)
  val () = bloom_set_bit(ixb, fid, h1)
  val () = bloom_set_bit(ixb, fid, h2)
in
end

implement ix_bloom_test_trigram(ixb, fid, b0, b1, b2) = let
  val h1 = hash1_trigram(b0, b1, b2)
  val h2 = hash2_trigram(b0, b1, b2)
in
  bloom_test_bit(ixb, fid, h1) andalso bloom_test_bit(ixb, fid, h2)
end

(* left = target - cur bytes remain; each step appends one. *)
fun zero_pad_left {k:nat} .<k>. (left: int(k), b: &Buf >> _): void =
  if left = 0 then ()
  else let
    val () = buf_push(b, 0)
  in
    zero_pad_left(left - 1, b)
  end

implement ix_bloom_ensure(ixb, nfiles) = let
  val target = imul(nfiles, BLOOM_BYTES_PER_FILE)
  val cur = buf_len(ixb)
in
  if ilt(cur, target) then
    zero_pad_left(airlock_nat(isub(target, cur)), ixb)
  else ()
end
