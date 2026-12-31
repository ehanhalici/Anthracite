staload "mem.sats"
staload "foundation/pixel.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/visual_rows.sats"

fun doc_visual_take{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!wrt> Option_vt(VisualRows)
fun doc_visual_put{nD1,tD1:nat}(d: !DocOf(nD1, tD1), rows: Option_vt(VisualRows)):<1> void
fun doc_visual_line_rows{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: DocLineCount):<1> [c:nat] int(c)
(* The visual rows of a line of most - 1 bytes: a row holds at least one byte and an empty line is
   one row, so a stored count above most is rejected visibly and read as no count (0). *)
fun doc_visual_line_rows_upto{nD1,tD1:nat}{m:nat}(
    d: !DocOf(nD1, tD1),
    line: DocLine,
    most: int(m)
):<1> [c:nat | c <= m] int(c)
fun doc_visual_active{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> bool
(* The pixel width the rows were built for (0 when no rows exist). *)
fun doc_visual_width{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm> PxNat
(* The view the rows were built for; the source when no rows exist. *)
fun doc_visual_projection{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm> VisualProjection
fun doc_visual_index{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_visual_node_bottom{nD1,tD1:nat}(d: !DocOf(nD1, tD1), index: Nat):<!ntm> WordRead

(* The document's media nodes (images, embeds, math blocks) in node order, indexed since the node
   table last changed or not. *)
datatype MediaState =
    | MediaUnbuilt
    | MediaReady

fun doc_media_state{n,t:nat}(d: !DocOf(n, t)):<!ntm> MediaState
(* Indexes the media nodes of the table as it is. *)
fun doc_media_build{n,t:nat}(d: !DocOf(n, t)):<1> void
(* Read in place: how many are indexed, and the node of number i (found=false when there is no
   number i). *)
fun doc_media_count{n,t:nat}(d: !DocOf(n, t)):<!ntm> [k:nat] int(k)
fun doc_media_node{n,t:nat}(d: !DocOf(n, t), i: Nat):<!ntm> NodeIxRead(n)
