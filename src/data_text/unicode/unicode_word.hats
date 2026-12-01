(* The reader of a 32-bit word of a loaded table, for units that include foundation/arith_strict.hats
   first. A word is composed from its four bytes in the order bufn_set32 writes and bufn_get32 reads
   them (little-endian, mem.dats): each byte is 0..255 in its type, so the word is an int whose range
   the type states (the two's-complement value of the bit pattern), read with no lift and no run-time
   check. Every table word of this module enters through here once. *)
#ifndef ANTHRACITE_UNICODE_WORD_HATS
#define ANTHRACITE_UNICODE_WORD_HATS

typedef TableWord = [w:int | ~2147483648 <= w; w <= 2147483647] int(w)

fn table_word{c,i:nat | c <= SZ_MAX; 4 * i + 4 <= c}(b: !BufN(c), i: int(i)): TableWord = let
    val o = 4 * i
    val b0 = bufn_get(b, o)
    val b1 = bufn_get(b, o + 1)
    val b2 = bufn_get(b, o + 2)
    val b3 = bufn_get(b, o + 3)
    val low = b0 + 256 * b1 + 65536 * b2
in
    if b3 < 128 then
        low + 16777216 * b3
    else
        low + 16777216 * (b3 - 256)
end

#endif
