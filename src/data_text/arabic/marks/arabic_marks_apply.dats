#include "data_text/arabic/marks/arabic_marks_internal.hats"
staload "data_text/normalization/normalization_errors.sats"

fn permuted{n:nat | n <= ARABIC_MARKS_LIMIT}(
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: ScalarTextOf(n),
    count: int(n)
):<1> ArabicMarkResult = let
    val () = arabic_mark_groups(data, mcm, source, count)
in
    ArabicMarksReady(source)
end

fn reordered(
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: ScalarText
):<1> ArabicMarkResult = let
    val count = scalar_count(source)
in
    if count > ARABIC_MARKS_COUNT_LIMIT then let
        val () = scalar_dispose(source)
    in
        ArabicMarksRejected(@{reason = NormLengthReason(), detail = count})
    end else
        permuted(data, mcm, source, count)
end

implement arabic_marks_apply(data, mcm, source) =
    arabic_marks_apply_range(data, mcm, source, 0, scalar_count(source))

implement arabic_marks_apply_range(data, mcm, source, start, finish) =
    case+ normalization_apply_range(data, source, start, finish, NFD()) of
    | ~CannotNormalize(e) => ArabicMarksRejected(e)
    | ~NormalizedText(nfd) => reordered(data, mcm, nfd)
