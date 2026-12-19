staload "mem.sats"

(* Stable three-byte radix ordering of nonnegative Unicode scalar keys.
   The rows are count records of width words (1..4); key_column is the word of a record
   that holds the key. The type states that the table fits the rows owner (4 * count * width
   bytes), so every word access is proven in range. The result is false (the rows are then left
   unspecified but never read out of range) when a key is outside the round's byte range (a
   negative scalar). *)
fun unicode_rows_sort{n:nat}{c,w,k:nat | 1 <= w; w <= 4; k < w; 4 * (c * w) <= n}(
    rows: !BufN(n),
    count: int(c),
    width: int(w),
    key_column: int(k)
):<1> bool
(* Stable full-word ordering for nonnegative signed 32-bit serialization keys;
   the same table rules and result. *)
fun word_rows_sort{n:nat}{c,w,k:nat | 1 <= w; w <= 4; k < w; 4 * (c * w) <= n}(
    rows: !BufN(n),
    count: int(c),
    width: int(w),
    key_column: int(k)
):<1> bool
