staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"

fun layout_open():<1> Buf
fun layout_dispose(layout: Buf):<1> void
(* Bytes the record needs; 0 for a negative index (layout_line_put rejects it visibly). *)
fun layout_line_need(index: int):<1> [n:nat] int(n)
(* A negative index, line count, y or step is rejected visibly (log line, nothing stored). *)
fun layout_line_put(layout: &Buf >> _, index: int, y: int, step: int, line_count: int):<1> void
fun layout_line_y(layout: &Buf >> _, index: int, line_count: int):<1> [y:nat] int(y)
fun layout_line_step(layout: &Buf >> _, index: int, line_count: int):<1> [s:nat] int(s)
fun layout_node_need(index: int, line_count: int):<> [n:nat] int(n)
fun layout_node_put_height(layout: &Buf >> _, index: int, height: int, line_count: int):<1> void
fun layout_node_height(layout: &Buf >> _, index: int, line_count: int):<1> [h:nat] int(h)
fun layout_node_put_y(layout: &Buf >> _, index: int, y: int, line_count: int):<1> void
fun layout_node_y(layout: &Buf >> _, index: int, line_count: int):<1> [y:nat] int(y)
fun layout_cache_matches(layout: &Buf >> _, version: int, key: int, mode: int):<1> bool
fun layout_cache_height(layout: &Buf >> _):<1> [h:nat] int(h)
(* The stored coordinates as document coordinates (foundation/doc_pixel.sats): a y, a line's step or
   a node's height, the cached document height. A record outside the table reads 0. *)
fun layout_line_top(layout: &Buf >> _, index: int, line_count: int):<1> DocPx
fun layout_line_extent(layout: &Buf >> _, index: int, line_count: int):<1> DocPx
fun layout_node_top(layout: &Buf >> _, index: int, line_count: int):<1> DocPx
fun layout_node_extent(layout: &Buf >> _, index: int, line_count: int):<1> DocPx
fun layout_cache_extent(layout: &Buf >> _):<1> DocPx
(* A document coordinate from the two words docpx_split wrote (a saved copy of a record): words
   that docpx_split cannot have written are rejected visibly as a stored record is, and read 0. *)
fun layout_docpx_of_words(what: string, high: I32, low: I32):<1> DocPx
(* The puts of document coordinates: an index or line count outside the table (or a negative wrap
   width) is rejected visibly as by the int puts; the values are natural by their type. *)
fun layout_line_store(
    layout: &Buf >> _,
    index: int,
    y: DocPx,
    step: DocPx,
    line_count: int
):<1> void
fun layout_node_store_top(layout: &Buf >> _, index: int, y: DocPx, line_count: int):<1> void
fun layout_node_store_extent(layout: &Buf >> _, index: int, height: DocPx, line_count: int):<1> void
fun layout_cache_keep(
    layout: &Buf >> _,
    version: int,
    key: int,
    height: DocPx,
    mode: int,
    wrap: int
):<1> void
fun layout_cache_store(
    layout: &Buf >> _,
    version: int,
    key: int,
    height: int,
    mode: int,
    wrap: int
):<1> void
fun layout_wrap(layout: &Buf >> _):<1> [w:nat] int(w)
fun layout_raw_matches(layout: &Buf >> _, raw0: int, raw1: int):<1> bool
fun layout_raw_store(layout: &Buf >> _, raw0: int, raw1: int):<1> void
(* Dirty line range: first ~1 and last ~2 when empty, else 0 <= first <= last; layout_cache_store clears it.
   layout_mark_dirty rejects (visibly) a first below 0 or a last below first. *)
fn layout_dirty_first(layout: &Buf >> _):<1> [r:int | r >= ~1] int(r)
fn layout_dirty_last(layout: &Buf >> _):<1> [r:int | r >= ~2] int(r)
fun layout_mark_dirty(layout: &Buf >> _, first: int, last: int):<1> void
