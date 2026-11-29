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
fun doc_layout_cache_store{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    version: int,
    key: int,
    height: int,
    mode: int,
    wrap: int
): void
fun doc_layout_cached_wrap{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): [w:nat] int(w)
(* Visual rows of lines [first,last] changed without a document edit: the next
   doc_layout_mode with a matching key re-lays out from there instead of fully. *)
fun doc_layout_mark_rows{nD1,tD1:nat}(d: !DocOf(nD1, tD1), first: int, last: int): void
fun doc_layout_dirty_rows{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): @(int, int)
