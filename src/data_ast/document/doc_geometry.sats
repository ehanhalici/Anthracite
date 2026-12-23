staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/layout.sats"
staload "data_ast/layout/visual_rows.sats"
staload "foundation/mem_bytes.sats"

(* The snapshot holds the aux of each of k nodes. *)
datavtype DocGeometry =
    {k:nat | k <= DOC_NODE_MAX}{l:addr} DocGeometry of (
        Layout,
        Option_vt(VisualRows),
        arrayptr(NodeAux, l, k),
        int(k),
        DocCounter
    )

(* Transfer view state, never AST/source ownership. Layout owns Y/height;
   the node snapshot holds per-view aux fields. Text/AST/anchors stay canonical. *)
fun doc_geometry_take{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> DocGeometry
(* true when the geometry was restored; a document whose node count differs from the
   snapshot keeps its own geometry and the transferred one is released (false). *)
fun doc_geometry_put{nD1,tD1:nat}(d: !DocOf(nD1, tD1), geometry: DocGeometry):<1> bool
fun doc_geometry_dispose(geometry: DocGeometry):<1> void
fun doc_geometry_key(geometry: !DocGeometry):<> Option_vt(VisualKey)
fun doc_geometry_bytes(geometry: !DocGeometry):<1> MemBytes
fun doc_set_view_range{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    start: DocPos,
    finish: DocPos
):<!ntm,!wrt> void
fun doc_view_range{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm> @{start = DocPos, finish = DocPos}
fun doc_parse_generation{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> [g:nat] int(g)
