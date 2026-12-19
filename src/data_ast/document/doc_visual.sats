staload "mem.sats"
staload "foundation/pixel.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/visual_rows.sats"

fun doc_visual_take{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!wrt> Option_vt(VisualRows)
fun doc_visual_put{nD1,tD1:nat}(d: !DocOf(nD1, tD1), rows: Option_vt(VisualRows)):<1> void
fun doc_visual_line_rows{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int):<1> [c:nat] int(c)
(* The visual rows of a line of most - 1 bytes: a row holds at least one byte and an empty line is
   one row, so a stored count above most is rejected visibly and read as no count (0). *)
fun doc_visual_line_rows_upto{nD1,tD1:nat}{m:nat}(
    d: !DocOf(nD1, tD1),
    line: int,
    most: int(m)
):<1> [c:nat | c <= m] int(c)
fun doc_visual_active{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> bool
(* The pixel width the rows were built for (0 when no rows exist). *)
fun doc_visual_width{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm> PxNat
fun doc_visual_index{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_visual_node_bottom{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    index: int
):<!ntm> @{found = bool, value = int}
(* Owned sparse media index; first word is the indexed document version. *)
fun doc_media_take{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> Buf
fun doc_media_put{nD1,tD1:nat}(d: !DocOf(nD1, tD1), index: Buf):<1> void
(* Read in place (no take/put): the index's word count, and word i as @{found=true,value=v}
   (found=false when i is not a word of the index). *)
fun doc_media_words{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<> [w:nat] int(w)
fun doc_media_word{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int):<!ntm> @{found = bool, value = int}
