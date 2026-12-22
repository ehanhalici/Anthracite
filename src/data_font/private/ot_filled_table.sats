(* A table filled front to back (the OpenType value and anchor caches, the ligature groups, the
   pair sets, the glyph property rows): n rows made at once, i of them written so far. The next
   row goes at i < n and a row is read only once every row is written (i == n), both by type. The
   rows are a typed array charged to mem_live (mem_array.hats); the templates are in
   ot_filled_table.hats, included by the unit that instantiates them for its element. Making and
   releasing carry every effect (:<1>): the typed-array templates of mem.sats carry no annotation.
   The row count is a size (n <= SZ_MAX): an index past a row stays an int. *)
staload "foundation/arith.sats"

datavtype OtFilledTable(a:t@ype,int,int) =
    | {n,i:nat | i <= n; n <= SZ_MAX}{l:addr} OtFilledTable(a, n, i) of (
          arrayptr(a, l, n),
          int(n),
          int(i)
      )

fun{a:t@ype} ot_filled_table_make{n:nat | n <= SZ_MAX}(
    count: int(n),
    zero: a
):<1> OtFilledTable(a, n, 0)
fun{a:t@ype} ot_filled_table_count{n,i:nat}(table: !OtFilledTable(a, n, i)):<> [n <= SZ_MAX] int(n)
fun{a:t@ype} ot_filled_table_filled{n,i:nat}(table: !OtFilledTable(a, n, i)):<> int(i)
fun{a:t@ype} ot_filled_table_append{n,i:nat | i < n}(
    table: OtFilledTable(a, n, i),
    value: a
):<!wrt> OtFilledTable(a, n, i + 1)
fun{a:t@ype} ot_filled_table_get{n,i:nat | i < n}(
    table: !OtFilledTable(a, n, n),
    index: int(i)
):<> a
fun{a:t@ype} ot_filled_table_dispose{n,i:nat}(table: OtFilledTable(a, n, i)):<1> void
