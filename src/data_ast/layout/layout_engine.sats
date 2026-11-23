staload "data_ast/document/doc.sats"

fun doc_math_block_height(line_height: int): int
fun doc_layout{nD1,tD1:nat}(d: !DocOf(nD1, tD1), lh: int): int
fun doc_layout_mode{nD1,tD1:nat}(d: !DocOf(nD1, tD1), lh: int, is_read: int, colw: int): int
fun doc_wrap_cols(colw: int): int
