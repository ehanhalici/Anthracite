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

(* A line's y and step, or a node's y and height. *)
typedef LayoutRecord = @{
    y = DocPx,
    extent = DocPx
}

(* The records a table can hold: 16 bytes each, together a size. A document can have more lines and
   nodes than that: its owner compares a record with this bound before it stores one. *)
stadef LAYOUT_RECORDS_MAX = 67108863

macdef LAYOUT_RECORDS_LIMIT = 67108863 (* the same bound as a value *)

(* What the cached layout was made for (no document has the version ~1), the height it gave, the lines
   it showed raw and those that changed since. *)
typedef LayoutHead = @{
    version = [v:int | v >= ~1] int(v),
    key = LayoutKey,
    read = Toggle,
    height = DocPx,
    wrap = WrapCols,
    raw = RawLines,
    dirty = DirtyLines,
    (* a record past the bound was refused since the last kept layout *)
    refused = Toggle
}

(* The head and room for c records: the lines first, then the nodes. *)
datavtype Layout =
    {c:nat | c <= LAYOUT_RECORDS_MAX}{l:addr} LAYOUT of (
        LayoutHead,
        arrayptr(LayoutRecord, l, c),
        int(c)
    )

fun layout_open():<1> Layout
fun layout_dispose(layout: Layout):<1> void
(* The bytes of the records. *)
fun layout_bytes(layout: !Layout):<> Sz
(* Record r: line r, or node r - (the lines). A record that was never stored reads 0. *)
fun layout_record_top(layout: !Layout, record: Nat):<!ntm> DocPx
fun layout_record_extent(layout: !Layout, record: Nat):<!ntm> DocPx
fun layout_cache_extent(layout: !Layout):<> DocPx
(* The table grows to hold the record. *)
fun layout_line_store{r:nat | r < LAYOUT_RECORDS_MAX}(
    layout: &Layout >> _,
    line: int(r),
    y: DocPx,
    step: DocPx
):<1> void
fun layout_record_store_top{r:nat | r < LAYOUT_RECORDS_MAX}(
    layout: &Layout >> _,
    record: int(r),
    y: DocPx
):<1> void
fun layout_record_store_extent{r:nat | r < LAYOUT_RECORDS_MAX}(
    layout: &Layout >> _,
    record: int(r),
    height: DocPx
):<1> void
(* A record past LAYOUT_RECORDS_MAX is not stored: true for the first one since the last kept layout,
   which its owner reports (a layout tries every line and node past the bound). *)
fun layout_refuse(layout: &Layout >> _):<!wrt> bool
(* read: the layout of the read view. *)
fun layout_cache_matches(layout: !Layout, version: DocCounter, key: LayoutKey, read: Toggle):<> bool
(* The dirty lines are cleared: this layout consumed them. *)
fun layout_cache_keep(
    layout: &Layout >> _,
    version: DocCounter,
    key: LayoutKey,
    height: DocPx,
    read: Toggle,
    wrap: WrapCols
):<!wrt> void
(* No version matches the cache until the next layout_cache_keep; the wrap columns stay. *)
fun layout_cache_drop(layout: &Layout >> _):<!wrt> void
fun layout_wrap(layout: !Layout):<> WrapCols
fun layout_raw_matches(layout: !Layout, raw: RawLines):<> bool
fun layout_raw_store(layout: &Layout >> _, raw: RawLines):<!wrt> void
(* The line laid out without its widgets, ~1 for none. *)
fun layout_edited_line(layout: !Layout):<> RawFirst
fun layout_dirty_lines(layout: !Layout):<> DirtyLines
(* The dirty lines grow to hold first .. last. *)
fun layout_mark_dirty{f,l:nat | f <= l; l < DOC_LINE_MAX}(
    layout: &Layout >> _,
    first: int(f),
    last: int(l)
):<!wrt> void
