staload "data_ast/document/doc.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"

fun doc_layout_ast_prepare{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line_height: PxSumNat): void
(* doc_layout_ast_prepare for the nodes that start on lines [first, last] only: after text edits
   that kept every other line (doc_layout_edited), the other nodes keep what it stored. *)
fun doc_layout_ast_prepare_lines{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    line_height: PxSumNat,
    first: int,
    last: int
): void
fun doc_layout_line_hidden{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    start: int,
    stop: int,
    node_count: int
): [h:nat | h <= 1] int(h)
fun doc_layout_store_line{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int, y: int, step: int): void
fun doc_layout_store_node_y{nD1,tD1:nat}(d: !DocOf(nD1, tD1), node: int, y: int): void
(* The same stores with document coordinates. *)
fun doc_layout_store_line_px{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    line: int,
    y: DocPx,
    step: DocPx
): void
fun doc_layout_store_node_top{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), y: DocPx): void
fun doc_layout_store_node_extent{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    height: DocPx
): void
(* The height of node i < n (a proven index). *)
fun doc_layout_store_node_height{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    height: int
): void
