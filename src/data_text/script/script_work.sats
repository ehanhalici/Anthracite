staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/script/script_types.sats"

(* The typed table of the n rows and m tags of a file whose header passed: every row and tag is
   checked and stored, or the table is rejected (PropertyRanges). *)
fun script_extensions_read
    {c,n,m:nat |
        c <= SZ_MAX;
        16 + 16 * n + 4 * m <= c;
        n <= SCRIPT_EXTENSIONS_ROWS_MAX;
        m <= SCRIPT_EXTENSIONS_TAGS_MAX
    }
(b: !BufN(c), rows: int(n), total: int(m)):<1> ScriptExtensionsRead
(* The arrays of a table, released (their bytes go back to mem_live). *)
fun script_extensions_release{n,m:nat}{lr,lt:addr}(
    rows: arrayptr(ScriptExtensionRow(m), lr, n),
    tags: arrayptr(ScriptTag, lt, m),
    count: int(n),
    total: int(m)
):<1> void
(* The row whose scalars hold cp, or ~1. *)
fun script_extensions_index{n,m:nat | n <= SCRIPT_EXTENSIONS_ROWS_MAX}{l:addr}(
    rows: !arrayptr(ScriptExtensionRow(m), l, n),
    count: int(n),
    cp: UnicodeScalar
):<1> [i:int | ~1 <= i; i < n] int(i)
