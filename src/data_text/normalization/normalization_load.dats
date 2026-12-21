#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/source/text_source.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_validation.sats"
staload "data_text/normalization/normalization_errors.sats"
staload "data_text/normalization/normalization_load.sats"
staload "data_text/normalization/normalization_data.sats"

fn reject(error: NormalizationError):<> NormalizationLoad = NormalizationRejected(NormTable(error))

(* The opened table: its graph and pairs are read back against its rows and mapping words. *)
fn checked(data: NormalizationData):<1> NormalizationLoad =
    if normalization_graph_valid(data) andalso normalization_pairs_valid(data) then
        NormalizationLoaded(data)
    else let
        val () = normalization_dispose(data)
    in
        reject(NormGraph())
    end

(* The three parsed arrays of a table's bytes: filled in the order rows and mapping words
   (NormRanges when one is invalid), then pairs (NormGraph). *)
fn arrays_free{r,m,p:nat}{lr,lm,lp:addr}(
    rows: arrayptr(NormalizationRowOf(m), lr, r),
    mappings: arrayptr(UnicodeScalar, lm, m),
    pairs: arrayptr(NormalizationPair, lp, p),
    r: int(r),
    m: int(m),
    p: int(p)
):<1> void = let
    val () = mem_array_free<NormalizationRowOf(m)>(rows, g1int2uint_int_size(r))
    val () = mem_array_free<UnicodeScalar>(mappings, g1int2uint_int_size(m))
in
    mem_array_free<NormalizationPair>(pairs, g1int2uint_int_size(p))
end

fn parsed{c,r,m,p:nat | 4 * norm_body(r,m,p) <= c; c <= SZ_MAX}(
    bytes: !BufN(c),
    r: int(r),
    m: int(m),
    p: int(p),
    expansion: NormExpansion,
    depth: NormDepth
):<1> NormalizationLoad = let
    val blank = normalization_leaf_info_of{m}(0)
    val rows = mem_array_make_elt<NormalizationRowOf(m)>(g1int2uint_int_size(r), blank)
    val mappings = mem_array_make_elt<UnicodeScalar>(g1int2uint_int_size(m), 0)
    val no_pair = @{left = 0, right = 0, composite = 0}
    val pairs = mem_array_make_elt<NormalizationPair>(g1int2uint_int_size(p), no_pair)
in
    if not(normalization_structure_read{c,r,m,p}(bytes, r, m, p, expansion, depth, rows, mappings))
    then let
        val () = arrays_free{r,m,p}(rows, mappings, pairs, r, m, p)
    in
        reject(NormRanges())
    end else if not(normalization_pairs_read{c,r,m,p}(bytes, r, m, p, pairs)) then let
        val () = arrays_free{r,m,p}(rows, mappings, pairs, r, m, p)
    in
        reject(NormGraph())
    end else
        checked(normalization_data_make{r,m,p}(rows, mappings, pairs, expansion, r, m, p))
end

implement normalization_parse(owned) = let
    val [c:int] bytes = buf_index_open(owned)
    val length = bufn_len(bytes)
    val loaded = (
        case+ normalization_header_read(bytes, length) of
        | ~NormalizationHeaderInvalid() => reject(NormHeader())
        | ~NormalizationHeaderValid{n}{r,m,p}(r, m, p, expansion, depth) =>
            parsed{c,r,m,p}(bytes, r, m, p, expansion, depth)
    ): NormalizationLoad
    val () = bufn_free(bytes)
in
    loaded
end

implement normalization_load(input) =
    case+ input of
    | ~TextFileError(e) => NormalizationRejected(NormIo(e))
    | ~TextFile(bytes) => normalization_parse(bytes)
