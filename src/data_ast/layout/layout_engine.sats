staload "data_ast/document/doc.sats"
staload "data_font/resources/font.sats"
staload "foundation/instant.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"

(* line_height + padding. *)
fun doc_math_block_height{l:nat | l <= PX_SUM_MAX}(line_height: int(l)):<> int(l + 12)
(* Heights are pixel extents: a negative sum is rejected visibly and read as 0. The layout counts
   its work (a full build, an update in place) on f, for the shell to publish
   (core_runtime/work_publish.sats). doc_layout, for the self tests, counts it nowhere. *)
fun doc_layout{nD1,tD1:nat}(d: !DocOf(nD1, tD1), lh: PxSumNat):<1> [h:nat] int(h)
fun doc_layout_mode{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    is_read: int,
    colw: int
):<1> [h:nat] int(h)
(* The same, timed as the doc_layout phase, with the height as a document coordinate. *)
fun doc_layout_clocked{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    is_read: int,
    colw: int
):<1> DocPx

(* Wrap columns, kept between 25 and 120 for any column width. *)
typedef WrapCols = [w:int | 25 <= w; w <= 120] int(w)

fun doc_wrap_cols(colw: int):<1> WrapCols
