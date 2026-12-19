staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"

(* The mapping field of a row [start, finish]: its kind and where its scalars start (within the
   field); valid is false for an unknown or unclosed <tag>, or a tag with no scalar after it. *)
typedef NormalizationMappingHeader(e:int) = [s:nat | s <= e] @{
    kind = DecompositionKind,
    start = int(s),
    valid = bool
}

fun normalization_mapping_header{p,e:nat | p <= e}(
    source: !Buf,
    start: int(p),
    finish: int(e)
):<1> NormalizationMappingHeader(e)

(* The draft as the source is read: n rows (9 words each) and m mapping words written so far,
   inside the capacities of the two growing columns (each at most SZ_MAX bytes), so the next
   record's growth and its stores are proven. *)
datavtype DraftColumns =
    {c,d,n,m:nat | 36 * n <= c; 4 * m <= d; c <= SZ_MAX; d <= SZ_MAX} DraftColumns of (
        BufN(c),
        BufN(d),
        int(n),
        int(m)
    )

(* Read the UnicodeData row [start, finish] into the columns: a row with a nonzero combining class
   or a mapping is appended (its mapping words first); a row without either is skipped. False for
   a malformed row or one out of scalar order; the columns then hold what was appended so far. *)
fun normalization_source_row{p,e:nat | p <= e; e <= SZ_MAX}(
    source: !Buf,
    start: int(p),
    finish: int(e),
    columns: !DraftColumns
):<1> bool
fun normalization_source(source: !Buf):<1> NormalizationDraftLoad
