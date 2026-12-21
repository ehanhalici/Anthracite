staload "mem.sats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"

(* found => the target's span and marker, positions of the text; not found => all three are 0. *)
typedef AnchorTarget = [b:bool][s,f,m:nat |
    s <= DOC_TEXT_MAX;
    f <= DOC_TEXT_MAX;
    m <= DOC_TEXT_MAX;
    b || (s == 0 && f == 0 && m == 0)
] @{
    found = bool(b),
    start = int(s),
    finish = int(f),
    marker = int(m)
}

(* The span and marker an entry stores (a found target). *)
typedef AnchorSpan = @{
    start = DocPos,
    finish = DocPos,
    marker = DocPos
}

(* What an entry names: a marked block or a heading. *)
macdef ANCHOR_BLOCK = 0
macdef ANCHOR_HEADING = 1

typedef AnchorKind = [k:nat | k <= 1] int(k)

(* A target under its label, the text bytes [s, f). *)
typedef AnchorEntry = [s,f:nat | s <= f; f <= DOC_TEXT_MAX] @{
    kind = AnchorKind,
    labelStart = int(s),
    labelFinish = int(f),
    target = AnchorSpan
}

(* n entries in room for c. *)
datavtype AnchorsOf(int) =
    | {n,c:nat | n <= c; c <= SZ_MAX}{l:addr} AnchorsOf(n) of (
          arrayptr(AnchorEntry, l, c),
          int(c),
          int(n)
      )

(* The index of a document's anchors, built at the first look-up after a parse. *)
datavtype AnchorIndex =
    | AnchorsUnbuilt
    | {n:nat} AnchorsBuilt of (AnchorsOf(n))

fun anchor_index_free(index: AnchorIndex):<1> void

(* Empty anchor selects the whole file. ^id selects an exact block ID;
   otherwise an exact heading title and its section are selected. *)
fun doc_resolve_anchor{nD1,tD1:nat}(d: !DocOf(nD1, tD1), anchor: !Buf):<1> AnchorTarget
(* Index storage belongs to Doc and is invalidated when AST nodes are cleared. *)
fun doc_anchor_index_take{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> AnchorIndex
fun doc_anchor_index_put{nD1,tD1:nat}(d: !DocOf(nD1, tD1), index: AnchorIndex):<1> void
