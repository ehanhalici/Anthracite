staload "mem.sats"
staload "data_ast/document/doc.sats"

typedef AnchorTarget = @{
    found = bool,
    start = int,
    finish = int,
    marker = int
}

(* Empty anchor selects the whole file. ^id selects an exact block ID;
   otherwise an exact heading title and its section are selected. *)
fun doc_resolve_anchor{nD1,tD1:nat}(d: !DocOf(nD1, tD1), anchor: !Buf):<1> AnchorTarget
(* Index storage belongs to Doc and is invalidated when AST nodes are cleared. *)
fun doc_anchor_index_take{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> Buf
fun doc_anchor_index_put{nD1,tD1:nat}(d: !DocOf(nD1, tD1), index: Buf):<1> void
