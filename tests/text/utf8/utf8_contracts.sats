staload "mem.sats"

fun utf8_test_write(b: &Buf >> _, cp: int): [c:nat | c <= 4] int(c)
fun utf8_test_scalars(): [ne:nat] int(ne)
fun utf8_test_boundaries(): [ne:nat] int(ne)
fun utf8_test_storage(): [ne:nat] int(ne)
