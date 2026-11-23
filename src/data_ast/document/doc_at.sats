staload "mem.sats"
staload "data_ast/document/doc.sats"

(* Proven companions of the by-int node fold accessors and of doc_set: the node
   i < n comes from the type, so no run-time check remains. *)
fun doc_node_fold_end_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): int
fun doc_node_fold_body_start_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): int

(* Write field f < 16 (NF_ constants) of node i < n; NF_HEIGHT and NF_Y go to the layout
   table, every other field to the node table. *)
fun doc_set_at{n,t:nat}{i:nat | i < n}{f:nat | f < 16}(d: !DocOf(n, t), i: int(i), f: int(f), v: int): void
