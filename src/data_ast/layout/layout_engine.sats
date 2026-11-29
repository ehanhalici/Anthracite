staload "data_ast/document/doc.sats"
staload "foundation/instant.sats"

(* line_height + padding; a negative line height is rejected visibly and the padding alone is returned. *)
fun doc_math_block_height(line_height: int): [h:int | h >= 12] int(h)
(* Heights are pixel extents: a negative sum is rejected visibly and read as 0. *)
fun doc_layout{nD1,tD1:nat}(d: !DocOf(nD1, tD1), lh: int): [h:nat] int(h)
fun doc_layout_mode{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lh: int,
    is_read: int,
    colw: int
): [h:nat] int(h)
(* doc_layout_mode, timed as the doc_layout phase on the time source the shell handed down. *)
fun doc_layout_clocked{nD1,tD1:nat}(
    clock: Clock,
    d: !DocOf(nD1, tD1),
    lh: int,
    is_read: int,
    colw: int
): [h:nat] int(h)
(* Wrap columns, kept between 25 and 120 for any column width. *)
fun doc_wrap_cols(colw: int): [w:int | 25 <= w; w <= 120] int(w)
