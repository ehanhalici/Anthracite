staload "data_ast/document/doc.sats"
fun doc_math_block_height(line_height: int): int

fun doc_layout_ast_prepare{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line_height: int): void
fun doc_layout_line_hidden{nD1,tD1:nat}(d: !DocOf(nD1, tD1), start: int, stop: int, node_count: int): int
fun doc_layout_widget_height{nD1,tD1:nat}(d: !DocOf(nD1, tD1), start: int, stop: int, node_count: int): int
fun doc_layout_heading_padding{nD1,tD1:nat}(d: !DocOf(nD1, tD1), start: int, stop: int, node_count: int, line_height: int): int
fun doc_layout_store_line{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int, y: int, step: int): void
fun doc_layout_store_node_y{nD1,tD1:nat}(d: !DocOf(nD1, tD1), node: int, y: int): void
(* The height of node i < n (a proven index). *)
fun doc_layout_store_node_height{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), height: int): void
fun doc_layout_version{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int
fun doc_layout_cache_match{nD1,tD1:nat}(d: !DocOf(nD1, tD1), version: int, key: int, mode: int): bool
fun doc_layout_cache_height{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int
fun doc_layout_cache_store{nD1,tD1:nat}(d: !DocOf(nD1, tD1), version: int, key: int, height: int, mode: int, wrap: int): void
fun doc_layout_cached_wrap{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int
(* Visual rows of lines [first,last] changed without a document edit: the next
   doc_layout_mode with a matching key re-lays out from there instead of fully. *)
fun doc_layout_mark_rows{nD1,tD1:nat}(d: !DocOf(nD1, tD1), first: int, last: int): void
fun doc_layout_dirty_rows{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): @(int, int)
