#include "data_text/arabic/marks/arabic_marks_internal.hats"
#include "data_text/private/buf_slot.hats"
staload "data_text/normalization/normalization_errors.sats"

fun finished(source: ScalarText, ok: bool, count: int): ArabicMarkResult =
    if ok then
        ArabicMarksReady(source)
    else let
        val () = scalar_dispose(source)
    in
        ArabicMarksRejected(NormInternal(count))
    end

fun permuted{n:nat}(
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: ScalarTextOf(n),
    count: int(n)
): ArabicMarkResult = let
    val [p:int] permutation = alloc(4 * count)
    val counts = bufn_make(16)
    val () = arabic_mark_initialize(permutation, count)
    val () = arabic_mark_groups(data, mcm, source, permutation, counts, count)
    val ok = arabic_mark_permute(source, permutation, count)
    val () = bufn_free(permutation)
    and () = bufn_free(counts)
in
    finished(source, ok, count)
end

fun reordered(
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: ScalarText
): ArabicMarkResult = let
    val count = scalar_count(source)
in
    if igt(count, ARABIC_MARKS_COUNT_LIMIT) then let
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
