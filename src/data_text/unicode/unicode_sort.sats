staload "mem.sats"

(* Stable three-byte radix ordering of nonnegative Unicode scalar keys.
   The rows are count records of width words; key_column is the word of a record
   that holds the key. The rows owner is indexed by its capacity, so every word
   access is proven in range. The result is false (the rows are then left
   unspecified but never read out of range) when the arguments are not a
   consistent table: width < 1, key_column outside [0, width), a negative count,
   the table not fitting the capacity, or a negative key. *)
fun unicode_rows_sort{n:nat}(rows: !BufN(n), count: int, width: int, key_column: int): bool
(* Stable full-word ordering for nonnegative signed 32-bit serialization keys;
   the same consistency rules and result. *)
fun word_rows_sort{n:nat}(rows: !BufN(n), count: int, width: int, key_column: int): bool
