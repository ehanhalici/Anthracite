#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/source/text_source.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_validation.sats"
staload "data_text/normalization/normalization_errors.sats"
staload "data_text/normalization/normalization_load.sats"
staload "data_text/normalization/normalization_data.sats"

fn reject{c:nat}(bytes: BufN(c), error: NormalizationError):<1> NormalizationLoad = let
    val () = bufn_free(bytes)
in
    NormalizationRejected(NormTable(error))
end

fn rejected(data: NormalizationData, error: NormalizationError):<1> NormalizationLoad = let
    val () = normalization_dispose(data)
in
    NormalizationRejected(NormTable(error))
end

(* The opened table: its rows and mapping words (NormRanges), then its graph and pairs (NormGraph). *)
fn checked(data: NormalizationData):<1> NormalizationLoad =
    if not(normalization_structure_valid(data)) then
        rejected(data, NormRanges())
    else if not(normalization_graph_valid(data)) then
        rejected(data, NormGraph())
    else if not(normalization_pairs_valid(data)) then
        rejected(data, NormGraph())
    else
        NormalizationLoaded(data)

fn opened(bytes: Buf, header: NormalizationHeader):<1> NormalizationLoad =
    case+ normalization_data_open(bytes, header) of
    | ~NormalizationRejected(error) => NormalizationRejected(error)
    | ~NormalizationLoaded(data) => checked(data)

implement normalization_parse(owned) = let
    val [c:int] bytes = buf_index_open(owned)
    val header = normalization_header_read(bytes)
in
    if not(normalization_header_valid(bytes, header)) then
        reject(bytes, NormHeader())
    else
        opened(buf_index_close(bytes), header)
end

implement normalization_load(input) =
    case+ input of
    | ~TextFileError(e) => NormalizationRejected(NormIo(e))
    | ~TextFile(bytes) => normalization_parse(bytes)
