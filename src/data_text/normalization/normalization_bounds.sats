(* Allocation cap of an expanded text, in scalars: a sum above it is ~1 (rejected). *)
macdef NORMALIZATION_EXPANDED_LIMIT = 268435456

stadef NORMALIZATION_EXPANDED_BOUND = 268435456

typedef NormCount = [r:int | r >= ~1; r <= NORMALIZATION_EXPANDED_BOUND] int(r)

(* The sum of two counts: ~1 when either is negative or the sum passes the cap. *)
fun normalization_count_sum_of{a,b:int}(a: int(a), b: int(b)):<> NormCount
(* The same for counts handed in as plain ints (lifted once by the module's gate). *)
fun normalization_count_sum(a: int, b: int): NormCount

(* i + 1 below a dynamic bound f > i, written so that it is proven without an upper bound on f's
   static index (f - ((f - i) - 1)): a walk over [i, f) of a text whose length has no static
   bound steps with it. *)
fun normalization_next_index{i,f:nat | i < f}(i: int(i), f: int(f)):<> int(i + 1)
