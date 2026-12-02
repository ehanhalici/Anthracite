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

fun reject{c:nat}(bytes: BufN(c), error: NormalizationError): NormalizationLoad = let
    val () = bufn_free(bytes)
in
    NormalizationRejected(error)
end

fun graph_check(bytes: Buf, header: NormalizationHeader): NormalizationLoad =
    case+ normalization_data_open(bytes, header) of
    | ~NormalizationRejected(error) => NormalizationRejected(error)
    | ~NormalizationLoaded(data) =>
        if normalization_graph_valid(data) andalso normalization_pairs_valid(data) then
            NormalizationLoaded(data)
        else let
            val () = normalization_dispose(data)
        in
            NormalizationRejected(NormGraph())
        end

implement normalization_parse(owned) = let
    val [c:int] bytes = buf_index_open(owned)
    val header = normalization_header_read(bytes)
in
    if not(normalization_header_valid(bytes, header)) then
        reject(bytes, NormHeader())
    else if not(normalization_structure_valid(bytes, header)) then
        reject(bytes, NormRanges())
    else
        graph_check(buf_index_close(bytes), header)
end

implement normalization_load(input) =
    case+ input of
    | ~TextFileError(code) => NormalizationRejected(NormIo(code))
    | ~TextFile(bytes) => normalization_parse(bytes)
