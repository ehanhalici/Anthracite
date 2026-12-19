#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
#include "foundation/doc_pixel_ops.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"
staload "data_ast/layout/layout.sats"
#include "data_ast/layout/layout_gate.hats"

macdef LH_VER = 0
macdef LH_KEY = 1
(* The cached document height is a DocPx: its low word here, its high word at LH_HEIGHT_HIGH. *)
macdef LH_HEIGHT = 2
macdef LH_MODE = 3
macdef LH_WRAP = 4
macdef LH_RAW0 = 5
macdef LH_RAW1 = 6
macdef LH_LINES = 7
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
   LAYOUT_RECORDS_BOUND = 67108861. The caller's line count and index are parsed once against it
   (index_below) and every word offset below is proven. An index past it names no byte the
   table can hold: a put rejects it visibly (it used to end the process in bufn_reserve), a
   read finds nothing there. *)
macdef LAYOUT_RECORDS_BOUND = 67108861
macdef LAYOUT_INT_MAX = 2147483647

stadef LAYOUT_RECORDS_STATIC = 67108861
stadef LAYOUT_WORD_LIMIT = 268435451
stadef LAYOUT_INT_MAX_S = 2147483647

(* The layout owner is a plain Buf shared through Doc; every accessor opens a
   BufN view of it for its own scope (lay_open / buf_unindex_var). lay_open
   states capacity >= LAYOUT_HEADER_BYTES as a static index (layout_open
   allocates more and no accessor shrinks it; bufn_reserve is a no-op while that
   holds), so the header words are proven. Record words are written after
   bufn_reserve of exactly the words written; a record read is explicit: a
   record that was never stored (a node or line added since the last layout)
   reads 0 until the next layout stores it. *)
fn lay_open(layout: &Buf >> BufN(c)):<1> #[c:nat | c >= 44] void = let
    val () = buf_index_var(layout)
in
    bufn_reserve(layout, LAYOUT_HEADER_BYTES)
end

fn hdr_get{c:nat | c >= 44}{f:nat | f < 11}(b: !BufN(c), f: int(f)):<> I32 = bufn_get32(b, f)

fn hdr_set{c:nat | c >= 44}{f:nat | f < 11}(b: !BufN(c), f: int(f), v: int):<!wrt> void =
    bufn_set32(b, f, v)

(* The first word of line record i, and of node record i of a table of l lines. *)
fn line_word{i:nat | i < LAYOUT_RECORDS_STATIC}(
    i: int(i)
):<!wrt> [w:nat | w <= LAYOUT_WORD_LIMIT] int(w) = LH_DATA + LAYOUT_RECORD_WORDS * i

fn node_word{l,i:nat | l + i < LAYOUT_RECORDS_STATIC}(
    l: int(l),
    i: int(i)
):<> [w:nat | w <= LAYOUT_WORD_LIMIT] int(w) =
    LH_DATA + LAYOUT_RECORD_WORDS * l + LAYOUT_RECORD_WORDS * i

(* A stored coordinate or extent is a pixel count: every put rejects a negative value visibly
   and stores the words docpx_split made, so a word outside their range never reaches a read; the
   read still logs and reports an unset record rather than mapping it silently. *)
fn reject_stored(reason: string, what: string, v: llint):<1> void =
    println!("event=layout_record status=rejected reason=", reason, " field=", what, " value=", v)

fn stored_nat(what: string, v: I32):<1> [n:nat] int(n) =
    if v >= 0 then
        v
    else let
        val () = reject_stored("negative_stored", what, llint_of_int(v))
    in
        0
    end

(* The DocPx in the two words docpx_split wrote: the high word is at most 2^30, and 2^30 only
   with a low word of 0. *)
fn stored_docpx(what: string, high: I32, low: I32):<1> DocPx =
    if high < 0 then let
        val () = reject_stored("negative_stored", what, llint_of_int(high))
    in
        llint_of_int(0)
    end else if low < 0 then let
        val () = reject_stored("negative_stored", what, llint_of_int(low))
    in
        llint_of_int(0)
    end else if low >= DOC_PX_WORD_VALUE then let
        val () = reject_stored("beyond_stored", what, llint_of_int(low))
    in
        llint_of_int(0)
    end else if high < DOC_PX_WORD_VALUE then
        docpx_join(high, low)
    else if high = DOC_PX_WORD_VALUE then (
        if low = 0 then
            docpx_join(high, low)
        else let
            val () = reject_stored("beyond_stored", what, llint_of_int(low))
        in
            llint_of_int(0)
        end
    ) else let
        val () = reject_stored("beyond_stored", what, llint_of_int(high))
    in
        llint_of_int(0)
    end

(* The faces of layout.sats are ints: a stored coordinate is read back as one. Every put stores an
   int, so a coordinate past I32_MAX never reaches here; the read still logs it and reports an
   unset record. *)
fn stored_int(what: string, v: DocPx):<1> [n:nat] int(n) =
    if v <= llint_of_int(LAYOUT_INT_MAX) then
        int_of_llint(v)
    else let
        val () = reject_stored("beyond_int", what, v)
    in
        0
    end

(* The coordinate in words u and u + 1 of a record. *)
fn rec_get{c:nat}{u:nat | u <= LAYOUT_WORD_LIMIT + 2}(
    what: string,
    b: !BufN(c),
    u: int(u)
):<1> DocPx =
    if 4 * u + 8 <= bufn_capacity(b) then
        stored_docpx(what, bufn_get32(b, u), bufn_get32(b, u + 1))
    else
        llint_of_int(0)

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

(* A value to store, parsed by the layout gate: the value itself when natural, else ~1. *)
fn put_value(v: int):<1> [k:int | ~1 <= k; k <= LAYOUT_INT_MAX_S] int(k) = let
    val k = index_below(LAYOUT_INT_MAX, v)
in
    if k >= 0 then
        k
    else if ieq(v, LAYOUT_INT_MAX) then
        LAYOUT_INT_MAX
    else
        NO_INDEX
end

fn reject_put(reason: string, what: string):<1> void =
    println!("event=layout_put status=rejected reason=", reason, " field=", what)

fn reject_negative(what: string):<1> void = reject_put("negative", what)

fn reject_beyond(what: string):<1> void = reject_put("beyond_buffer", what)

(* Why index_below refused a line index: negative, or past the bound. *)
fn reject_line_index(index: int):<1> void =
    if ilt(index, 0) then
        reject_negative("line_index")
    else
        reject_beyond("line_index")

(* Why a node's index or line count was refused: the first negative one, else the bound. *)
fn reject_node(index: int, line_count: int):<1> void =
    if ilt(index, 0) then
        reject_negative("node_index")
    else if ilt(line_count, 0) then
        reject_negative("node_line_count")
    else
        reject_beyond("node_record")

fn header_init{c:nat | c >= 44}(b: !BufN(c)):<1> void = let
    val () = hdr_set(b, LH_VER, ~1)
    val () = hdr_set(b, LH_KEY, 0)
    val () = hdr_set(b, LH_HEIGHT, 0)
    val () = hdr_set(b, LH_MODE, ~1)
    val () = hdr_set(b, LH_WRAP, LAYOUT_DEFAULT_WRAP_COLUMNS)
    val () = hdr_set(b, LH_RAW0, ~1)
    val () = hdr_set(b, LH_RAW1, ~2)
    val () = hdr_set(b, LH_LINES, 0)
    val () = hdr_set(b, LH_DIRTY0, ~1)
    val () = hdr_set(b, LH_DIRTY1, ~2)
in
    hdr_set(b, LH_HEIGHT_HIGH, 0)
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

(* Bytes of layout buffer a line record needs; an index outside the table needs none, because
   layout_line_put rejects it visibly. *)
implement layout_line_need(index) = let
    val i = index_below(LAYOUT_RECORDS_BOUND, index)
in
    if i >= 0 then
        WORD32_BYTES * (LH_DATA + LAYOUT_RECORD_WORDS + LAYOUT_RECORD_WORDS * i)
    else
        0
end

implement layout_line_put(layout, index, y, step, line_count) = let
    val i = index_below(LAYOUT_RECORDS_BOUND, index)
in
    if i < 0 then
        reject_line_index(index)
    else if ilt(line_count, 0) then
        reject_negative("line_count")
    else let
        val yv = put_value(y)
        val sv = put_value(step)
    in
        if yv < 0 then
            reject_negative("line_value")
        else if sv < 0 then
            reject_negative("line_value")
        else let
            val w = line_word(i)
            val () = lay_open(layout)
            val () = rec_put(layout, w, llint_of_int(yv))
            val () = rec_put(layout, w + LAYOUT_FIELD_EXTENT, llint_of_int(sv))
            val () = hdr_set(layout, LH_LINES, line_count)
        in
            buf_unindex_var(layout)
        end
    end
end

implement layout_line_store(layout, index, y, step, line_count) = let
    val i = index_below(LAYOUT_RECORDS_BOUND, index)
in
    if i < 0 then
        reject_line_index(index)
    else if ilt(line_count, 0) then
        reject_negative("line_count")
    else let
        val w = line_word(i)
        val () = lay_open(layout)
        val () = rec_put(layout, w, y)
        val () = rec_put(layout, w + LAYOUT_FIELD_EXTENT, step)
        val () = hdr_set(layout, LH_LINES, line_count)
    in
        buf_unindex_var(layout)
    end
end

implement layout_line_top(layout, index, line_count) =
    if ige(index, line_count) then
        llint_of_int(0)
    else let
        val i = index_below(LAYOUT_RECORDS_BOUND, index)
    in
        if i >= 0 then let
            val () = lay_open(layout)
            val v = rec_get("line_y", layout, line_word(i))
            val () = buf_unindex_var(layout)
        in
            v
        end else
            llint_of_int(0)
    end

implement layout_line_extent(layout, index, line_count) =
    if ige(index, line_count) then
        llint_of_int(0)
    else let
        val i = index_below(LAYOUT_RECORDS_BOUND, index)
    in
        if i >= 0 then let
            val () = lay_open(layout)
            val v = rec_get("line_step", layout, line_word(i) + LAYOUT_FIELD_EXTENT)
            val () = buf_unindex_var(layout)
        in
            v
        end else
            llint_of_int(0)
    end

(* Bytes of layout buffer a node record needs; an index or line count outside the table needs
   none, because the node puts reject them visibly. *)
implement layout_node_need(index, line_count) = let
    val l = index_below(LAYOUT_RECORDS_BOUND, line_count)
in
    if l < 0 then
        0
    else let
        val i = index_below(LAYOUT_RECORDS_BOUND - l, index)
    in
        if i >= 0 then
            WORD32_BYTES
                * (LH_DATA
                    + LAYOUT_RECORD_WORDS
                    + LAYOUT_RECORD_WORDS * l
                    + LAYOUT_RECORD_WORDS * i)
        else
            0
    end
end

implement layout_node_put_height(layout, index, height, line_count) = let
    val l = index_below(LAYOUT_RECORDS_BOUND, line_count)
in
    if l < 0 then
        reject_node(index, line_count)
    else let
        val i = index_below(LAYOUT_RECORDS_BOUND - l, index)
    in
        if i >= 0 then let
            val hv = put_value(height)
        in
            if hv < 0 then
                reject_negative("node_height")
            else let
                val () = lay_open(layout)
                val () = rec_put(layout, node_word(l, i) + LAYOUT_FIELD_EXTENT, llint_of_int(hv))
            in
                buf_unindex_var(layout)
            end
        end else
            reject_node(index, line_count)
    end
end

implement layout_node_put_y(layout, index, y, line_count) = let
    val l = index_below(LAYOUT_RECORDS_BOUND, line_count)
in
    if l < 0 then
        reject_node(index, line_count)
    else let
        val i = index_below(LAYOUT_RECORDS_BOUND - l, index)
    in
        if i >= 0 then let
            val yv = put_value(y)
        in
            if yv < 0 then
                reject_negative("node_y")
            else let
                val () = lay_open(layout)
                val () = rec_put(layout, node_word(l, i), llint_of_int(yv))
            in
                buf_unindex_var(layout)
            end
        end else
            reject_node(index, line_count)
    end
end

(* The node record fields as document coordinates; an index or line count outside the table is
   rejected visibly, as by the int puts. *)
implement layout_node_store_extent(layout, index, height, line_count) = let
    val l = index_below(LAYOUT_RECORDS_BOUND, line_count)
in
    if l < 0 then
        reject_node(index, line_count)
    else let
        val i = index_below(LAYOUT_RECORDS_BOUND - l, index)
    in
        if i >= 0 then let
            val () = lay_open(layout)
            val () = rec_put(layout, node_word(l, i) + LAYOUT_FIELD_EXTENT, height)
        in
            buf_unindex_var(layout)
        end else
            reject_node(index, line_count)
    end
end

implement layout_node_store_top(layout, index, y, line_count) = let
    val l = index_below(LAYOUT_RECORDS_BOUND, line_count)
in
    if l < 0 then
        reject_node(index, line_count)
    else let
        val i = index_below(LAYOUT_RECORDS_BOUND - l, index)
    in
        if i >= 0 then let
            val () = lay_open(layout)
            val () = rec_put(layout, node_word(l, i), y)
        in
            buf_unindex_var(layout)
        end else
            reject_node(index, line_count)
    end
end

(* A node added since the last layout has no record yet: height and y are 0
   until the next layout stores them (explicit, not an out-of-bounds read). *)
implement layout_node_extent(layout, index, line_count) = let
    val l = index_below(LAYOUT_RECORDS_BOUND, line_count)
in
    if l < 0 then
        llint_of_int(0)
    else let
        val i = index_below(LAYOUT_RECORDS_BOUND - l, index)
    in
        if i >= 0 then let
            val () = lay_open(layout)
            val v = rec_get("node_height", layout, node_word(l, i) + LAYOUT_FIELD_EXTENT)
            val () = buf_unindex_var(layout)
        in
            v
        end else
            llint_of_int(0)
    end
end

implement layout_node_top(layout, index, line_count) = let
    val l = index_below(LAYOUT_RECORDS_BOUND, line_count)
in
    if l < 0 then
        llint_of_int(0)
    else let
        val i = index_below(LAYOUT_RECORDS_BOUND - l, index)
    in
        if i >= 0 then let
            val () = lay_open(layout)
            val v = rec_get("node_y", layout, node_word(l, i))
            val () = buf_unindex_var(layout)
        in
            v
        end else
            llint_of_int(0)
    end
end

fn cache_equal{c:nat | c >= 44}(b: !BufN(c), version: int, key: int, mode: int):<1> bool =
    ieq(hdr_get(b, LH_VER), version)
        andalso ieq(hdr_get(b, LH_KEY), key)
        andalso ieq(hdr_get(b, LH_MODE), mode)

fn raw_equal{c:nat | c >= 44}(b: !BufN(c), raw0: int, raw1: int):<1> bool =
    ieq(hdr_get(b, LH_RAW0), raw0) andalso ieq(hdr_get(b, LH_RAW1), raw1)

implement layout_cache_matches(layout, version, key, mode) = let
    val () = lay_open(layout)
    val hit = cache_equal(layout, version, key, mode)
    val () = buf_unindex_var(layout)
in
    hit
end

implement layout_cache_extent(layout) = let
    val () = lay_open(layout)
    val v =
        stored_docpx("cache_height", hdr_get(layout, LH_HEIGHT_HIGH), hdr_get(layout, LH_HEIGHT))
    val () = buf_unindex_var(layout)
in
    v
end

(* The int faces read the same coordinates and narrow them (stored_int). *)
implement layout_line_y(layout, index, line_count) =
    stored_int("line_y", layout_line_top(layout, index, line_count))

implement layout_line_step(layout, index, line_count) =
    stored_int("line_step", layout_line_extent(layout, index, line_count))

implement layout_node_height(layout, index, line_count) =
    stored_int("node_height", layout_node_extent(layout, index, line_count))

implement layout_node_y(layout, index, line_count) =
    stored_int("node_y", layout_node_top(layout, index, line_count))

implement layout_docpx_of_words(what, high, low) = stored_docpx(what, high, low)

implement layout_cache_height(layout) = stored_int("cache_height", layout_cache_extent(layout))

fn cache_fill{c:nat | c >= 44}(
    b: !BufN(c),
    version: int,
    key: int,
    height: DocPx,
    mode: int,
    wrap: int
):<!wrt> void = let
    val () = hdr_set(b, LH_DIRTY0, ~1)
    val () = hdr_set(b, LH_DIRTY1, ~2)
    val () = hdr_set(b, LH_VER, version)
    val () = hdr_set(b, LH_KEY, key)
    val @(high, low) = docpx_split(height)
    val () = hdr_set(b, LH_HEIGHT, low)
    val () = hdr_set(b, LH_HEIGHT_HIGH, high)
    val () = hdr_set(b, LH_MODE, mode)
in
    hdr_set(b, LH_WRAP, wrap)
end

(* A negative height or wrap width is not a layout: the cache is left as it was
   (the next lookup misses and lays out again). *)
implement layout_cache_store(layout, version, key, height, mode, wrap) = let
    val hv = put_value(height)
in
    if hv < 0 then
        reject_negative("cache_extent")
    else if ilt(wrap, 0) then
        reject_negative("cache_extent")
    else let
        val () = lay_open(layout)
        val () = cache_fill(layout, version, key, llint_of_int(hv), mode, wrap)
    in
        buf_unindex_var(layout)
    end
end

implement layout_cache_keep(layout, version, key, height, mode, wrap) =
    if ilt(wrap, 0) then
        reject_negative("cache_extent")
    else let
        val () = lay_open(layout)
        val () = cache_fill(layout, version, key, height, mode, wrap)
    in
        buf_unindex_var(layout)
    end

implement layout_wrap(layout) = let
    val () = lay_open(layout)
    val v = hdr_get(layout, LH_WRAP)
    val () = buf_unindex_var(layout)
in
    stored_nat("cache_wrap", v)
end

implement layout_raw_matches(layout, raw0, raw1) = let
    val () = lay_open(layout)
    val hit = raw_equal(layout, raw0, raw1)
    val () = buf_unindex_var(layout)
in
    hit
end

implement layout_raw_store(layout, raw0, raw1) = let
    val () = lay_open(layout)
    val () = hdr_set(layout, LH_RAW0, raw0)
    val () = hdr_set(layout, LH_RAW1, raw1)
in
    buf_unindex_var(layout)
end

(* layout_mark_dirty stores only a valid range, so the header holds ~1/~2 (empty)
   or 0 <= first <= last; a word outside that never reaches here, and reads as
   empty (logged) rather than as a line. *)
implement layout_dirty_first(layout) = let
    val () = lay_open(layout)
    val v = hdr_get(layout, LH_DIRTY0)
    val () = buf_unindex_var(layout)
in
    if v >= ~1 then
        v
    else let
        val () =
            println!("event=layout_dirty status=rejected reason=below_empty field=first value=", v)
    in
        ~1
    end
end

implement layout_dirty_last(layout) = let
    val () = lay_open(layout)
    val v = hdr_get(layout, LH_DIRTY1)
    val () = buf_unindex_var(layout)
in
    if v >= ~2 then
        v
    else let
        val () =
            println!("event=layout_dirty status=rejected reason=below_empty field=last value=", v)
    in
        ~2
    end
end

fn dirty_merge{c:nat | c >= 44}(b: !BufN(c), first: int, last: int):<1> void = let
    val old0 = hdr_get(b, LH_DIRTY0)
    val old1 = hdr_get(b, LH_DIRTY1)
    val empty = ilt(old0, 0)
    val () = hdr_set(b, LH_DIRTY0, if empty then first else min(old0, first))
in
    hdr_set(b, LH_DIRTY1, if empty then last else max(old1, last))
end

implement layout_mark_dirty(layout, first, last) =
    if ilt(first, 0) orelse ilt(last, first) then
        reject_negative("dirty_range")
    else let
        val () = lay_open(layout)
        val () = dirty_merge(layout, first, last)
    in
        buf_unindex_var(layout)
    end
