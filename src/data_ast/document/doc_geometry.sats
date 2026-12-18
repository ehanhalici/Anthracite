staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/visual_rows.sats"
staload "foundation/mem_bytes.sats"

(* The snapshot is an owner whose capacity c holds the aux words of k nodes. *)
datavtype DocGeometry =
    {c,k:nat | 4 * k <= c} DocGeometry of (Buf, Option_vt(VisualRows), BufN(c), int(k), DocCounter)

(* Transfer view state, never AST/source ownership. Layout owns Y/height;
   the node snapshot holds per-view aux fields. Text/AST/anchors stay canonical. *)
fun doc_geometry_take{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): DocGeometry
(* true when the geometry was restored; a document whose node count differs from the
   snapshot keeps its own geometry and the transferred one is released (false). *)
fun doc_geometry_put{nD1,tD1:nat}(d: !DocOf(nD1, tD1), geometry: DocGeometry): bool
fun doc_geometry_dispose(geometry: DocGeometry): void
fun doc_geometry_key(geometry: !DocGeometry): Option_vt(VisualKey)
fun doc_geometry_bytes(geometry: !DocGeometry): MemBytes
fun doc_set_view_range{nD1,tD1:nat}(d: !DocOf(nD1, tD1), start: int, finish: int): void
fun doc_view_range{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): @{start = int, finish = int}
fun doc_parse_generation{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): [g:nat] int(g)
