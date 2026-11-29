staload "mem.sats"

fun mark_matrix_fixture(): Buf
fun mark_matrix_test_matches(): [ne:nat] int(ne)
fun mark_matrix_test_errors(): [ne:nat] int(ne)
fun mark_matrix_test_stress(): [r:nat | r <= 1] int(r)
fun mark_matrix_test_fonts(latin: string, arabic: string): [ne:nat] int(ne)
