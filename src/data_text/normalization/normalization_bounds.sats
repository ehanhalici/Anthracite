(* Allocation cap of an expanded text, in scalars: a sum above it is ~1 (rejected). *)
macdef NORMALIZATION_EXPANDED_LIMIT = 268435456

fun normalization_count_sum(a: int, b: int): [r:int | r >= ~1; r <= 268435456] int(r)
