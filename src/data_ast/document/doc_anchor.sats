staload "mem.sats"
staload "data_ast/document/doc.sats"

(* found => the target's span and marker; not found => all three are 0. *)
typedef AnchorTarget = [b:bool][s,f,m:int | b || (s == 0 && f == 0 && m == 0)] @{
    found = bool(b),
    start = int(s),
    finish = int(f),
    marker = int(m)
}

(* Empty anchor selects the whole file. ^id selects an exact block ID;
   otherwise an exact heading title and its section are selected. *)
fun doc_resolve_anchor{nD1,tD1:nat}(d: !DocOf(nD1, tD1), anchor: !Buf):<1> AnchorTarget
(* Index storage belongs to Doc and is invalidated when AST nodes are cleared. *)
fun doc_anchor_index_take{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> Buf
fun doc_anchor_index_put{nD1,tD1:nat}(d: !DocOf(nD1, tD1), index: Buf):<1> void
