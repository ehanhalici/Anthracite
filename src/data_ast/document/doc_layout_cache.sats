staload "foundation/doc_pixel.sats"
staload "data_ast/document/doc.sats"

fun doc_layout_version{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): [v:nat] int(v)
fun doc_layout_cache_match{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    version: int,
    key: int,
    mode: int
): bool
(* The cached pixel height and wrap width: plain int, as doc_layout_cache_store
   wrote them (0 before the first store). *)
fun doc_layout_cache_height{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): [h:nat] int(h)
fun doc_layout_cache_extent{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): DocPx
fun doc_layout_cache_store{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    version: int,
    key: int,
    height: int,
    mode: int,
    wrap: int
): void
(* The same with the height as a document coordinate. *)
fun doc_layout_cache_keep{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    version: int,
    key: int,
    height: DocPx,
    mode: int,
    wrap: int
): void
fun doc_layout_cached_wrap{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): [w:nat] int(w)

(* Visual rows of lines [first,last] changed without a document edit: the next
   doc_layout_mode with a matching key re-lays out from there instead of fully. *)
(* The run of text edits since the layout of version base (found=false when there is none, when
   it does not reach the current version, or when one of its edits changed the line count, the
   node count or the folded lines): every line outside [first, last] keeps its text, its nodes
   (with their indices) and its visibility. *)
typedef DocLayoutEdited = @{
    found = bool,
    base = int,
    first = int,
    last = int
}

fun doc_layout_edited{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): DocLayoutEdited
fun doc_layout_mark_rows{nD1,tD1:nat}(d: !DocOf(nD1, tD1), first: int, last: int): void
fun doc_layout_dirty_rows{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): @(int, int)
