staload "mem.sats"
staload "flag.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "data_ast/document/doc.sats"

(* What a layout was made for besides the text: the line height plus 1000 times the wrap columns. *)
typedef LayoutKey = [k:nat | k <= PX_SUM_MAX + 120000] int(k)

(* The lines whose visual row count changed since the last layout: first .. last, or none. *)
typedef DirtyLines =
    [f,l:int | (f == ~1 && l == ~2) || (0 <= f && f <= l && l < DOC_LINE_MAX)] @(int(f), int(l))

fun layout_open():<1> Buf
fun layout_dispose(layout: Buf):<1> void
(* Bytes the record of a line, or of a node behind the records of line_count lines, needs; 0 for a
   record past the bytes a Buf can hold (its store rejects it visibly). *)
fun layout_line_need(index: DocLine):<> [n:nat] int(n)
fun layout_node_need(index: NodeIx(DOC_NODE_MAX), line_count: DocLineCount):<> [n:nat] int(n)
(* The stored coordinates as document coordinates (foundation/doc_pixel.sats): a y, a line's step or
   a node's height, the cached document height. A record that was never stored reads 0. *)
fun layout_line_top(layout: &Buf >> _, index: DocLine):<1> DocPx
fun layout_line_extent(layout: &Buf >> _, index: DocLine):<1> DocPx
fun layout_node_top(
    layout: &Buf >> _,
    index: NodeIx(DOC_NODE_MAX),
    line_count: DocLineCount
):<1> DocPx
fun layout_node_extent(
    layout: &Buf >> _,
    index: NodeIx(DOC_NODE_MAX),
    line_count: DocLineCount
):<1> DocPx
fun layout_cache_extent(layout: &Buf >> _):<1> DocPx
(* A record past the bytes a Buf can hold is rejected visibly (log line, nothing stored). *)
fun layout_line_store(layout: &Buf >> _, index: DocLine, y: DocPx, step: DocPx):<1> void
fun layout_node_store_top(
    layout: &Buf >> _,
    index: NodeIx(DOC_NODE_MAX),
    y: DocPx,
    line_count: DocLineCount
):<1> void
fun layout_node_store_extent(
    layout: &Buf >> _,
    index: NodeIx(DOC_NODE_MAX),
    height: DocPx,
    line_count: DocLineCount
):<1> void
(* read: the layout of the read view. *)
fun layout_cache_matches(
    layout: &Buf >> _,
    version: DocCounter,
    key: LayoutKey,
    read: Toggle
):<1> bool
(* The dirty lines are cleared: this layout consumed them. *)
fun layout_cache_keep(
    layout: &Buf >> _,
    version: DocCounter,
    key: LayoutKey,
    height: DocPx,
    read: Toggle,
    wrap: WrapCols
):<1> void
(* No version matches the cache until the next layout_cache_keep; the wrap columns stay. *)
fun layout_cache_drop(layout: &Buf >> _):<1> void
fun layout_wrap(layout: &Buf >> _):<1> WrapCols
fun layout_raw_matches(layout: &Buf >> _, first: RawFirst, last: RawLast):<1> bool
fun layout_raw_store(layout: &Buf >> _, first: RawFirst, last: RawLast):<1> void
fun layout_dirty_lines(layout: &Buf >> _):<1> DirtyLines
(* The dirty lines grow to hold first .. last. *)
fun layout_mark_dirty{f,l:nat | f <= l; l < DOC_LINE_MAX}(
    layout: &Buf >> _,
    first: int(f),
    last: int(l)
):<1> void
