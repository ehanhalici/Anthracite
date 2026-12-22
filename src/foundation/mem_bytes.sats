(* Memory accounting in bytes: what a cache charges for the data it keeps (a buffer's capacity, an
   array of n elements, a fixed allowance per object) and the totals it checks against its budget.
   A charge is a natural number in a 64-bit llint, at most MEM_BYTES_MAX = 2^62: a capacity is a
   size (at most SZ_MAX), and an array of a size of elements of a size of bytes each is below
   2^62. A sum stops at MEM_BYTES_MAX (no budget comes near it, so a stopped sum is over every
   budget as the true one is), and a total that gives back a charge stops at 0, so the arithmetic
   is proven by these bounds alone (the 64-bit operations of src/airlock.sats).

   The functions are templates: a unit that uses them staloads this file and
   `staload _ = "foundation/mem_bytes.dats"`. *)

staload "foundation/arith.sats"

stadef MEM_BYTES_MAX = 4611686018427387904

typedef MemBytes = [v:nat | v <= MEM_BYTES_MAX] llint(v)

(* A capacity (a size) in bytes. *)
fun{} mem_bytes_of_size{n:nat | n <= SZ_MAX}(n: int(n)):<> llint(n)

(* count elements of element bytes each. *)
fun{} mem_bytes_array{n:nat | n <= SZ_MAX}{e:int}(count: int(n), element: size_t(e)):<> MemBytes

(* a + b; a sum past MEM_BYTES_MAX is MEM_BYTES_MAX. *)
fun{} mem_bytes_add(a: MemBytes, b: MemBytes):<> MemBytes

(* a - b; a total smaller than the charge it gives back is 0. *)
fun{} mem_bytes_less(a: MemBytes, b: MemBytes):<> MemBytes
