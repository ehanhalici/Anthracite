#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "data_ast/layout/layout.sats"

macdef LH_VER = 0
macdef LH_KEY = 1
macdef LH_HEIGHT = 2
macdef LH_MODE = 3
macdef LH_WRAP = 4
macdef LH_RAW0 = 5
macdef LH_RAW1 = 6
macdef LH_LINES = 7
(* Inclusive line range whose visual row count changed since the last layout. *)
macdef LH_DIRTY0 = 8
macdef LH_DIRTY1 = 9
macdef LH_DATA = 10
macdef LAYOUT_HEADER_BYTES = 40

macdef LAYOUT_RECORD_WORDS = 2
macdef LAYOUT_RECORD_BYTES = LAYOUT_RECORD_WORDS * WORD32_BYTES
macdef LAYOUT_FIELD_Y = 0
macdef LAYOUT_FIELD_EXTENT = 1
macdef LAYOUT_INITIAL_CAPACITY_BYTES = 256
macdef LAYOUT_DEFAULT_WRAP_COLUMNS = 80

(* The layout owner is a plain Buf shared through Doc; every accessor opens a
   BufN view of it for its own scope (lay_open / buf_unindex_var). lay_open
   states capacity >= LAYOUT_HEADER_BYTES as a static index (layout_open
   allocates more and no accessor shrinks it; bufn_reserve is a no-op while that
   holds), so the header words are proven. Record words are written after
   bufn_reserve of exactly the words written; a record read is explicit: a
   record that was never stored (a node or line added since the last layout)
   reads 0 until the next layout stores it. *)
fun line_base_word(index: int): int = iadd(LH_DATA, imul(index, LAYOUT_RECORD_WORDS))

fun node_base_word(index: int, line_count: int): int =
    iadd(line_base_word(line_count), imul(index, LAYOUT_RECORD_WORDS))

fun lay_open(layout: &Buf >> BufN(c)): #[c:nat | c >= 40] void = let
    val () = buf_index_var(layout)
in
    bufn_reserve(layout, LAYOUT_HEADER_BYTES)
end

fun hdr_get{c:nat | c >= 40}{f:nat | f < 10}(b: !BufN(c), f: int(f)): int = bufn_get32(b, f)

fun hdr_set{c:nat | c >= 40}{f:nat | f < 10}(b: !BufN(c), f: int(f), v: int): void =
    bufn_set32(b, f, v)

(* Record of two words starting at base: y at base, extent at base + 1. *)
fun rec_get_y{c:nat}(b: !BufN(c), base: int): int = let
    val [w:int] w = airlock_int(base)
in
    if w >= 0 then (
        if 4 * w + 4 <= bufn_capacity(b) then
            bufn_get32(b, w)
        else
            0
    ) else
        0
end

fun rec_get_extent{c:nat}(b: !BufN(c), base: int): int = let
    val [w:int] w = airlock_int(base)
in
    if w >= 0 then (
        if 4 * w + 8 <= bufn_capacity(b) then
            bufn_get32(b, w + 1)
        else
            0
    ) else
        0
end

(* The word w is proven (callers parse the caller's index once, see layout_*_put). *)
fun rec_put_y{c,w:nat}(b: &BufN(c) >> BufN(c2), w: int(w), y: int): #[c2:nat | c2 >= c] void = let
    val () = bufn_reserve(b, 4 * w + 4)
in
    bufn_set32(b, w, y)
end

fun rec_put_extent{c,w:nat}(
    b: &BufN(c) >> BufN(c2),
    w: int(w),
    v: int
): #[c2:nat | c2 >= c] void = let
    val () = bufn_reserve(b, 4 * w + 8)
in
    bufn_set32(b, w + 1, v)
end

fun rec_put{c,w:nat}(
    b: &BufN(c) >> BufN(c2),
    w: int(w),
    y: int,
    extent: int
): #[c2:nat | c2 >= c] void = let
    val () = bufn_reserve(b, 4 * w + 8)
    val () = bufn_set32(b, w, y)
in
    bufn_set32(b, w + 1, extent)
end

(* A stored coordinate or extent is a pixel count: every put rejects a negative
   value visibly, so a negative word never reaches a read; the read still logs
   and reports an unset record rather than mapping it silently. *)
fun stored_nat(what: string, v: int): [n:nat] int(n) = let
    val k = airlock_int(v)
in
    if k >= 0 then
        k
    else let
        val () = println!(
            "event=layout_record status=rejected reason=negative_stored field=",
            what,
            " value=",
            v
        )
    in
        0
    end
end

fun reject_put(what: string): void =
    println!("event=layout_put status=rejected reason=negative field=", what)

fun header_init{c:nat | c >= 40}(b: !BufN(c)): void = let
    val () = hdr_set(b, LH_VER, ~1)
    val () = hdr_set(b, LH_KEY, 0)
    val () = hdr_set(b, LH_HEIGHT, 0)
    val () = hdr_set(b, LH_MODE, ~1)
    val () = hdr_set(b, LH_WRAP, LAYOUT_DEFAULT_WRAP_COLUMNS)
    val () = hdr_set(b, LH_RAW0, ~1)
    val () = hdr_set(b, LH_RAW1, ~2)
    val () = hdr_set(b, LH_LINES, 0)
    val () = hdr_set(b, LH_DIRTY0, ~1)
in
    hdr_set(b, LH_DIRTY1, ~2)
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

(* Bytes of layout buffer a line record needs; a negative index needs none, because
   layout_line_put rejects it visibly. *)
implement layout_line_need(index) = let
    val [i:int] i = airlock_int(index)
in
    if i >= 0 then
        WORD32_BYTES * (LH_DATA + LAYOUT_RECORD_WORDS + LAYOUT_RECORD_WORDS * i)
    else
        0
end

implement layout_line_put(layout, index, y, step, line_count) = let
    val [i:int] i = airlock_int(index)
    val [lc:int] lc = airlock_int(line_count)
in
    if i < 0 then
        reject_put("line_index")
    else if lc < 0 then
        reject_put("line_count")
    else if ilt(y, 0) orelse ilt(step, 0) then
        reject_put("line_value")
    else let
        val () = lay_open(layout)
        val () = rec_put(layout, LH_DATA + LAYOUT_RECORD_WORDS * i, y, step)
        val () = hdr_set(layout, LH_LINES, lc)
    in
        buf_unindex_var(layout)
    end
end

implement layout_line_y(layout, index, line_count) =
    if ilt(index, 0) orelse ige(index, line_count) then
        0
    else let
        val () = lay_open(layout)
        val v = rec_get_y(layout, line_base_word(index))
        val () = buf_unindex_var(layout)
    in
        stored_nat("line_y", v)
    end

implement layout_line_step(layout, index, line_count) =
    if ilt(index, 0) orelse ige(index, line_count) then
        0
    else let
        val () = lay_open(layout)
        val v = rec_get_extent(layout, line_base_word(index))
        val () = buf_unindex_var(layout)
    in
        stored_nat("line_step", v)
    end

(* Bytes of layout buffer a node record needs; a negative index or line count needs
   none, because the node puts reject them visibly. *)
implement layout_node_need(index, line_count) = let
    val [i:int] i = airlock_int(index)
    val [lc:int] lc = airlock_int(line_count)
in
    if i < 0 then
        0
    else if lc < 0 then
        0
    else
        WORD32_BYTES
            * (LH_DATA + LAYOUT_RECORD_WORDS + LAYOUT_RECORD_WORDS * lc + LAYOUT_RECORD_WORDS * i)
end

(* A node added since the last layout has no record yet: height and y are 0
   until the next layout stores them (explicit, not an out-of-bounds read). *)
fun node_height{c:nat}(b: !BufN(c), index: int, line_count: int): int =
    if ige(index, 0) then
        rec_get_extent(b, node_base_word(index, line_count))
    else
        0

fun node_y{c:nat}(b: !BufN(c), index: int, line_count: int): int =
    if ige(index, 0) then
        rec_get_y(b, node_base_word(index, line_count))
    else
        0

implement layout_node_put_height(layout, index, height, line_count) = let
    val [i:int] i = airlock_int(index)
    val [lc:int] lc = airlock_int(line_count)
in
    if i < 0 then
        reject_put("node_index")
    else if lc < 0 then
        reject_put("node_line_count")
    else if ilt(height, 0) then
        reject_put("node_height")
    else let
        val () = lay_open(layout)
        val () = rec_put_extent(
            layout,
            LH_DATA + LAYOUT_RECORD_WORDS * lc + LAYOUT_RECORD_WORDS * i,
            height
        )
    in
        buf_unindex_var(layout)
    end
end

implement layout_node_height(layout, index, line_count) = let
    val () = lay_open(layout)
    val v = node_height(layout, index, line_count)
    val () = buf_unindex_var(layout)
in
    stored_nat("node_height", v)
end

implement layout_node_put_y(layout, index, y, line_count) = let
    val [i:int] i = airlock_int(index)
    val [lc:int] lc = airlock_int(line_count)
in
    if i < 0 then
        reject_put("node_index")
    else if lc < 0 then
        reject_put("node_line_count")
    else if ilt(y, 0) then
        reject_put("node_y")
    else let
        val () = lay_open(layout)
        val () = rec_put_y(layout, LH_DATA + LAYOUT_RECORD_WORDS * lc + LAYOUT_RECORD_WORDS * i, y)
    in
        buf_unindex_var(layout)
    end
end

implement layout_node_y(layout, index, line_count) = let
    val () = lay_open(layout)
    val v = node_y(layout, index, line_count)
    val () = buf_unindex_var(layout)
in
    stored_nat("node_y", v)
end

fun cache_equal{c:nat | c >= 40}(b: !BufN(c), version: int, key: int, mode: int): bool =
    hdr_get(b, LH_VER) = version andalso hdr_get(b, LH_KEY) = key andalso hdr_get(b, LH_MODE) = mode

fun raw_equal{c:nat | c >= 40}(b: !BufN(c), raw0: int, raw1: int): bool =
    hdr_get(b, LH_RAW0) = raw0 andalso hdr_get(b, LH_RAW1) = raw1

implement layout_cache_matches(layout, version, key, mode) = let
    val () = lay_open(layout)
    val hit = cache_equal(layout, version, key, mode)
    val () = buf_unindex_var(layout)
in
    hit
end

implement layout_cache_height(layout) = let
    val () = lay_open(layout)
    val v = hdr_get(layout, LH_HEIGHT)
    val () = buf_unindex_var(layout)
in
    stored_nat("cache_height", v)
end

fun cache_fill{c:nat | c >= 40}(
    b: !BufN(c),
    version: int,
    key: int,
    height: int,
    mode: int,
    wrap: int
): void = let
    val () = hdr_set(b, LH_DIRTY0, ~1)
    val () = hdr_set(b, LH_DIRTY1, ~2)
    val () = hdr_set(b, LH_VER, version)
    val () = hdr_set(b, LH_KEY, key)
    val () = hdr_set(b, LH_HEIGHT, height)
    val () = hdr_set(b, LH_MODE, mode)
in
    hdr_set(b, LH_WRAP, wrap)
end

(* A negative height or wrap width is not a layout: the cache is left as it was
   (the next lookup misses and lays out again). *)
implement layout_cache_store(layout, version, key, height, mode, wrap) =
    if ilt(height, 0) orelse ilt(wrap, 0) then
        reject_put("cache_extent")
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
    val [v:int] v = airlock_int(hdr_get(layout, LH_DIRTY0))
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
    val [v:int] v = airlock_int(hdr_get(layout, LH_DIRTY1))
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

fun dirty_merge{c:nat | c >= 40}(b: !BufN(c), first: int, last: int): void = let
    val old0 = hdr_get(b, LH_DIRTY0)
    val old1 = hdr_get(b, LH_DIRTY1)
    val empty = ilt(old0, 0)
    val () = hdr_set(b, LH_DIRTY0, if empty then first else imin(old0, first))
in
    hdr_set(b, LH_DIRTY1, if empty then last else imax(old1, last))
end

implement layout_mark_dirty(layout, first, last) =
    if ilt(first, 0) orelse ilt(last, first) then
        reject_put("dirty_range")
    else let
        val () = lay_open(layout)
        val () = dirty_merge(layout, first, last)
    in
        buf_unindex_var(layout)
    end
