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
fun hdr_set{c:nat | c >= 40}{f:nat | f < 10}(b: !BufN(c), f: int(f), v: int): void = bufn_set32(b, f, v)

(* Record of two words starting at base: y at base, extent at base + 1. *)
fun rec_get_y{c:nat}(b: !BufN(c), base: int): int = let
  val [w:int] w = airlock_int(base)
in
  if w >= 0 then (if 4 * w + 4 <= bufn_capacity(b) then bufn_get32(b, w) else 0) else 0
end
fun rec_get_extent{c:nat}(b: !BufN(c), base: int): int = let
  val [w:int] w = airlock_int(base)
in
  if w >= 0 then (if 4 * w + 8 <= bufn_capacity(b) then bufn_get32(b, w + 1) else 0) else 0
end
fun rec_put_y{c:nat}(b: &BufN(c) >> BufN(c2), base: int, y: int): #[c2:nat | c2 >= c] void = let
  val w = airlock_nat(base)
  val () = bufn_reserve(b, 4 * w + 4)
in
  bufn_set32(b, w, y)
end
fun rec_put_extent{c:nat}(b: &BufN(c) >> BufN(c2), base: int, v: int): #[c2:nat | c2 >= c] void = let
  val w = airlock_nat(base)
  val () = bufn_reserve(b, 4 * w + 8)
in
  bufn_set32(b, w + 1, v)
end
fun rec_put{c:nat}(b: &BufN(c) >> BufN(c2), base: int, y: int, extent: int): #[c2:nat | c2 >= c] void = let
  val w = airlock_nat(base)
  val () = bufn_reserve(b, 4 * w + 8)
  val () = bufn_set32(b, w, y)
in
  bufn_set32(b, w + 1, extent)
end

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
in hdr_set(b, LH_DIRTY1, ~2) end

implement layout_open() = let
  var layout = buf_make(LAYOUT_INITIAL_CAPACITY_BYTES)
  val () = lay_open(layout)
  val () = header_init(layout)
  val () = buf_unindex_var(layout)
in
  layout
end

implement layout_dispose(layout) = buf_free(layout)

implement layout_line_need(index) = imul(iadd(line_base_word(index), LAYOUT_RECORD_WORDS), WORD32_BYTES)

implement layout_line_put(layout, index, y, step, line_count) = let
  val () = lay_open(layout)
  val () = rec_put(layout, line_base_word(index), y, step)
  val () = hdr_set(layout, LH_LINES, line_count)
in
  buf_unindex_var(layout)
end

implement layout_line_y(layout, index, line_count) =
  if ilt(index, 0) orelse ige(index, line_count) then 0
  else let
    val () = lay_open(layout)
    val v = rec_get_y(layout, line_base_word(index))
    val () = buf_unindex_var(layout)
  in v end

implement layout_line_step(layout, index, line_count) =
  if ilt(index, 0) orelse ige(index, line_count) then 0
  else let
    val () = lay_open(layout)
    val v = rec_get_extent(layout, line_base_word(index))
    val () = buf_unindex_var(layout)
  in v end

implement layout_node_need(index, line_count) =
  imul(iadd(node_base_word(index, line_count), LAYOUT_RECORD_WORDS), WORD32_BYTES)

(* A node added since the last layout has no record yet: height and y are 0
   until the next layout stores them (explicit, not an out-of-bounds read). *)
fun node_height{c:nat}(b: !BufN(c), index: int, line_count: int): int =
  if ige(index, 0) then rec_get_extent(b, node_base_word(index, line_count)) else 0
fun node_y{c:nat}(b: !BufN(c), index: int, line_count: int): int =
  if ige(index, 0) then rec_get_y(b, node_base_word(index, line_count)) else 0

implement layout_node_put_height(layout, index, height, line_count) = let
  val () = lay_open(layout)
  val () = rec_put_extent(layout, node_base_word(index, line_count), height)
in
  buf_unindex_var(layout)
end

implement layout_node_height(layout, index, line_count) = let
  val () = lay_open(layout)
  val v = node_height(layout, index, line_count)
  val () = buf_unindex_var(layout)
in v end

implement layout_node_put_y(layout, index, y, line_count) = let
  val () = lay_open(layout)
  val () = rec_put_y(layout, node_base_word(index, line_count), y)
in
  buf_unindex_var(layout)
end

implement layout_node_y(layout, index, line_count) = let
  val () = lay_open(layout)
  val v = node_y(layout, index, line_count)
  val () = buf_unindex_var(layout)
in v end

fun cache_equal{c:nat | c >= 40}(b: !BufN(c), version: int, key: int, mode: int): bool =
  hdr_get(b, LH_VER) = version andalso hdr_get(b, LH_KEY) = key andalso hdr_get(b, LH_MODE) = mode
fun raw_equal{c:nat | c >= 40}(b: !BufN(c), raw0: int, raw1: int): bool =
  hdr_get(b, LH_RAW0) = raw0 andalso hdr_get(b, LH_RAW1) = raw1

implement layout_cache_matches(layout, version, key, mode) = let
  val () = lay_open(layout)
  val hit = cache_equal(layout, version, key, mode)
  val () = buf_unindex_var(layout)
in hit end

implement layout_cache_height(layout) = let
  val () = lay_open(layout)
  val v = hdr_get(layout, LH_HEIGHT)
  val () = buf_unindex_var(layout)
in v end

fun cache_fill{c:nat | c >= 40}(b: !BufN(c), version: int, key: int, height: int, mode: int, wrap: int): void = let
  val () = hdr_set(b, LH_DIRTY0, ~1)
  val () = hdr_set(b, LH_DIRTY1, ~2)
  val () = hdr_set(b, LH_VER, version)
  val () = hdr_set(b, LH_KEY, key)
  val () = hdr_set(b, LH_HEIGHT, height)
  val () = hdr_set(b, LH_MODE, mode)
in hdr_set(b, LH_WRAP, wrap) end

implement layout_cache_store(layout, version, key, height, mode, wrap) = let
  val () = lay_open(layout)
  val () = cache_fill(layout, version, key, height, mode, wrap)
in buf_unindex_var(layout) end

implement layout_wrap(layout) = let
  val () = lay_open(layout)
  val v = hdr_get(layout, LH_WRAP)
  val () = buf_unindex_var(layout)
in v end

implement layout_raw_matches(layout, raw0, raw1) = let
  val () = lay_open(layout)
  val hit = raw_equal(layout, raw0, raw1)
  val () = buf_unindex_var(layout)
in hit end

implement layout_raw_store(layout, raw0, raw1) = let
  val () = lay_open(layout)
  val () = hdr_set(layout, LH_RAW0, raw0)
  val () = hdr_set(layout, LH_RAW1, raw1)
in buf_unindex_var(layout) end

implement layout_dirty_first(layout) = let
  val () = lay_open(layout)
  val v = hdr_get(layout, LH_DIRTY0)
  val () = buf_unindex_var(layout)
in v end

implement layout_dirty_last(layout) = let
  val () = lay_open(layout)
  val v = hdr_get(layout, LH_DIRTY1)
  val () = buf_unindex_var(layout)
in v end

fun dirty_merge{c:nat | c >= 40}(b: !BufN(c), first: int, last: int): void = let
  val old0 = hdr_get(b, LH_DIRTY0)
  val old1 = hdr_get(b, LH_DIRTY1)
  val empty = ilt(old0, 0)
  val () = hdr_set(b, LH_DIRTY0, if empty then first else imin(old0, first))
in
  hdr_set(b, LH_DIRTY1, if empty then last else imax(old1, last))
end

implement layout_mark_dirty(layout, first, last) = let
  val () = lay_open(layout)
  val () = dirty_merge(layout, first, last)
in buf_unindex_var(layout) end
