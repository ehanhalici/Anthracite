staload "flag.sats"
staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/layout.sats"

fun doc_layout_version{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm> DocCounter
(* The line the cached layout gave its source's height alone, ~1 for none: the images, embeds and math
   that start on it have a height and no place. *)
fun doc_layout_edited_line{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> RawFirst
fun doc_layout_cache_match{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    version: DocCounter,
    key: LayoutKey,
    read: Toggle
):<1> bool
(* The cached pixel height, as doc_layout_cache_keep wrote it (0 before the first store). *)
fun doc_layout_cache_extent{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> DocPx
fun doc_layout_cache_keep{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    version: DocCounter,
    key: LayoutKey,
    height: DocPx,
    read: Toggle,
    wrap: WrapCols
):<1> void
(* The cached layout describes no version any more: the next layout is built whole. *)
fun doc_layout_cache_drop{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void

(* Visual rows of lines [first,last] changed without a document edit: the next
   doc_layout_mode with a matching key re-lays out from there instead of fully. *)
(* The run of text edits since the layout of version base (found=false when there is none, when
   it does not reach the current version, or when one of its edits changed the line count, the
   node count or the folded lines): every line outside [first, last] keeps its text, its nodes
   (with their indices) and its visibility. *)
typedef DocLayoutEdited = [b:bool][e:int | ~b || e >= 0; e <= SZ_MAX] @{
    found = bool(b),
    base = int(e),
    first = DocLine,
    last = DocLine
}

fun doc_layout_edited{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> DocLayoutEdited
fun doc_layout_mark_rows{nD1,tD1:nat}{f,l:nat | f <= l; l < DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    first: int(f),
    last: int(l)
):<1> void
fun doc_layout_dirty_rows{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> DirtyLines
