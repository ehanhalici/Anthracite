staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/normalization/normalization_types.sats"

(* The table's bytes are read through their indexed view; n is the logical length. *)
fun normalization_header_read{c,n:nat | n <= c; n <= SZ_MAX}(
    bytes: !BufN(c),
    length: int(n)
):<1> NormalizationHeaderRead(n)
(* The rows and the mapping words of the table's bytes, parsed once into their typed arrays: the rows
   ascend by scalar with valid fields and mapping spans that tile the mapping words, and every
   mapping word is a scalar. false at the first word that breaks this. *)
fun normalization_structure_read{c,r,m,p:nat | 4 * norm_body(r,m,p) <= c; c <= SZ_MAX}{lr,lm:addr}(
    bytes: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    expansion: NormExpansion,
    depth: NormDepth,
    rows: !arrayptr(NormalizationRowOf(m), lr, r),
    mappings: !arrayptr(UnicodeScalar, lm, m)
):<1> bool
(* The pairs of the table's bytes, parsed once: three scalars each, ascending by (left, right). *)
fun normalization_pairs_read{c,r,m,p:nat | 4 * norm_body(r,m,p) <= c; c <= SZ_MAX}{lp:addr}(
    bytes: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    pairs: !arrayptr(NormalizationPair, lp, p)
):<1> bool
fun normalization_graph_valid(data: !NormalizationData):<1> bool
fun normalization_pairs_valid(data: !NormalizationData):<1> bool
