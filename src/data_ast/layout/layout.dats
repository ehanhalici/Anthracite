#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
#include "foundation/doc_pixel_ops.hats"

staload "mem.sats"
staload "flag.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "data_ast/layout/layout.sats"
staload "data_ast/document/doc.sats"

macdef LH_VER = 0
macdef LH_KEY = 1
(* The cached document height is a DocPx: its low word here, its high word at LH_HEIGHT_HIGH. *)
macdef LH_HEIGHT = 2
macdef LH_MODE = 3
macdef LH_WRAP = 4
macdef LH_RAW0 = 5
macdef LH_RAW1 = 6
(* Word 7 is unused: it held the line count. *)
(* Inclusive line range whose visual row count changed since the last layout. *)
macdef LH_DIRTY0 = 8
macdef LH_DIRTY1 = 9
macdef LH_HEIGHT_HIGH = 10
macdef LH_DATA = 11
macdef LAYOUT_HEADER_BYTES = 44

(* A record is two document coordinates (foundation/doc_pixel.sats), each kept in two words
   (docpx_split): a line's y and step, a node's y and height. The y is at the record's first word,
   the extent two words after it. *)
macdef LAYOUT_RECORD_WORDS = 4
macdef LAYOUT_FIELD_EXTENT = 2
macdef LAYOUT_INITIAL_CAPACITY_BYTES = 256
(* The wrap columns before the first layout: the default text column (100 characters). *)
macdef LAYOUT_DEFAULT_WRAP_COLUMNS = 100

(* A record of four words at index i (lines first, then nodes) starts at word
   w = 11 + 4 * (lines + index); its last byte is 4 * w + 16, which stays within a Buf (SZ_MAX =
   2^30 - 1 bytes) while w <= LAYOUT_WORD_LIMIT = 268435451, that is lines + index <
   LAYOUT_RECORDS_BOUND = 67108861. A document can have more lines than that, so the record index
   is tested against it once and every word offset below is proven. A record past it names no byte
   the table can hold: a store rejects it visibly (it used to end the process in bufn_reserve), a
   read finds nothing there. *)
macdef LAYOUT_RECORDS_BOUND = 67108861

stadef LAYOUT_RECORDS_STATIC = 67108861
stadef LAYOUT_WORD_LIMIT = 268435451

(* The layout owner is a plain Buf shared through Doc; every accessor opens a
   BufN view of it for its own scope (lay_open / buf_unindex_var). lay_open
   states capacity >= LAYOUT_HEADER_BYTES as a static index (layout_open
   allocates more and no accessor shrinks it; bufn_reserve is a no-op while that
   holds), so the header words are proven. Record words are written after
   bufn_reserve of exactly the words written, and read after the same reserve: growth
   zeroes what it adds, so a record that was never stored (a node or line added since
   the last layout) is a record of zeros until the next layout stores it. *)
fn lay_open(layout: &Buf >> BufN(c)):<1> #[c:nat | c >= 44] void = let
    val () = buf_index_var(layout)
in
    bufn_reserve(layout, LAYOUT_HEADER_BYTES)
end

(* The first word of record r: line r, or node r - lines. *)
fn record_word{r:nat | r < LAYOUT_RECORDS_STATIC}(
    r: int(r)
):<> [w:nat | w <= LAYOUT_WORD_LIMIT] int(w) = LH_DATA + LAYOUT_RECORD_WORDS * r

(* A stored coordinate or extent is a pixel count and every store writes the words docpx_split
   made, so a word outside their range never reaches a read; the read still logs and reports an
   unset record rather than mapping it silently. *)
fn reject_stored(reason: string, what: string, v: llint):<1> void =
    println!("event=layout_record status=rejected reason=", reason, " field=", what, " value=", v)

(* The DocPx in the two words docpx_split wrote, at words h and l: the high word is at most 2^30,
   and 2^30 only with a low word of 0. *)
fn stored_docpx{c,h,l:nat | 4 * h + 4 <= c; 4 * l + 4 <= c}(
    what: string,
    b: !BufN(c),
    high_at: int(h),
    low_at: int(l)
):<1> DocPx = let
    val high = bufn_get32(b, high_at)
    val low = bufn_get32(b, low_at)

    fn unset(reason: string, v: llint):<1> DocPx = let
        val () = reject_stored(reason, what, v)
    in
        llint_of_int(0)
    end
in
    if high < 0 then
        unset("negative_stored", llint_of_int(high))
    else if low < 0 then
        unset("negative_stored", llint_of_int(low))
    else if low >= DOC_PX_WORD_VALUE then
        unset("beyond_stored", llint_of_int(low))
    else if high < DOC_PX_WORD_VALUE then
        docpx_join(high, low)
    else if high = DOC_PX_WORD_VALUE then (
        if low = 0 then
            docpx_join(high, low)
        else
            unset("beyond_stored", llint_of_int(low))
    ) else
        unset("beyond_stored", llint_of_int(high))
end

(* The coordinate in words u and u + 1 of a record. *)
fn rec_get{c:nat}{u:nat | u <= LAYOUT_WORD_LIMIT + 2}(
    what: string,
    b: &BufN(c) >> BufN(c2),
    u: int(u)
):<1> #[c2:nat | c2 >= c] DocPx = let
    val () = bufn_reserve(b, 4 * u + 8)
in
    stored_docpx(what, b, u, u + 1)
end

fn rec_put{c:nat}{u:nat | u <= LAYOUT_WORD_LIMIT + 2}(
    b: &BufN(c) >> BufN(c2),
    u: int(u),
    v: DocPx
):<1> #[c2:nat | c2 >= c] void = let
    val () = bufn_reserve(b, 4 * u + 8)
    val @(high, low) = docpx_split(v)
    val () = bufn_set32(b, u, high)
in
    bufn_set32(b, u + 1, low)
end

(* A record index past the bound of the table. *)
fn reject_beyond(what: string):<1> void =
    println!("event=layout_put status=rejected reason=beyond_buffer field=", what)

fn header_init{c:nat | c >= 44}(b: !BufN(c)):<1> void = let
    val () = bufn_set32(b, LH_VER, ~1)
    val () = bufn_set32(b, LH_KEY, 0)
    val () = bufn_set32(b, LH_HEIGHT, 0)
    val () = bufn_set32(b, LH_MODE, ~1)
    val () = bufn_set32(b, LH_WRAP, LAYOUT_DEFAULT_WRAP_COLUMNS)
    val () = bufn_set32(b, LH_RAW0, ~1)
    val () = bufn_set32(b, LH_RAW1, ~2)
    val () = bufn_set32(b, LH_DIRTY0, ~1)
    val () = bufn_set32(b, LH_DIRTY1, ~2)
in
    bufn_set32(b, LH_HEIGHT_HIGH, 0)
end

implement layout_open() = let
    var layout = buf_make(LAYOUT_INITIAL_CAPACITY_BYTES)
    val () = lay_open(layout)
    val () = header_init(layout)
    val () = buf_unindex_var(layout)
in
    layout
end

implement layout_dispose(layout) = buf_free(layout)

(* Bytes up to the end of record r. *)
fn record_need{r:nat | r <= DOC_LINE_MAX + DOC_NODE_MAX}(r: int(r)):<> [n:nat] int(n) =
    if r < LAYOUT_RECORDS_BOUND then
        WORD32_BYTES * (LH_DATA + LAYOUT_RECORD_WORDS + LAYOUT_RECORD_WORDS * r)
    else
        0

implement layout_line_need(index) = record_need(index)

implement layout_node_need(index, line_count) = record_need(line_count + index)

implement layout_line_store(layout, index, y, step) =
    if index < LAYOUT_RECORDS_BOUND then let
        val w = record_word(index)
        val () = lay_open(layout)
        val () = rec_put(layout, w, y)
        val () = rec_put(layout, w + LAYOUT_FIELD_EXTENT, step)
    in
        buf_unindex_var(layout)
    end else
        reject_beyond("line_index")

(* The coordinate `field` words into record r; 0 past the bound of the table. *)
fn record_get{r:nat | r <= DOC_LINE_MAX + DOC_NODE_MAX}{f:nat | f <= 2}(
    what: string,
    layout: &Buf >> _,
    r: int(r),
    field: int(f)
):<1> DocPx =
    if r < LAYOUT_RECORDS_BOUND then let
        val () = lay_open(layout)
        val v = rec_get(what, layout, record_word(r) + field)
        val () = buf_unindex_var(layout)
    in
        v
    end else
        llint_of_int(0)

implement layout_line_top(layout, index) = record_get("line_y", layout, index, 0)

implement layout_line_extent(layout, index) =
    record_get("line_step", layout, index, LAYOUT_FIELD_EXTENT)

(* A node added since the last layout has no record yet: height and y are 0
   until the next layout stores them (explicit, not an out-of-bounds read). *)
implement layout_node_top(layout, index, line_count) =
    record_get("node_y", layout, line_count + index, 0)

implement layout_node_extent(layout, index, line_count) =
    record_get("node_height", layout, line_count + index, LAYOUT_FIELD_EXTENT)

fn node_put{r:nat | r <= DOC_LINE_MAX + DOC_NODE_MAX}{f:nat | f <= 2}(
    layout: &Buf >> _,
    r: int(r),
    field: int(f),
    v: DocPx
):<1> void =
    if r < LAYOUT_RECORDS_BOUND then let
        val () = lay_open(layout)
        val () = rec_put(layout, record_word(r) + field, v)
    in
        buf_unindex_var(layout)
    end else
        reject_beyond("node_record")

implement layout_node_store_extent(layout, index, height, line_count) =
    node_put(layout, line_count + index, LAYOUT_FIELD_EXTENT, height)

implement layout_node_store_top(layout, index, y, line_count) =
    node_put(layout, line_count + index, 0, y)

fn cache_equal{c:nat | c >= 44}(
    b: !BufN(c),
    version: DocCounter,
    key: LayoutKey,
    read: Toggle
):<1> bool =
    bufn_get32(b, LH_VER) = version
        andalso bufn_get32(b, LH_KEY) = key
        andalso bufn_get32(b, LH_MODE) = toggle_int(read)

implement layout_cache_matches(layout, version, key, read) = let
    val () = lay_open(layout)
    val hit = cache_equal(layout, version, key, read)
    val () = buf_unindex_var(layout)
in
    hit
end

implement layout_cache_extent(layout) = let
    val () = lay_open(layout)
    val v = stored_docpx("cache_height", layout, LH_HEIGHT_HIGH, LH_HEIGHT)
    val () = buf_unindex_var(layout)
in
    v
end

implement layout_cache_keep(layout, version, key, height, read, wrap) = let
    val () = lay_open(layout)
    val () = bufn_set32(layout, LH_DIRTY0, ~1)
    val () = bufn_set32(layout, LH_DIRTY1, ~2)
    val () = bufn_set32(layout, LH_VER, version)
    val () = bufn_set32(layout, LH_KEY, key)
    val @(high, low) = docpx_split(height)
    val () = bufn_set32(layout, LH_HEIGHT, low)
    val () = bufn_set32(layout, LH_HEIGHT_HIGH, high)
    val () = bufn_set32(layout, LH_MODE, toggle_int(read))
    val () = bufn_set32(layout, LH_WRAP, wrap)
in
    buf_unindex_var(layout)
end

(* Every version is a count: none equals the ~1 stored here. *)
implement layout_cache_drop(layout) = let
    val () = lay_open(layout)
    val () = bufn_set32(layout, LH_DIRTY0, ~1)
    val () = bufn_set32(layout, LH_DIRTY1, ~2)
    val () = bufn_set32(layout, LH_VER, ~1)
in
    buf_unindex_var(layout)
end

(* Only wrap columns are stored; another word is logged and reads as the default. *)
implement layout_wrap(layout) = let
    val () = lay_open(layout)
    val v = bufn_get32(layout, LH_WRAP)
    val () = buf_unindex_var(layout)

    fn unset(reason: string):<1> WrapCols = let
        val () = reject_stored(reason, "cache_wrap", llint_of_int(v))
    in
        LAYOUT_DEFAULT_WRAP_COLUMNS
    end
in
    if v < 25 then
        unset("negative_stored")
    else if v > 120 then
        unset("beyond_stored")
    else
        v
end

fn raw_equal{c:nat | c >= 44}(b: !BufN(c), first: RawFirst, last: RawLast):<1> bool =
    bufn_get32(b, LH_RAW0) = first andalso bufn_get32(b, LH_RAW1) = last

implement layout_raw_matches(layout, first, last) = let
    val () = lay_open(layout)
    val hit = raw_equal(layout, first, last)
    val () = buf_unindex_var(layout)
in
    hit
end

implement layout_raw_store(layout, first, last) = let
    val () = lay_open(layout)
    val () = bufn_set32(layout, LH_RAW0, first)
    val () = bufn_set32(layout, LH_RAW1, last)
in
    buf_unindex_var(layout)
end

(* The one gate of the dirty words: layout_mark_dirty stores only a range of lines, so another word
   never reaches here; it is logged and reads as no line. *)
fn dirty_get{c:nat | c >= 44}(b: !BufN(c)):<1> DirtyLines = let
    val first = bufn_get32(b, LH_DIRTY0)
    val last = bufn_get32(b, LH_DIRTY1)

    fn reject(field: string, v: llint):<1> DirtyLines = let
        val () = println!(
            "event=layout_dirty status=rejected reason=below_empty field=",
            field,
            " value=",
            v
        )
    in
        @(~1, ~2)
    end
in
    if first < 0 then (
        if first = ~1 then
            @(~1, ~2)
        else
            reject("first", llint_of_int(first))
    ) else if last < first then
        reject("last", llint_of_int(last))
    else if last < DOC_LINE_LIMIT then
        @(first, last)
    else
        reject("last", llint_of_int(last))
end

implement layout_dirty_lines(layout) = let
    val () = lay_open(layout)
    val lines = dirty_get(layout)
    val () = buf_unindex_var(layout)
in
    lines
end

implement layout_mark_dirty(layout, first, last) = let
    val () = lay_open(layout)
    val @(old_first, old_last) = dirty_get(layout)
    val none = old_first < 0
    val () = bufn_set32(layout, LH_DIRTY0, (if none then first else min(old_first, first)): Nat)
    val () = bufn_set32(layout, LH_DIRTY1, (if none then last else max(old_last, last)): Nat)
in
    buf_unindex_var(layout)
end
